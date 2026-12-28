#include <fcntl.h>
#include <moonbit.h>
#include <unistd.h>

// 打鍵の記録なので、作成するファイルは本人だけが読めるようにする
MOONBIT_FFI_EXPORT
int32_t mushin_append_file(const uint8_t *path, const uint8_t *bytes, int32_t size) {
  int file = open((const char *)path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0600);
  if (file < 0) return 0;
  int32_t ok = write(file, bytes, size) == size;
  return close(file) == 0 && ok;
}
