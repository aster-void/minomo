package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.Context
import android.os.SystemClock
import android.view.View
import android.view.ViewConfiguration
import android.widget.FrameLayout
import android.widget.LinearLayout

enum class Panel { KANA, LETTERS, SHIFTED, CAPS_LOCK, SYMBOLS, NUMBERS }

private const val DIGITS = "1234567890"

/**
 * QWERTY の 2・3 行目の記号。英字の画面では上フリック、記号の画面ではキーの文字にする。
 * 右手の親指で押しやすい中央 → 左 → 右の順に、使用頻度の高いものを置き、対になる括弧は隣に並べる
 */
private const val SYMBOLS_2_3 = "@#_()/\\~&$*;:\"'=+"

/** 英字のキーを上にフリックすると入力する文字 */
private const val LETTER_FLICKS = DIGITS + SYMBOLS_2_3

/** QWERTY のキーの文字。上から 10・10・7 個ずつ並ぶ */
private val LOWERCASE = "qwertyuiopasdfghjkl-zxcvbnm".zip(LETTER_FLICKS) { letter, flick -> Flicks(letter, up = flick) }
private val UPPERCASE = LOWERCASE.map { it.copy(center = it.center.uppercaseChar()) }
private val SYMBOLS =
    "%`[]{}<>|^".zip(DIGITS) { symbol, flick -> Flicks(symbol, up = flick) } + SYMBOLS_2_3.map { Flicks(it) }

private const val PREFERS_KANA = "prefers_kana"

