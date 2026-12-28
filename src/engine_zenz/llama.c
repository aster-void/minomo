#include <ggml-backend.h>
#include <limits.h>
#include <llama.h>
#include <moonbit.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// llama.mbt の LlamaError と対応する
enum {
  ERR_TOKENIZE = -1,
  ERR_CONTEXT_FULL = -2,
  ERR_INFERENCE = -3,
  ERR_RUNAWAY = -4,
};

struct zenz {
  struct llama_model *model;
  struct llama_context *ctx;
  const struct llama_vocab *vocab;
  struct llama_batch_ext *batch;
  int32_t n_ctx;
  // KV キャッシュに入っているトークン列
  llama_token *cached;
  int32_t n_cached;
  // cached のうちプロンプトの長さ。残りは変換結果
  int32_t n_prompt;
  llama_token *prompt;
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
  // 増やすほど CPU 時間の合計が増える。1 → 2 → 4 で、推論時間は 1 → 0.6 → 0.4 倍、CPU 時間は 1 → 1.2 → 1.6 倍 (Ryzen 7 7735HS で実測)
  cparams.n_threads = 2;
  cparams.n_threads_batch = 2;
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
  z->prompt = malloc(z->n_ctx * sizeof *z->prompt);
  if (!z->batch || !z->cached || !z->prompt) abort();
  return z;
}

// tokens を KV キャッシュの末尾に足し、最後の n_logits 個のトークンの logits を計算する
static bool feed(struct zenz *z, const llama_token *tokens, int32_t n, int32_t n_logits) {
  llama_batch_ext_clear(z->batch);
  for (int32_t i = 0; i < n; i++) {
    int32_t index = llama_batch_ext_add_token(z->batch, 0, tokens[i]);
    if (index < 0) return false;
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

static void clear_cache(struct zenz *z) {
  llama_memory_clear(llama_get_memory(z->ctx), true);
  z->n_cached = 0;
  z->n_prompt = 0;
}

static bool truncate_cache(struct zenz *z, int32_t n) {
  if (n < z->n_cached && !llama_memory_seq_rm(llama_get_memory(z->ctx), 0, n, -1)) return false;
  z->n_cached = n;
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

// prompt の続きを貪欲に生成して out に書き、バイト数を返す。失敗したら負の ERR_*
MOONBIT_FFI_EXPORT
int32_t mushin_zenz_generate(struct zenz *z, const uint8_t *prompt, int32_t prompt_len,
                             uint8_t *out, int32_t out_cap) {
  int32_t n = llama_tokenize(z->vocab, (const char *)prompt, prompt_len, z->prompt, z->n_ctx,
                             true, true);
  if (n == INT32_MIN || n == 0) return ERR_TOKENIZE;
  if (n < 0) return ERR_CONTEXT_FULL;

  int32_t common = 0;
  // logits を得るため、最後のトークンは必ず計算し直す
  while (common < n - 1 && common < z->n_cached && z->cached[common] == z->prompt[common]) common++;

  // 打鍵ごとの変換結果は、前回の変換結果と先頭の大部分が一致する。前回の変換結果をプロンプトに
  // 続けて一括で計算し、貪欲な生成と一致する所まで採用する (speculative decoding)
  int32_t n_draft = z->n_cached - z->n_prompt;
  if (n_draft > z->n_ctx - n) n_draft = z->n_ctx - n;
  memcpy(z->prompt + n, z->cached + z->n_prompt, n_draft * sizeof *z->cached);

  int32_t batch_start = common;
  if (!truncate_cache(z, common) ||
      !feed(z, z->prompt + common, n + n_draft - common, n_draft + 1)) {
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
