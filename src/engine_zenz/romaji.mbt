///|
/// ローマ字の解釈結果。`pending` は、続きの打鍵でかなが決まる末尾 (`k`・`sh`)。
priv struct Reading {
  kana : String
  pending : String
}

///|
let table : Map[String, String] = {
  "a": "あ",
  "i": "い",
  "u": "う",
  "e": "え",
  "o": "お",
  "ka": "か",
  "ki": "き",
  "ku": "く",
  "ke": "け",
  "ko": "こ",
  "kya": "きゃ",
  "kyi": "きぃ",
  "kyu": "きゅ",
  "kye": "きぇ",
  "kyo": "きょ",
  "ga": "が",
  "gi": "ぎ",
  "gu": "ぐ",
  "ge": "げ",
  "go": "ご",
  "gya": "ぎゃ",
  "gyi": "ぎぃ",
  "gyu": "ぎゅ",
  "gye": "ぎぇ",
  "gyo": "ぎょ",
  "sa": "さ",
  "si": "し",
  "su": "す",
  "se": "せ",
  "so": "そ",
  "sha": "しゃ",
  "shi": "し",
  "shu": "しゅ",
  "she": "しぇ",
  "sho": "しょ",
  "sya": "しゃ",
  "syi": "しぃ",
  "syu": "しゅ",
  "sye": "しぇ",
  "syo": "しょ",
  "za": "ざ",
  "zi": "じ",
  "zu": "ず",
  "ze": "ぜ",
  "zo": "ぞ",
  "ja": "じゃ",
  "ji": "じ",
  "ju": "じゅ",
  "je": "じぇ",
  "jo": "じょ",
  "jya": "じゃ",
  "jyi": "じぃ",
  "jyu": "じゅ",
  "jye": "じぇ",
  "jyo": "じょ",
  "zya": "じゃ",
  "zyi": "じぃ",
  "zyu": "じゅ",
  "zye": "じぇ",
  "zyo": "じょ",
  "ta": "た",
  "ti": "ち",
  "tu": "つ",
  "te": "て",
  "to": "と",
  "chi": "ち",
  "tsu": "つ",
  "cha": "ちゃ",
  "chu": "ちゅ",
  "che": "ちぇ",
  "cho": "ちょ",
  "tya": "ちゃ",
  "tyi": "ちぃ",
  "tyu": "ちゅ",
  "tye": "ちぇ",
  "tyo": "ちょ",
  "tsa": "つぁ",
  "tsi": "つぃ",
  "tse": "つぇ",
  "tso": "つぉ",
  "tha": "てゃ",
  "thi": "てぃ",
  "thu": "てゅ",
  "the": "てぇ",
  "tho": "てょ",
  "twu": "とぅ",
  "da": "だ",
  "di": "ぢ",
  "du": "づ",
  "de": "で",
  "do": "ど",
  "dya": "ぢゃ",
  "dyi": "ぢぃ",
  "dyu": "ぢゅ",
  "dye": "ぢぇ",
  "dyo": "ぢょ",
  "dha": "でゃ",
  "dhi": "でぃ",
  "dhu": "でゅ",
  "dhe": "でぇ",
  "dho": "でょ",
  "dwu": "どぅ",
  "na": "な",
  "ni": "に",
  "nu": "ぬ",
  "ne": "ね",
  "no": "の",
  "nya": "にゃ",
  "nyi": "にぃ",
  "nyu": "にゅ",
  "nye": "にぇ",
  "nyo": "にょ",
  "nn": "ん",
  "n'": "ん",
  "xn": "ん",
  "ha": "は",
  "hi": "ひ",
  "hu": "ふ",
  "he": "へ",
  "ho": "ほ",
  "hya": "ひゃ",
  "hyi": "ひぃ",
  "hyu": "ひゅ",
  "hye": "ひぇ",
  "hyo": "ひょ",
  "fu": "ふ",
  "fa": "ふぁ",
  "fi": "ふぃ",
  "fe": "ふぇ",
  "fo": "ふぉ",
  "fya": "ふゃ",
  "fyu": "ふゅ",
  "fyo": "ふょ",
  "ba": "ば",
  "bi": "び",
  "bu": "ぶ",
  "be": "べ",
  "bo": "ぼ",
  "bya": "びゃ",
  "byi": "びぃ",
  "byu": "びゅ",
  "bye": "びぇ",
  "byo": "びょ",
  "pa": "ぱ",
  "pi": "ぴ",
  "pu": "ぷ",
  "pe": "ぺ",
  "po": "ぽ",
  "pya": "ぴゃ",
  "pyi": "ぴぃ",
  "pyu": "ぴゅ",
  "pye": "ぴぇ",
  "pyo": "ぴょ",
  "ma": "ま",
  "mi": "み",
  "mu": "む",
  "me": "め",
  "mo": "も",
  "mya": "みゃ",
  "myi": "みぃ",
  "myu": "みゅ",
  "mye": "みぇ",
  "myo": "みょ",
  "ya": "や",
  "yu": "ゆ",
  "yo": "よ",
  "ye": "いぇ",
  "ra": "ら",
  "ri": "り",
  "ru": "る",
  "re": "れ",
  "ro": "ろ",
  "rya": "りゃ",
  "ryi": "りぃ",
  "ryu": "りゅ",
  "rye": "りぇ",
  "ryo": "りょ",
  "wa": "わ",
  "wo": "を",
  "wi": "うぃ",
  "we": "うぇ",
  "wha": "うぁ",
  "who": "うぉ",
  "va": "ゔぁ",
  "vi": "ゔぃ",
  "vu": "ゔ",
  "ve": "ゔぇ",
  "vo": "ゔぉ",
  "xa": "ぁ",
  "xi": "ぃ",
  "xu": "ぅ",
  "xe": "ぇ",
  "xo": "ぉ",
  "la": "ぁ",
  "li": "ぃ",
  "lu": "ぅ",
  "le": "ぇ",
  "lo": "ぉ",
  "xya": "ゃ",
  "xyu": "ゅ",
  "xyo": "ょ",
  "lya": "ゃ",
  "lyu": "ゅ",
  "lyo": "ょ",
  "xtu": "っ",
  "xtsu": "っ",
  "ltu": "っ",
  "ltsu": "っ",
  "xwa": "ゎ",
  "lwa": "ゎ",
}