/** 文字の種類ごとの画面を切り替えるキー。[canRepeat] は、押し続けているキーを、もう一度 [onKey] に渡してよいかを返す */
@SuppressLint("ViewConstructor")
class Keys(
    context: Context,
    private val onKey: (Char) -> Unit,
    private val canRepeat: () -> Boolean,
) : FrameLayout(context) {
    private val preferences = context.getSharedPreferences("keyboard", Context.MODE_PRIVATE)
    private var panel = Panel.LETTERS

    private var shiftedAt = 0L

    private val characters = LOWERCASE.map { character(it, showsHint = true) }
    private val shift = PressKey(context) {
        val now = SystemClock.uptimeMillis()
        val isDouble = now - shiftedAt < ViewConfiguration.getDoubleTapTimeout()
        shiftedAt = now
        show(
            when (panel) {
                Panel.LETTERS -> Panel.SHIFTED
                Panel.SHIFTED -> if (isDouble) Panel.CAPS_LOCK else Panel.LETTERS
                Panel.SYMBOLS -> Panel.NUMBERS
                else -> Panel.LETTERS
            },
        )
    }
    private val qwertySymbols = symbolsKey()
    private val qwertyLetters = lettersKey()
    private val qwerty = column(
        row(*characters.subList(0, 10).map { it to 1f }.toTypedArray()),
        row(*characters.subList(10, 20).map { it to 1f }.toTypedArray()),
        row(shift to 1.5f, *characters.subList(20, 27).map { it to 1f }.toTypedArray(), backspace() to 1.5f),
        row(
            kanaKey() to 1.2f,
            qwertySymbols to 1.2f,
            qwertyLetters to 1.2f,
            character(Flicks(',', up = '!'), showsHint = true) to 0.9f,
            space() to 2.8f,
            character(Flicks('.', up = '?'), showsHint = true) to 0.9f,
            left() to 1f,
            right() to 1f,
            enter() to 2.1f,
        ),
    )

    /** 画面を切り替えるキーと同じ位置に、元の画面に戻るキーがある */
    private val kana = column(
        row(
            numbersKey() to 1f,
            *kanaKeys(Flicks('あ', 'い', 'う', 'え', 'お'), Flicks('か', 'き', 'く', 'け', 'こ'), Flicks('さ', 'し', 'す', 'せ', 'そ')),
            backspace() to 1f,
        ),
        row(
            left() to 1f,
            *kanaKeys(Flicks('た', 'ち', 'つ', 'て', 'と'), Flicks('な', 'に', 'ぬ', 'ね', 'の'), Flicks('は', 'ひ', 'ふ', 'へ', 'ほ')),
            right() to 1f,
        ),
        row(
            symbolsKey() to 1f,
            *kanaKeys(Flicks('ま', 'み', 'む', 'め', 'も'), Flicks('や', '「', 'ゆ', '」', 'よ'), Flicks('ら', 'り', 'る', 'れ', 'ろ')),
            space("空白") to 1f,
        ),
        row(
            lettersKey() to 1f,
            kanaModifier() to 1.2f,
            *kanaKeys(Flicks('わ', 'を', 'ん', 'ー', '〜')),
            kanaPunctuation() to 1.2f,
            enter() to 1f,
        ),
    )
    private val numbers = column(
        row(kanaKey() to 1f, *numberKeys(Flicks('1'), Flicks('2'), Flicks('3')), backspace() to 1f),
        row(left() to 1f, *numberKeys(Flicks('4'), Flicks('5'), Flicks('6')), right() to 1f),
        row(symbolsKey() to 1f, *numberKeys(Flicks('7'), Flicks('8'), Flicks('9')), space("空白") to 1f),
        row(lettersKey() to 1f, *numberKeys(Flicks('-', up = '+'), Flicks('0'), Flicks('.', up = ',')), enter() to 1f),
    )

    init {
        for (view in listOf(qwerty, kana, numbers)) addView(view)
        showPreferred()
    }

    /** 最後に選んだ、かなか英字の画面を表示する */
    fun showPreferred() = show(if (preferences.getBoolean(PREFERS_KANA, false)) Panel.KANA else Panel.LETTERS)

    fun show(panel: Panel) {
        this.panel = panel
        kana.visibility = if (panel == Panel.KANA) VISIBLE else GONE
        numbers.visibility = if (panel == Panel.NUMBERS) VISIBLE else GONE
        qwerty.visibility = if (kana.visibility == GONE && numbers.visibility == GONE) VISIBLE else GONE
        val isLetters = panel == Panel.LETTERS || panel == Panel.SHIFTED || panel == Panel.CAPS_LOCK
        val flicks = when (panel) {
            Panel.SHIFTED, Panel.CAPS_LOCK -> UPPERCASE
            Panel.SYMBOLS -> SYMBOLS
            else -> LOWERCASE
        }
        for ((key, flick) in characters.zip(flicks)) key.flicks = flick
        qwertySymbols.visibility = if (isLetters) VISIBLE else GONE
        qwertyLetters.visibility = if (isLetters) GONE else VISIBLE
        when (panel) {
            Panel.SHIFTED -> shift.icon(R.drawable.shift_on, "Shift")
            Panel.CAPS_LOCK -> shift.icon(R.drawable.caps_lock, "Shift")
            Panel.SYMBOLS -> shift.label("123")
            else -> shift.icon(R.drawable.shift, "Shift")
        }
    }

    private fun prefer(panel: Panel) {
        preferences.edit().putBoolean(PREFERS_KANA, panel == Panel.KANA).apply()
        show(panel)
    }

    private fun kanaKey() = PressKey(context) { prefer(Panel.KANA) }.apply { label("かな") }

    private fun lettersKey() = PressKey(context) { prefer(Panel.LETTERS) }.apply { label("ABC") }

    private fun symbolsKey() = PressKey(context) { show(Panel.SYMBOLS) }.apply { label("?#") }

    private fun numbersKey() = PressKey(context) { show(Panel.NUMBERS) }.apply { label("123") }

    private fun column(vararg rows: View) = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        for (row in rows) addView(row, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f))
    }

    private fun row(vararg views: Pair<View, Float>) = LinearLayout(context).apply {
        for ((view, weight) in views) addView(view, LinearLayout.LayoutParams(0, LayoutParams.MATCH_PARENT, weight))
    }

    private fun kanaKeys(vararg keys: Flicks) = keys.map { character(it) to 1.2f }.toTypedArray()

    private fun numberKeys(vararg keys: Flicks) = keys.map { character(it, showsHint = true) to 1.2f }.toTypedArray()

    private fun character(flicks: Flicks, showsHint: Boolean = false) =
        CharacterKey(context, flicks, showsHint = showsHint, onType = ::type)

    /** 句読点と記号は、行の名前が無いので、並べて表示する */
    private fun kanaPunctuation() =
        CharacterKey(context, Flicks('、', '。', '？', '！', '…'), size = 14f, label = "、。？！", onType = ::type)

    private fun type(character: Char) {
        onKey(character)
        if (panel == Panel.SHIFTED) show(Panel.LETTERS)
    }

    private fun kanaModifier() = CharacterKey(
        context,
        Flicks(Engine.KANA_MODIFIER, right = Engine.KANA_SEMIVOICED),
        R.color.function_key,
        size = 15f,
        label = "゛゜小",
        showsChosen = false,
        onType = onKey,
    )

    private fun space(label: String? = null) = PressKey(context, R.color.key) { onKey(' ') }.apply {
        text = label
        contentDescription = "スペース"
    }

    private fun backspace() =
        PressKey(context, canRepeat = canRepeat) { onKey(Engine.BACKSPACE) }.apply { icon(R.drawable.backspace, "削除") }

    private fun enter() = PressKey(context) { onKey(Engine.ENTER) }.apply { icon(R.drawable.enter, "確定") }

    private fun left() = PressKey(context, canRepeat = canRepeat) { onKey(Engine.LEFT) }.apply { icon(R.drawable.left, "左") }

    private fun right() = PressKey(context, canRepeat = canRepeat) { onKey(Engine.RIGHT) }.apply { icon(R.drawable.right, "右") }
}
