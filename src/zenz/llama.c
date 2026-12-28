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
  ERR_RUNAWAY = -4,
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
  // KV キャッシュの全系列の先頭にあるトークン列。採点なら、前回のすべての文に共通した書き出し
  llama_token *cached;
  int32_t n_cached;
  // cached のうちプロンプトの長さ。残りは、直前に生成した変換結果
  int32_t n_prompt;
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
  // 整数内積を使うと、Radeon 680M (RADV) では推論の数 % がでたらめな結果になる (llama.cpp v1.2.0 と b13743 で確認)
  setenv("GGML_VK_DISABLE_INTEGER_DOT_PRODUCT", "1", 1);
  ggml_backend_load_all();
  llama_backend_init();

  // zenz の gguf は、libllama が知らない pre-tokenizer 名を持つ
  struct llama_model_kv_override overrides[2] = {
      {.tag = LLAMA_KV_OVERRIDE_TYPE_STR, .key = "tokenizer.ggml.pre", .val_str = "gpt-2"},
      {.key = ""},
  };
  struct llama_model_params mparams = llama_model_default_params();
  mparams.kv_overrides = overrides;
  struct llama_model *model = llama_model_load_from_file((const char *)path, mparams);
  if (!model) return NULL;

  struct llama_context_params cparams = llama_context_default_params();
  cparams.n_ctx = 0; // モデルの学習時の長さ
  // 32 以上のバッチは ggml の BLAS バックエンドに回り、zenz の大きさでは 10 倍以上遅い (nixpkgs の llama-cpp で実測)
  cparams.n_ubatch = 31;
  // 増やすほど CPU 時間の合計が増える。1 → 2 → 4 で、推論時間は 1 → 0.6 → 0.4 倍、CPU 時間は 1 → 1.2 → 1.6 倍 (Ryzen 7 7735HS で実測)
  cparams.n_threads = 2;
  cparams.n_threads_batch = 2;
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

static void clear_cache(struct zenz *z) {
  llama_memory_clear(llama_get_memory(z->ctx), true);
  z->n_cached = 0;
  z->n_prompt = 0;
}

// n_cached より後ろには、採点した文の、共通でない部分が残っていることがある
static bool truncate_cache(struct zenz *z, int32_t n) {
  if (!llama_memory_seq_rm(llama_get_memory(z->ctx), -1, n, -1)) return false;
  z->n_cached = n;
  return true;
}

// KV キャッシュから tokens[0] の先頭 n 個と一致しない部分を除き、残した数を返す。
// 続きの logits を得るため、最後のトークンは必ず計算し直す
static int32_t reuse_cache(struct zenz *z, int32_t n) {
  int32_t kept = 0;
  while (kept < n - 1 && kept < z->n_cached && z->cached[kept] == z->tokens[0][kept]) kept++;
  if (!truncate_cache(z, kept)) clear_cache(z);
  return z->n_cached;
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
  int32_t kept = reuse_cache(z, common);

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
    clear_cache(z);
    return ERR_INFERENCE;
  }
  memcpy(z->cached, z->tokens[0], common * sizeof *z->cached);
  z->n_cached = common;
  z->n_prompt = common;

  int32_t n_common = common - kept; // 先頭の n_common 個の節が共通部分
  for (int i = 0; i < count; i++)
    for (int32_t j = path[i]; j >= n_common; j = z->nodes[j].parent)
      scores[i] += log_probability(z, z->nodes[z->nodes[j].parent].index, z->nodes[j].token);
  return 0;
}

// tokens を KV キャッシュの全系列の末尾に足し、最後の n_logits 個のトークンの logits を計算する
static bool feed(struct zenz *z, const llama_token *tokens, int32_t n, int32_t n_logits) {
  llama_batch_ext_clear(z->batch);
  for (int32_t i = 0; i < n; i++) {
    int32_t index = llama_batch_ext_add_token(z->batch, 0, tokens[i]);
    if (index < 0) return false;
    for (int s = 1; s < MAX_TEXTS; s++)
      if (!llama_batch_ext_add_seq(z->batch, index, s)) return false;
    llama_pos pos = z->n_cached + i;
    if (!llama_batch_ext_set_pos(z->batch, index, &pos)) return false;
    if (i >= n - n_logits && !llama_batch_ext_set_output_logits(z->batch, index, true))
      return false;
  }
  if (llama_process(z->ctx, LLAMA_PROCESS_TYPE_DECODE, z->batch) != 0) return false;
  memcpy(z->cached + z->n_cached, tokens, n * sizeof *tokens);
  z->n_cached += n;
  return true;
}

// index は、直近の feed に渡した tokens の添字
static llama_token most_likely(struct zenz *z, int32_t index) {
  const float *logits = llama_get_logits_ith(z->ctx, index);
  int32_t n = llama_vocab_n_tokens(z->vocab);
  llama_token best = 0;
  for (llama_token t = 1; t < n; t++)
    if (logits[t] > logits[best]) best = t;
  return best;
}

// prompt (NUL 終端) の続きを貪欲に生成して out に書き、バイト数を返す。失敗したら負の ERR_*
MOONBIT_FFI_EXPORT
int32_t mushin_zenz_generate(struct zenz *z, const uint8_t *prompt, uint8_t *out,
                             int32_t out_cap) {
  int32_t n = tokenize(z, (const char *)prompt, z->tokens[0], 0, true);
  if (n < 0) return n;

  // 打鍵ごとの変換結果は、前回の変換結果と先頭の大部分が一致する。前回の変換結果をプロンプトに
  // 続けて一括で計算し、貪欲な生成と一致する所まで採用する (speculative decoding)
  int32_t n_draft = z->n_cached - z->n_prompt;
  if (n_draft > z->n_ctx - n) n_draft = z->n_ctx - n;
  memcpy(z->tokens[0] + n, z->cached + z->n_prompt, n_draft * sizeof *z->cached);

  int32_t batch_start = reuse_cache(z, n);
  if (!feed(z, z->tokens[0] + batch_start, n + n_draft - batch_start, n_draft + 1)) {
    clear_cache(z);
    return ERR_INFERENCE;
  }
  z->n_prompt = n;

  int32_t written = 0;
  // 変換結果が読みを含むプロンプトより長くなるのは、同じ語を繰り返す異常な生成
  for (int32_t end = n; end <= 2 * n; end++) {
    llama_token token = most_likely(z, end - 1 - batch_start);
    bool finished = llama_vocab_is_eog(z->vocab, token);
    int32_t len = 0;
    if (!finished) {
      len = llama_token_to_piece(z->vocab, token, (char *)out + written, out_cap - written, 0,
                                 true);
      if (len < 0) return ERR_RUNAWAY;
      // 0xEE で始まるのは zenz の制御文字 (U+EE00〜) だけ。読みを変換し終えると、EOG の代わりに
      // U+EE08 (変換済みの読みの終わりを示す区切り) を出力し、読みに無い続きを生成し始めることがある
      finished = len > 0 && out[written] == 0xEE;
    }
    if (!finished && end < z->n_cached && z->cached[end] == token) {
      written += len;
      continue;
    }
    if (!truncate_cache(z, end)) {
      clear_cache(z);
      return ERR_INFERENCE;
    }
    if (finished) return written;
    written += len;
    if (end == z->n_ctx) return ERR_CONTEXT_FULL;
    batch_start = end;
    if (!feed(z, &token, 1, 1)) {
      clear_cache(z);
      return ERR_INFERENCE;
    }
  }
  return ERR_RUNAWAY;
}

MOONBIT_FFI_EXPORT
int32_t mushin_zenz_is_null(struct zenz *z) { return z == NULL; }
