///|
/// 有効にするプラグイン。使わないプラグインは、この配列から外してビルドする。
/// `is_english` は `@engine.Engine::is_english`。
/// `before_ligatures` は、記法 (`\alpha`) を記号にした後の打鍵を受け取る位置に加えるプラグイン
pub fn plugins(
  format : @config.Format,
  is_english~ : (String) -> Bool,
  before_ligatures~ : Array[&@plugins.Plugin] = [],
) -> Array[&@plugins.Plugin] {
  let ime_switch = @ime_switch.ImeSwitch::new()
  let plugins : Array[&@plugins.Plugin] = [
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
    // 記号の候補の後ろに加えるので、`symbol_names` より外側に置く
    @emoji.emoji,
    @symbol_names.symbol_names,
    // 書式の設定によらず表記どおりに出すので、書式のプラグインより外側に置く
    @memes.memes,
    @letter_styles.letter_styles,
    @symbols.raw_symbols,
    @english_sentence.insert_space(is_english~),
    @english_sentence.inside_word,
    @slash_command.slash_command,
  ]
  // 変換結果は、配列の後ろのプラグインから加工する
  if format.space_units {
    plugins.push(@spacing.space_units)
  }
  if format.space_parentheses {
    plugins.push(@spacing.space_parentheses)
  }
  if format.space_japanese_english {
    plugins.push(@spacing.space_scripts)
  }
  plugins.append([
    @symbols.spelling(old="…", new=format.ellipsis),
    // 変換結果を空白で区切るので、空白を足す書式のプラグインより内側に置く
    @symbols.EnglishSymbols::{ },
    // 打鍵は、配列の先頭のプラグインから加工する。ligature は、綴りの一部 (`zh`) も置き換えるので、記法を先に適用する
    @notation.Commands::new(emoji=() => {
      @emoji.entries().map(entry => {
        let { text, names, keywords, .. } = entry
        { text, names, keywords, }
      })
    }),
    @notation.html,
  ])
  plugins.append(before_ligatures)
  plugins.append([
    // Punctuation は `/=` の `/` なども置き換えるので、ligature を先に適用する
    @symbols.ligature,
    @symbols.Punctuation::{ },
    @symbols.sound_mark,
  ])
  plugins
}
