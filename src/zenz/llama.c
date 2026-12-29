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
#define MAX_TEXTS 20

// KV キャッシュの系列の数。候補は打鍵ごとに入れ替わり、数打鍵の後に戻ってくることが多いので、過去の候補を残す。
// 24 個残すと、361 打鍵の試験で、1 打鍵に計算し直す文字数の最大が 255 から 48 に減る。56 個でも 35 までしか減らない (候補が 12 個のとき)。
// 候補が 20 個で、系列を 48 → 64 → 104 個にすると、1739 打鍵の応答時間の最大は 237 → 174 → 131 ms に減る。平均は変わらない (Ryzen 7 7735HS で実測)
#define MAX_SEQS 104
// 採点では、引き継ぎ元と書き込み先に、文ごとに別の系列を使う
_Static_assert(MAX_SEQS >= 2 * MAX_TEXTS, "系列が足りない");

struct seq {
  // KV キャッシュに入っているトークン列
  llama_token *tokens;
  int32_t n;
  // それぞれのトークンの、直前までに続く対数確率。計算していなければ NaN
  double *scores;
  // 最後に使った採点の番号。大きいほど新しい
  int64_t used;
};

struct zenz {
  struct llama_model *model;
  struct llama_context *ctx;
  const struct llama_vocab *vocab;
  struct llama_batch_ext *batch;
  int32_t n_ctx;
  struct seq seqs[MAX_SEQS];
  // 採点した回数
  int64_t clock;
  // 直前に生成したときの、プロンプトの長さ。生成は系列 0 だけを使い、系列の残りは変換結果
  int32_t n_prompt;
  llama_token *tokens[MAX_TEXTS];
  // 文ごとの、バッチの中の位置
  int32_t *indices[MAX_TEXTS];
};

static void log_errors(enum ggml_log_level level, const char *text, void *data) {
  (void)data;
  if (level == GGML_LOG_LEVEL_ERROR) fputs(text, stderr);
}

// 失敗したら NULL。原因は libllama が stderr に出す
MOONBIT_FFI_EXPORT
struct zenz *minomo_zenz_load(const uint8_t *path) {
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
  cparams.n_seq_max = MAX_SEQS;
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
  if (!z->batch) abort();
  for (int i = 0; i < MAX_TEXTS; i++) {
    z->tokens[i] = malloc(z->n_ctx * sizeof **z->tokens);
    z->indices[i] = malloc(z->n_ctx * sizeof **z->indices);
    if (!z->tokens[i] || !z->indices[i]) abort();
  }
  for (int s = 0; s < MAX_SEQS; s++) {
    z->seqs[s].tokens = malloc(z->n_ctx * sizeof *z->seqs[s].tokens);
    z->seqs[s].scores = malloc(z->n_ctx * sizeof *z->seqs[s].scores);
    if (!z->seqs[s].tokens || !z->seqs[s].scores) abort();
  }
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
  for (int s = 0; s < MAX_SEQS; s++) z->seqs[s].n = 0;
  z->n_prompt = 0;
}

static bool truncate_seq(struct zenz *z, int32_t s, int32_t n) {
  if (!llama_memory_seq_rm(llama_get_memory(z->ctx), s, n, -1)) return false;
  z->seqs[s].n = n;
  return true;
}

// 最も長く使っていない系列。skip の系列は除く。空の系列を優先する
static int32_t oldest_seq(const struct zenz *z, const bool *skip) {
  int32_t oldest = -1;
  for (int s = 0; s < MAX_SEQS; s++) {
    if (skip[s]) continue;
    if (z->seqs[s].n == 0) return s;
    if (oldest < 0 || z->seqs[s].used < z->seqs[oldest].used) oldest = s;
  }
  return oldest;
}

