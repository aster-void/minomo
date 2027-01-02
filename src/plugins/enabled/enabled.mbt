///|
/// 有効にするキーのミドルウェア。使わないミドルウェアは、この配列から外してビルドする。
pub fn key_middlewares() -> Array[&@plugins.KeyMiddleware] {
  let ime_switch = @ime_switch.ImeSwitch::new()
  [
    @key_bindings.KeyBindings::new([
      (@key.Henkan.press(), ime_switch.turn_on()),
      (@key.Muhenkan.press(), ime_switch.turn_off()),
      (@key.ZenkakuHankaku.press(), ime_switch.toggle()),
      // 割り当てない Esc は、未確定文字列を破棄する
      (@key.Escape.press(), ime_switch.leave()),
      (@key.Escape.press(shift=true), ime_switch.leave()),
      (@key.Char('[').press(control=true), ime_switch.leave()),
      (@key.Char('h').press(control=true), @key_bindings.delete_before_cursor),
      (@key.Char('m').press(control=true), @key_bindings.commit),
      (@key.Down.press(), @key_bindings.next_candidate),
      (@key.Tab.press(), @key_bindings.next_candidate),
      (@key.Tab.press(shift=true), @key_bindings.previous_candidate),
      (@key.Up.press(), @key_bindings.previous_candidate),
      (@key.F(6).press(), @transliterate.hiragana),
      (@key.F(7).press(), @transliterate.katakana),
      (@key.F(8).press(), @transliterate.half_width_katakana),
      (@key.F(9).press(), @transliterate.reading),
      (@key.F(10).press(), @transliterate.as_typed),
      (@key.KanaModifier.press(), @kana_modifier.modify),
      (@key.KanaSemivoiced.press(), @kana_modifier.semivoice),
    ]),
    ime_switch,
    @inside_word.inside_word,
    @slash_command.slash_command,
  ]
}

///|
/// 有効にする変換のミドルウェア。使わないミドルウェアは、この配列から外してビルドする。
/// `before_ligatures` は、記法 (`\alpha`) を記号にした後の打鍵を受け取る位置に加えるミドルウェア。
pub fn convert_middlewares(
  format : @config.Format,
  before_ligatures~ : Array[&@plugins.ConvertMiddleware] = [],
) -> Array[&@plugins.ConvertMiddleware] {
  let converters : Array[&@plugins.ConvertMiddleware] = [
    // 記号の候補の後ろに加えるので、`symbol_names` より外側に置く
    @emoji.emoji,
    @symbol_names.symbol_names,
    // 書式の設定によらず表記どおりに出すので、書式のミドルウェアより外側に置く
    @memes.memes,
    @letter_styles.letter_styles,
    @symbols.raw_symbols,
  ]
  // 変換結果は、配列の後ろのミドルウェアから加工する
  if format.space_units {
    converters.push(@spacing.space_units)
  }
  if format.space_parentheses {
    converters.push(@spacing.space_parentheses)
  }
  if format.space_japanese_english {
    converters.push(@spacing.space_scripts)
  }
  converters.append([
    @symbols.spelling(old="…", new=format.ellipsis),
    // 変換結果を空白で区切るので、空白を足す書式のミドルウェアより内側に置く
    @symbols.EnglishSymbols::{ },
    // 打鍵は、配列の先頭のミドルウェアから加工する。ligature は、綴りの一部 (`zh`) も置き換えるので、記法を先に適用する
    @notation.Commands::new(emoji=() => {
      @emoji.entries().map(entry => {
        let { text, names, keywords, .. } = entry
        { text, names, keywords, }
      })
    }),
    @notation.html,
  ])
  converters.append(before_ligatures)
  converters.append([
    // Punctuation は `/=` の `/` なども置き換えるので、ligature を先に適用する
    @symbols.ligature,
    @symbols.Punctuation::{ },
    @symbols.sound_mark,
  ])
  converters
}