///|
/// `table` のキーの真の接頭辞すべて。
let prefixes : Set[String] = {
  let set = Set([])
  for key in table.keys() {
    let chars = key.to_array()
    for n in 1..<chars.length() {
      set.insert(String::from_array(chars[:n]))
    }
  }
  set
}

///|
/// 促音になる子音。`nn` は「ん」。
fn doubles(c : Char) -> Bool {
  c is ('b'..<='d' | 'f'..<='h' | 'j'..<='m' | 'p'..<='t' | 'v'..<='z')
}

///|
fn is_kana(c : Char) -> Bool {
  c is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ')
}

///|
/// `-` は、かなの直後なら長音にする。
/// ローマ字として解釈できない文字は、そのまま `kana` に含める。
/// 末尾の `n` は「ん」にする。ライブ変換の結果はそのまま確定されうるので、`hon` を「ほn」のまま残せない。
fn read(raw : String) -> Reading {
  let kana : Array[Char] = []
  let mut pending = ""
  for c in raw {
    let mut next = "\{pending}\{c}"
    // next が何の接頭辞でもないとき、先頭の 1 文字を確定して残りを解釈し直す
    while next != "" && !table.contains(next) && !prefixes.contains(next) {
      let chars = next.to_array()
      let head = chars[0]
      kana.push(
        if head == 'n' && chars.length() > 1 {
          'ん'
        } else if chars.length() > 1 && head == chars[1] && doubles(head) {
          'っ'
        } else if head == '-' && kana.last() is Some(last) && is_kana(last) {
          'ー'
        } else {
          head
        },
      )
      next = String::from_array(chars[1:])
    }
    match table.get(next) {
      Some(k) => {
        kana.append(k.to_array())
        pending = ""
      }
      None => pending = next
    }
  }
  if pending == "n" {
    kana.push('ん')
    pending = ""
  }
  { kana: String::from_array(kana), pending, }
}

///|
fn to_katakana(hiragana : String) -> String {
  String::from_array(
    hiragana
    .to_array()
    .map(c => {
      if c is ('ぁ'..<='ゖ') {
        (c.to_int() + 0x60).unsafe_to_char()
      } else {
        c
      }
    }),
  )
}