static int32_t common_length(const llama_token *a, int32_t n_a, const llama_token *b, int32_t n_b) {
  int32_t n = 0;
  while (n < n_a && n < n_b && a[n] == b[n]) n++;
  return n;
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
int32_t minomo_zenz_score(struct zenz *z, const uint8_t *prompt, const uint8_t *texts,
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

  // 書き出しが同じ文は、分かれる所まで 1 つのトークンを共有する
  int32_t shared[MAX_TEXTS][MAX_TEXTS];
  int32_t longest = 0;
  int32_t n_cells = 0;
  for (int i = 0; i < count; i++) {
    int32_t most = 0;
    for (int j = 0; j < i; j++) {
      shared[i][j] = common_length(z->tokens[i], lengths[i], z->tokens[j], lengths[j]);
      if (shared[i][j] > most) most = shared[i][j];
    }
    if (lengths[i] > longest) longest = lengths[i];
    n_cells += lengths[i] - most;
  }
  if (n_cells > z->n_ctx) return ERR_CONTEXT_FULL;

  // 打鍵ごとの候補は、過去のいずれかの候補と書き出しの大部分が一致する。最も長く一致する系列から
  // KV と対数確率を引き継ぎ、残りだけを計算する
  llama_memory_t memory = llama_get_memory(z->ctx);
  z->clock++;
  z->n_prompt = 0;
  int32_t sources[MAX_TEXTS];
  int32_t sames[MAX_TEXTS];
  // 引き継ぎ元か、今回の文を書き込んだ系列
  bool busy[MAX_SEQS] = {false};
  for (int i = 0; i < count; i++) {
    int32_t source = 0;
    int32_t same = 0;
    for (int s = 0; s < MAX_SEQS; s++) {
      struct seq *seq = &z->seqs[s];
      int32_t n = common_length(z->tokens[i], lengths[i], seq->tokens, seq->n);
      // 前回はプロンプトだった部分には、対数確率が無い
      for (int32_t p = n_prompt; p < n; p++)
        if (isnan(seq->scores[p])) n = p;
      if (n > same) {
        source = s;
        same = n;
      }
    }
    sources[i] = source;
    sames[i] = same;
    busy[source] = true;
  }
  int32_t targets[MAX_TEXTS];
  int32_t kept[MAX_TEXTS];
  for (int i = 0; i < count; i++) {
    int32_t source = sources[i];
    int32_t same = sames[i];
    int32_t target = targets[i] = oldest_seq(z, busy);
    busy[target] = true;
    llama_memory_seq_rm(memory, target, -1, -1);
    struct seq *seq = &z->seqs[target];
    memcpy(seq->tokens, z->tokens[i], lengths[i] * sizeof *seq->tokens);
    memcpy(seq->scores, z->seqs[source].scores, same * sizeof *seq->scores);
    for (int32_t p = same; p < lengths[i]; p++) seq->scores[p] = NAN;
    seq->n = lengths[i];
    seq->used = z->clock;
    // 続きの logits を得るため、引き継ぐ最後のトークンは計算し直す
    kept[i] = same == lengths[i] || same == 0 ? same : same - 1;
    if (kept[i] > 0) llama_memory_seq_cp(memory, source, target, 0, kept[i]);
  }
  // 今回の文の書き出しになっている系列は、残しても使い道が無い
  for (int s = 0; s < MAX_SEQS; s++) {
    struct seq *seq = &z->seqs[s];
    if (seq->used == z->clock) continue;
    for (int i = 0; i < count && seq->n > 0; i++)
      if (common_length(z->tokens[i], lengths[i], seq->tokens, seq->n) == seq->n) {
        llama_memory_seq_rm(memory, s, -1, -1);
        seq->n = 0;
      }
  }

  llama_batch_ext_clear(z->batch);
  bool batched = false;
  for (llama_pos pos = 0; pos < longest; pos++) {
    for (int i = 0; i < count; i++) {
      if (pos < kept[i] || pos >= lengths[i]) continue;
      int32_t index = -1;
      for (int j = 0; j < i && index < 0; j++)
        if (shared[i][j] > pos && kept[j] == kept[i]) index = z->indices[j][pos];
      bool ok = true;
      if (index < 0) {
        index = llama_batch_ext_add_token(z->batch, targets[i], z->tokens[i][pos]);
        ok = index >= 0 && llama_batch_ext_set_pos(z->batch, index, &pos);
        batched = true;
      } else {
        ok = llama_batch_ext_add_seq(z->batch, index, targets[i]);
      }
      if (ok && pos >= n_prompt - 1 && pos < lengths[i] - 1)
        ok = llama_batch_ext_set_output_logits(z->batch, index, true);
      if (!ok) {
        clear_cache(z);
        return ERR_INFERENCE;
      }
      z->indices[i][pos] = index;
    }
  }
  if (batched) {
    int32_t result;
    // 1 は、KV キャッシュに空きが無い。過去の系列を古い順に捨てる
    while ((result = llama_process(z->ctx, LLAMA_PROCESS_TYPE_DECODE, z->batch)) == 1) {
      bool current[MAX_SEQS];
      for (int s = 0; s < MAX_SEQS; s++)
        current[s] = z->seqs[s].n == 0 || z->seqs[s].used == z->clock;
      int32_t oldest = oldest_seq(z, current);
      if (oldest < 0) break;
      llama_memory_seq_rm(memory, oldest, -1, -1);
      z->seqs[oldest].n = 0;
    }
    if (result != 0) {
      clear_cache(z);
      // 今回の文だけでも、引き継いだ系列どうしで同じトークンが重複していると空きが無くなる
      return result == 1 ? ERR_CONTEXT_FULL : ERR_INFERENCE;
    }
  }

  int32_t common = lengths[0];
  for (int i = 1; i < count; i++)
    if (shared[i][0] < common) common = shared[i][0];
  for (int i = 0; i < count; i++) {
    struct seq *seq = &z->seqs[targets[i]];
    for (int32_t p = n_prompt; p < lengths[i]; p++) {
      if (isnan(seq->scores[p])) {
        for (int j = 0; j < i; j++)
          if (shared[i][j] > p) seq->scores[p] = z->seqs[targets[j]].scores[p];
        if (isnan(seq->scores[p]))
          seq->scores[p] = log_probability(z, z->indices[i][p - 1], seq->tokens[p]);
      }
      if (p >= common) scores[i] += seq->scores[p];
    }
  }
  return 0;
}

// tokens を系列 0 の末尾に足し、最後の n_logits 個のトークンの logits を計算する
static bool feed(struct zenz *z, const llama_token *tokens, int32_t n, int32_t n_logits) {
  struct seq *seq = &z->seqs[0];
  llama_batch_ext_clear(z->batch);
  for (int32_t i = 0; i < n; i++) {
    int32_t index = llama_batch_ext_add_token(z->batch, 0, tokens[i]);
    if (index < 0) return false;
    llama_pos pos = seq->n + i;
    if (!llama_batch_ext_set_pos(z->batch, index, &pos)) return false;
    if (i >= n - n_logits && !llama_batch_ext_set_output_logits(z->batch, index, true))
      return false;
  }
  if (llama_process(z->ctx, LLAMA_PROCESS_TYPE_DECODE, z->batch) != 0) return false;
  memcpy(seq->tokens + seq->n, tokens, n * sizeof *tokens);
  for (int32_t i = 0; i < n; i++) seq->scores[seq->n + i] = NAN;
  seq->n += n;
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
int32_t minomo_zenz_generate(struct zenz *z, const uint8_t *prompt, uint8_t *out,
                             int32_t out_cap) {
  int32_t n = tokenize(z, (const char *)prompt, z->tokens[0], 0, true);
  if (n < 0) return n;

  // 打鍵ごとの変換結果は、前回の変換結果と先頭の大部分が一致する。前回の変換結果をプロンプトに
  // 続けて一括で計算し、貪欲な生成と一致する所まで採用する (speculative decoding)
  struct seq *seq = &z->seqs[0];
  int32_t n_draft = seq->n - z->n_prompt;
  if (n_draft > z->n_ctx - n) n_draft = z->n_ctx - n;
  memcpy(z->tokens[0] + n, seq->tokens + z->n_prompt, n_draft * sizeof *seq->tokens);

  // 続きの logits を得るため、プロンプトの最後のトークンは必ず計算し直す
  int32_t batch_start = common_length(z->tokens[0], n - 1, seq->tokens, seq->n);
  if (!truncate_seq(z, 0, batch_start) ||
      !feed(z, z->tokens[0] + batch_start, n + n_draft - batch_start, n_draft + 1)) {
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
    if (!finished && end < seq->n && seq->tokens[end] == token) {
      written += len;
      continue;
    }
    if (!truncate_seq(z, 0, end)) {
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
int32_t minomo_zenz_is_null(struct zenz *z) { return z == NULL; }
