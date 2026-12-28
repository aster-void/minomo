#include <ggml-backend.h>
#include <limits.h>
#include <llama.h>
#include <math.h>
#include <moonbit.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// zenz.mbt の ZenzError と対応する
enum {
  ERR_TOKENIZE = -1,
  ERR_CONTEXT_FULL = -2,
  ERR_INFERENCE = -3,
};

// 1 回に採点できる文の数
#define MAX_TEXTS 8

// 文の集まりを、共通の書き出しをまとめた木にしたときの節
struct node {
  int32_t parent; // 根は -1
  llama_token token;
  int32_t index; // バッチの中の位置
};

struct zenz {
  struct llama_model *model;
  struct llama_context *ctx;
  const struct llama_vocab *vocab;
  struct llama_batch_ext *batch;
  int32_t n_ctx;
  // KV キャッシュの全系列の先頭にあるトークン列。前回のすべての文に共通した書き出し
  llama_token *cached;
  int32_t n_cached;
  llama_token *tokens[MAX_TEXTS];
  struct node *nodes;
};

static void log_errors(enum ggml_log_level level, const char *text, void *data) {
  (void)data;
  if (level == GGML_LOG_LEVEL_ERROR) fputs(text, stderr);
}

// 失敗したら NULL。原因は libllama が stderr に出す
MOONBIT_FFI_EXPORT
struct zenz *mushin_zenz_load(const uint8_t *path) {
  llama_log_set(log_errors, NULL);
  ggml_backend_load_all();
  llama_backend_init();

  // zenz の gguf は、libllama が知らない pre-tokenizer 名を持つ
  struct llama_model_kv_override overrides[2] = {
      {.tag = LLAMA_KV_OVERRIDE_TYPE_STR, .key = "tokenizer.ggml.pre", .val_str = "gpt-2"},
      {.key = ""},
  };
  struct llama_model_params mparams = llama_model_default_params();
  mparams.n_gpu_layers = 0;
  mparams.kv_overrides = overrides;
  struct llama_model *model = llama_model_load_from_file((const char *)path, mparams);
  if (!model) return NULL;

  struct llama_context_params cparams = llama_context_default_params();
  cparams.n_ctx = 0; // モデルの学習時の長さ
  // 32 以上のバッチは ggml の BLAS バックエンドに回り、zenz の大きさでは 10 倍以上遅い (nixpkgs の llama-cpp で実測)
  cparams.n_ubatch = 31;
  cparams.n_seq_max = MAX_TEXTS;
  // 候補に共通するトークンの KV を共有する
  cparams.kv_unified = true;
  struct llama_context *ctx = llama_init_from_model(model, cparams);
  if (!ctx) {
    llama_model_free(model);
    return NULL;
  }

  struct zenz *z = calloc(1, sizeof *z);
  if (!z) abort();
  z->model = model;
  z->ctx = ctx;
  z->vocab = llama_model_get_vocab(model);
  z->batch = llama_batch_ext_init(ctx);
  z->n_ctx = llama_n_ctx(ctx);
  z->cached = malloc(z->n_ctx * sizeof *z->cached);
  z->nodes = malloc(z->n_ctx * sizeof *z->nodes);
  for (int i = 0; i < MAX_TEXTS; i++) z->tokens[i] = malloc(z->n_ctx * sizeof **z->tokens);
  if (!z->batch || !z->cached || !z->nodes) abort();
  for (int i = 0; i < MAX_TEXTS; i++)
    if (!z->tokens[i]) abort();
  return z;
}

// text を tokens の後ろに足し、足した数か、負の ERR_* を返す
static int32_t tokenize(struct zenz *z, const char *text, llama_token *tokens, int32_t used,
                        bool begin) {
  if (*text == 0) return 0;
  int32_t n = llama_tokenize(z->vocab, text, strlen(text), tokens + used, z->n_ctx - used, begin, true);
  if (n == INT32_MIN || n == 0) return ERR_TOKENIZE;
  return n < 0 ? ERR_CONTEXT_FULL : n;
}

static double log_probability(struct zenz *z, int32_t index, llama_token token) {
  const float *logits = llama_get_logits_ith(z->ctx, index);
  int32_t n = llama_vocab_n_tokens(z->vocab);
  float max = logits[0];
  for (llama_token t = 1; t < n; t++)
    if (logits[t] > max) max = logits[t];
  double sum = 0;
  for (llama_token t = 0; t < n; t++) sum += expf(logits[t] - max);
  return logits[token] - max - log(sum);
}

