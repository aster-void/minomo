#include <errno.h>
#include <fcntl.h>
#include <moonbit.h>
#include <stdint.h>
#include <stdio.h>
#include <unistd.h>

// 読めたら *ok を 1 にする。失敗したら空の Bytes
MOONBIT_FFI_EXPORT
moonbit_bytes_t minomo_read_file(const uint8_t *path, int32_t *ok) {
  moonbit_bytes_t bytes = NULL;
  *ok = 0;
  FILE *file = fopen((const char *)path, "rb");
  if (file && fseek(file, 0, SEEK_END) == 0) {
    long size = ftell(file);
    if (size >= 0 && size <= INT32_MAX) {
      rewind(file);
      bytes = moonbit_make_bytes(size, 0);
      if (fread(bytes, 1, size, file) == (size_t)size) {
        *ok = 1;
      } else {
        moonbit_decref(bytes);
        bytes = NULL;
      }
    }
  }
  if (file) fclose(file);
  return bytes ? bytes : moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t minomo_write_file(const uint8_t *path, const uint8_t *bytes, int32_t size) {
  FILE *file = fopen((const char *)path, "wb");
  if (!file) return 0;
  int32_t ok = fwrite(bytes, 1, size, file) == (size_t)size;
  return fclose(file) == 0 && ok;
}

// 打鍵の記録に使うので、作成するファイルは本人だけが読めるようにする
MOONBIT_FFI_EXPORT
int32_t minomo_append_file(const uint8_t *path, const uint8_t *bytes, int32_t size) {
  int file = open((const char *)path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0600);
  if (file < 0) return 0;
  int32_t ok = write(file, bytes, size) == size;
  return close(file) == 0 && ok;
}

// 権限が無いなど、有無を調べられないときは 1 を返し、読むときに失敗させる
MOONBIT_FFI_EXPORT
int32_t minomo_exists(const uint8_t *path) {
  return access((const char *)path, F_OK) == 0 || (errno != ENOENT && errno != ENOTDIR);
}
