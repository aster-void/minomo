///|
test "read_left" {
  // カーソル・選択範囲の端・左の文字列
  for case in [(1, 1, "a"), (2, 1, "a"), (2, 2, "ab"), (5, 5, ""), (-1, -1, "")] {
    let e = @moondbus.Encoder::new()
    write_text(e, "ab")
    e.u32(case.0)
    e.u32(case.1)
    assert_eq(read_left(@moondbus.Decoder::new(e.finish())), case.2)
  }
}
