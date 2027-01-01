///|
test "keysym と修飾キーを解釈する" {
  let names = [
    (0x61, 0),
    (0x68, 4),
    (0x48, 4 | 2),
    (0xffb5, 0),
    (0x4b6, 0),
    (0xff8d, 0),
    (0xffc7, 1),
    (0xff09, 0),
    (0xfe20, 1),
    (0xff50, 0),
    (0x78, 8),
  ].map(case => read_press(case.0, case.1).map_or("-", press => press.name()))
  assert_eq(names, [
    "a", "C-h", "C-H", "5", "か", "Enter", "S-F10", "Tab", "S-Tab", "Unknown", "M-x",
  ])
  // キーを離した通知・Shift 単独・メディアキー
  for case in [(0x61, 1 << 30), (0xffe1, 0), (0x1008ff13, 0)] {
    assert_true(read_press(case.0, case.1) is None)
  }
}