// texts (NUL 終端の文字列が count 個並ぶ) それぞれの、prompt の続きとしての対数確率を scores に書く。
// すべての文に共通する書き出しの分は含まない。失敗したら負の ERR_*
MOONBIT_FFI_EXPORT
int32_t mushin_zenz_score(struct zenz *z, const uint8_t *prompt, const uint8_t *texts,
                          int32_t count, double *scores) {
  if (count < 1 || count > MAX_TEXTS) abort();
  int32_t lengths[MAX_TEXTS];
  int32_t n_prompt = tokenize(z, (const char *)prompt, z->tokens[0], 0, true);
  if (n_prompt < 0) return n_prompt;
  const char *text = (const char *)texts;
  for (int i = 0; i < count; i++) {
    if (i > 0) memcpy(z->tokens[i], z->tokens[0], n_prompt * sizeof **z->tokens);
    int32_t n = tokenize(z, text, z->tokens[i], n_prompt, false);
    if (n < 0) return n;
    lengths[i] = n_prompt + n;
    scores[i] = 0;
    text += strlen(text) + 1;
  }

  int32_t common = lengths[0];
  for (int i = 1; i < count; i++) {
    int32_t same = 0;
    while (same < common && same < lengths[i] && z->tokens[i][same] == z->tokens[0][same]) same++;
    common = same;
  }
  // 分岐の直前の logits を得るため、共通部分の最後のトークンは必ず計算し直す
  int32_t kept = 0;
  while (kept < common - 1 && kept < z->n_cached && z->cached[kept] == z->tokens[0][kept]) kept++;
  llama_memory_t memory = llama_get_memory(z->ctx);
  if (!llama_memory_seq_rm(memory, -1, kept, -1)) {
    llama_memory_clear(memory, true);
    kept = 0;
  }
  z->n_cached = kept;

  llama_batch_ext_clear(z->batch);
  int32_t n_nodes = 0;
  int32_t path[MAX_TEXTS]; // 文ごとの、いま居る節
  for (int i = 0; i < count; i++) path[i] = -1;
  for (llama_pos pos = kept;; pos++) {
    bool more = false;
    int32_t level = n_nodes; // この位置で足した最初の節
    for (int i = 0; i < count; i++) {
      if (pos >= lengths[i]) continue;
      more = true;
      llama_token token = z->tokens[i][pos];
      int32_t found = -1;
      for (int32_t j = level; j < n_nodes; j++)
        if (z->nodes[j].parent == path[i] && z->nodes[j].token == token) found = j;
      if (found < 0) {
        if (kept + n_nodes >= z->n_ctx) return ERR_CONTEXT_FULL;
        found = n_nodes++;
        int32_t index = llama_batch_ext_add_token(z->batch, i, token);
        if (index < 0 || !llama_batch_ext_set_pos(z->batch, index, &pos)) return ERR_INFERENCE;
        z->nodes[found] = (struct node){.parent = path[i], .token = token, .index = index};
        // 共通部分は次回も使うので、今回使わない系列にも入れる
        if (pos < common)
          for (int s = count; s < MAX_TEXTS; s++)
            if (!llama_batch_ext_add_seq(z->batch, index, s)) return ERR_INFERENCE;
      } else if (!llama_batch_ext_add_seq(z->batch, z->nodes[found].index, i)) {
        return ERR_INFERENCE;
      }
      if (pos >= common - 1 && pos < lengths[i] - 1 &&
          !llama_batch_ext_set_output_logits(z->batch, z->nodes[found].index, true))
        return ERR_INFERENCE;
      path[i] = found;
    }
    if (!more) break;
  }
  if (llama_process(z->ctx, LLAMA_PROCESS_TYPE_DECODE, z->batch) != 0) {
    llama_memory_clear(memory, true);
    z->n_cached = 0;
    return ERR_INFERENCE;
  }
  memcpy(z->cached, z->tokens[0], common * sizeof *z->cached);
  z->n_cached = common;

  int32_t n_common = common - kept; // 先頭の n_common 個の節が共通部分
  for (int i = 0; i < count; i++)
    for (int32_t j = path[i]; j >= n_common; j = z->nodes[j].parent)
      scores[i] += log_probability(z, z->nodes[z->nodes[j].parent].index, z->nodes[j].token);
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t mushin_zenz_is_null(struct zenz *z) { return z == NULL; }
