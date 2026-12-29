#include <moonbit.h>
#include <stdio.h>

// 失敗したら空の Bytes
MOONBIT_FFI_EXPORT
moonbit_bytes_t minomo_read_file(const uint8_t *path) {
  moonbit_bytes_t bytes = NULL;
  FILE *file = fopen((const char *)path, "rb");
  if (file && fseek(file, 0, SEEK_END) == 0) {
    long size = ftell(file);
    if (size > 0 && size <= INT32_MAX) {
      rewind(file);
      bytes = moonbit_make_bytes(size, 0);
      if (fread(bytes, 1, size, file) != (size_t)size) {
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
