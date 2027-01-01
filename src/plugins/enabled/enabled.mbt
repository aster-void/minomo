///|
/// 有効にするプラグイン。使わないプラグインは、この配列から外してビルドする。
/// `is_english` は `@engine.Engine::is_english`。
/// `before_ligatures` は、記法 (`\alpha`) を記号にした後の打鍵を受け取る位置に加えるプラグイン
pub fn plugins(
  ctx : @ctx.Ctx,
  is_english~ : (String) -> Bool,
  before_ligatures~ : Array[&@plugins.Plugin] = [],
) -> Array[&@plugins.Plugin] {
  let { format, record, .. } = ctx.config
  let ime_switch = @ime_switch.ImeSwitch::new()
  let plugins : Array[&@plugins.Plugin] = [
    @key_bindings.KeyBindings::new([
      ("Henkan", ime_switch.turn_on()),
      ("Muhenkan", ime_switch.turn_off()),
      ("Zenkaku_Hankaku", ime_switch.toggle()),
      // 割り当てない Esc は、未確定文字列を破棄する
      ("Esc", ime_switch.leave()),
      ("S-Esc", ime_switch.leave()),
      ("C-[", ime_switch.leave()),
      ("C-h", @key_bindings.delete_before_cursor),
      ("C-m", @key_bindings.commit),
      ("Down", @key_bindings.next_candidate),
      ("Tab", @key_bindings.next_candidate),
      ("Up", @key_bindings.previous_candidate),
      ("F6", @transliterate.hiragana),
      ("F7", @transliterate.katakana),
      ("F8", @transliterate.half_width_katakana),
      ("F9", @transliterate.reading),
      ("F10", @transliterate.as_typed),
      ("KanaModifier", @kana_modifier.modify),
      ("KanaSemivoiced", @kana_modifier.semivoice),
    ]),
    ime_switch,
    // 記号の候補の後ろに加えるので、`SymbolNames` より外側に置く
    @emoji.Emoji::new(),
    @symbol_names.SymbolNames::new(),
    // 書式の設定によらず表記どおりに出すので、書式のプラグインより外側に置く
    @memes.Memes::new(),
    @letter_styles.LetterStyles::new(),
    @symbols.RawSymbols::{ },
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
    // 打鍵は、配列の先頭のプラグインから加工する。Ligature は、綴りの一部 (`zh`) も置き換えるので、記法を先に適用する
    @notation.Commands::new(emoji=() => {
      @emoji.entries().map(entry => {
        let { text, names, keywords, .. } = entry
        { text, names, keywords, }
      })
    }),
    @notation.Html::new(),
  ])
  plugins.append(before_ligatures)
  plugins.append([
    // Punctuation は `/=` の `/` なども置き換えるので、Ligature を先に適用する
    @symbols.Ligature::{ },
    @symbols.Punctuation::{ },
    @symbols.SoundMark::{ },
  ])
  // 打ったままのキーを記録するので、キーを置き換えるプラグインより外側に置く
  match record {
    Some(path) => {
      let record = @record.Record::new(
        append=line => (ctx.platform.append)(path, line),
        now=ctx.platform.now,
      )
      [record, ..plugins]
    }
    None => plugins
  }
}
