///|
/// 英数字に挟まれた句点を `.` に戻す (`foo.sendTo`)。打鍵のうちは `desu.korekara` と区別できないので、変換結果で判定する。
pub(all) struct WordDot {}

///|
pub impl @plugins.Plugin for WordDot with fn postprocess(_, left~, text) {
  let chars = left.to_array()
  let start = chars.length()
  chars.append(text.to_array())
  let is_word = i => chars.get(i) is Some('a'..<='z' | 'A'..<='Z' | '0'..<='9')
  for i in start..<chars.length() {
    if chars[i] is '。' && is_word(i - 1) && is_word(i + 1) {
      chars[i] = '.'
    }
  }
  String::from_array(chars[start:])
}
