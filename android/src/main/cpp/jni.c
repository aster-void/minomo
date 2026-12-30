// MoonBit (src/connection/jni・src/cmd/android) と Engine.kt をつなぐ。
// Engine.run のスレッドだけが実行する。
#include <android/log.h>
#include <inttypes.h>
#include <jni.h>
#include <llama.h>
#include <moonbit.h>
#include <moonbit_runtime.h>
#include <stdio.h>

// どちらも APK の中の libminomo.so から直接 mmap されるので、展開したファイルも匿名メモリも作らない。
// llama.cpp は、ファイルの中の位置が 32 の倍数でないモデルを mmap できない
_Alignas(32) static const uint8_t model[] = {
#embed MINOMO_MODEL
};

// MoonBit の Bytes リテラルと同じ形。参照カウントを変更されない
static const struct {
  struct moonbit_object header;
  uint8_t bytes[MINOMO_DICTIONARY_SIZE];
} dictionary = {
    {Moonbit_make_static_rc(moonbit_BLOCK_KIND_VAL_ARRAY), MINOMO_DICTIONARY_SIZE},
    {
#embed MINOMO_DICTIONARY
    },
};

static JNIEnv *env;
static jobject engine;
static jmethodID receive, send, has_pending;

void minomo_android_run(void);

moonbit_bytes_t minomo_jni_dictionary(void) { return (moonbit_bytes_t)dictionary.bytes; }

static jstring to_java(moonbit_string_t text) {
  return (*env)->NewString(env, text, Moonbit_array_length(text));
}

void minomo_jni_fatal(moonbit_string_t reason) {
  const char *text = (*env)->GetStringUTFChars(env, to_java(reason), NULL);
  __android_log_assert(NULL, "minomo", "%s", text ? text : "");
}

static void check(void) {
  if ((*env)->ExceptionCheck(env)) (*env)->FatalError(env, "minomo: Engine.kt の例外");
}

moonbit_string_t minomo_jni_receive(void) {
  jstring text = (*env)->CallObjectMethod(env, engine, receive);
  check();
  jsize length = (*env)->GetStringLength(env, text);
  moonbit_string_t copy = moonbit_make_string_raw(length);
  (*env)->GetStringRegion(env, text, 0, length, copy);
  (*env)->DeleteLocalRef(env, text);
  return copy;
}

void minomo_jni_send(moonbit_string_t id, moonbit_string_t effects) {
  jstring java_id = to_java(id);
  jstring java_effects = to_java(effects);
  (*env)->CallVoidMethod(env, engine, send, java_id, java_effects);
  check();
  (*env)->DeleteLocalRef(env, java_id);
  (*env)->DeleteLocalRef(env, java_effects);
}

int32_t minomo_jni_has_pending(void) {
  jboolean pending = (*env)->CallBooleanMethod(env, engine, has_pending);
  check();
  return pending;
}

// src/zenz/llama.c の llama_model_load_from_file を、リンカーの --wrap でこの関数に置き換える
struct llama_model *__wrap_llama_model_load_from_file(const char *path,
                                                      struct llama_model_params params) {
  (void)path;
  // libminomo.so は APK の中にあるので、mmap されたファイルと位置を調べる
  FILE *maps = fopen("/proc/self/maps", "r");
  if (!maps) return NULL;
  char line[1024], file_path[1024];
  uintptr_t start, end, offset;
  FILE *file = NULL;
  while (!file && fgets(line, sizeof line, maps)) {
    if (sscanf(line, "%" SCNxPTR "-%" SCNxPTR " %*s %" SCNxPTR " %*s %*s %1023s", &start, &end,
               &offset, file_path) == 4 &&
        start <= (uintptr_t)model && (uintptr_t)model < end) {
      file = fopen(file_path, "rb");
      if (!file) break;
      fseeko(file, offset + ((uintptr_t)model - start), SEEK_SET);
    }
  }
  fclose(maps);
  if (!file) return NULL;
  struct llama_model *loaded = llama_model_load_from_file_ptr(file, params);
  fclose(file);
  return loaded;
}

JNIEXPORT void JNICALL Java_io_github_aster_1void_minomo_Engine_run(JNIEnv *e, jobject self) {
  env = e;
  engine = self;
  jclass class = (*env)->GetObjectClass(env, self);
  receive = (*env)->GetMethodID(env, class, "receive", "()Ljava/lang/String;");
  send = (*env)->GetMethodID(env, class, "send", "(Ljava/lang/String;Ljava/lang/String;)V");
  has_pending = (*env)->GetMethodID(env, class, "hasPending", "()Z");
  check();
  moonbit_init();
  minomo_android_run();
}
