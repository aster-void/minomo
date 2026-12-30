package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.Context
import android.os.SystemClock
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

enum class Panel { KANA, LETTERS, SHIFTED, CAPS_LOCK, SYMBOLS, MORE_SYMBOLS, NUMBERS }

/** QWERTY のキーの文字。上から 10・10・7 個ずつ並ぶ */
private fun Panel.characters() = when (this) {
    Panel.SHIFTED, Panel.CAPS_LOCK -> "QWERTYUIOPASDFGHJKL-ZXCVBNM"
    Panel.SYMBOLS -> "1234567890-/:;()@\"'&!?#%+=*"
    Panel.MORE_SYMBOLS -> "1234567890[]{}<>_\\|~$^`!?+="
    else -> "qwertyuiopasdfghjkl-zxcvbnm"
}

/** 英字のキーを上にフリックすると入力する文字 */
private const val LETTER_FLICKS = "1234567890@#$&_~+()/*\"':;!?"

private const val PREFERS_KANA = "prefers_kana"

/** 候補の一覧とキー。候補の一覧は、キーを押すまで 1 行だけ表示する */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val onPaste: () -> Unit, onSwitch: () -> Unit) : LinearLayout(context) {
    private val preferences = context.getSharedPreferences("keyboard", Context.MODE_PRIVATE)
    private var panel = Panel.LETTERS

    private var shiftedAt = 0L

    /** 貼り付けのボタンに表示する文字列。クリップボードに文字列が無ければ null */
    var clip: String? = null
        set(value) {
            field = value
            showBar()
        }

    /** 未確定文字列があるか */
    var isComposing = false
        set(value) {
            if (field == value) return
            field = value
            showBar()
        }
    private var candidates: List<Candidate> = emptyList()
    private var selected: Int? = null
    private val bar = LinearLayout(context)
    private val barScroll = HorizontalScrollView(context).apply {
        isHorizontalScrollBarEnabled = false
        addView(bar, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
    }
    private val expand = functionKey { if (listScroll.visibility == VISIBLE) closeList() else openList() }
    private val barRow = row(barScroll to 1f)
    private val message = TextView(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        setPadding(dp(12), 0, dp(12), 0)
        setTextColor(context.getColor(R.color.text))
    }
    private val list = LinearLayout(context).apply { orientation = VERTICAL }
    private val listScroll = ScrollView(context).apply {
        setBackgroundColor(context.getColor(R.color.keyboard))
        addView(list)
    }

    private val characters = List(27) { character("") }
    private val shift = functionKey {
        val now = SystemClock.uptimeMillis()
        val isDouble = now - shiftedAt < ViewConfiguration.getDoubleTapTimeout()
        shiftedAt = now
        show(
            when (panel) {
                Panel.LETTERS -> Panel.SHIFTED
                Panel.SHIFTED -> if (isDouble) Panel.CAPS_LOCK else Panel.LETTERS
                Panel.SYMBOLS -> Panel.MORE_SYMBOLS
                Panel.MORE_SYMBOLS -> Panel.SYMBOLS
                else -> Panel.LETTERS
            },
        )
    }
    private val qwertySymbols = symbolsKey()
    private val qwertyLetters = lettersKey()
    private val qwertyNumbers = numbersKey()
    private val qwerty = column(
        row(*characters.subList(0, 10).map { it to 1f }.toTypedArray()),
        row(*characters.subList(10, 20).map { it to 1f }.toTypedArray()),
        row(shift to 1.5f, *characters.subList(20, 27).map { it to 1f }.toTypedArray(), backspace() to 1.5f),
        row(
            qwertySymbols to 1.3f,
            qwertyLetters to 1.3f,
            kanaKey() to 1f,
            qwertyNumbers to 1f,
            character(",") to 0.9f,
            space() to 2.4f,
            character(".") to 0.9f,
            left() to 1f,
            right() to 1f,
            enter() to 1.3f,
        ),
    )

    /** 数字と記号には、ほかの画面を経由せずに移る */
    private val kana = column(
        row(symbolsKey() to 1f, *kanaKeys("あいうえお", "かきくけこ", "さしすせそ"), backspace() to 1f),
        row(numbersKey() to 1f, *kanaKeys("たちつてと", "なにぬねの", "はひふへほ"), left() to 0.5f, right() to 0.5f),
        row(lettersKey() to 1f, *kanaKeys("まみむめも", "や「ゆ」よ", "らりるれろ"), space() to 1f),
        row(
            switch(onSwitch) to 1f,
            functionKey { Engine.key(Engine.KANA_MODIFIER) }.apply { label("゛゜小") } to 1.2f,
            *kanaKeys("わをんー〜", "、。？！…"),
            enter() to 1f,
        ),
    )
    private val numbers = column(
        row(symbolsKey() to 1f, *numberKeys("1", "2", "3"), backspace() to 1f),
        row(kanaKey() to 1f, *numberKeys("4", "5", "6"), left() to 0.5f, right() to 0.5f),
        row(lettersKey() to 1f, *numberKeys("7", "8", "9"), space() to 1f),
        row(switch(onSwitch) to 1f, *numberKeys("- +", "0", ". ,"), enter() to 1f),
    )

    init {
        orientation = VERTICAL
        setBackgroundColor(context.getColor(R.color.keyboard))
        val barHeight = resources.getDimensionPixelSize(R.dimen.candidates_height)
        barRow.addView(expand, LayoutParams(dp(48), LayoutParams.MATCH_PARENT))
        addView(barRow, LayoutParams.MATCH_PARENT, barHeight)
        addView(message, LayoutParams.MATCH_PARENT, barHeight)
        val panels = FrameLayout(context)
        for (panel in listOf(qwerty, kana, numbers, listScroll)) panels.addView(panel)
        addView(panels, LayoutParams.MATCH_PARENT, resources.getDimensionPixelSize(R.dimen.row_height) * 4)
        setOnApplyWindowInsetsListener { _, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            setPadding(bars.left, 0, bars.right, bars.bottom)
            insets
        }
        showMessage(null)
        showCandidates(emptyList(), null)
        showPreferred()
    }

    /** 最後に選んだ、かなか英字の画面を表示する */
    fun showPreferred() = show(if (preferences.getBoolean(PREFERS_KANA, false)) Panel.KANA else Panel.LETTERS)

    fun showMessage(text: String?) {
        message.text = text
        message.visibility = if (text != null) VISIBLE else GONE
        barRow.visibility = if (text == null) VISIBLE else GONE
        if (text != null) hideList()
    }

    fun showCandidates(candidates: List<Candidate>, selected: Int?) {
        this.candidates = candidates
        this.selected = selected
        showBar()
        barScroll.post {
            val view = bar.getChildAt(selected ?: 0) ?: return@post
            barScroll.scrollTo(view.left - (barScroll.width - view.width) / 2, 0)
        }
        if (candidates.isEmpty()) hideList() else if (listScroll.visibility == VISIBLE) fillList()
    }

    /** 候補を表示する。入力していなければ、貼り付けのボタンを表示する */
    private fun showBar() {
        expand.visibility = if (candidates.isEmpty()) INVISIBLE else VISIBLE
        bar.removeAllViews()
        val clip = clip
        val views = if (candidates.isEmpty() && !isComposing && clip != null) {
            listOf(barView(clip).apply {
                contentDescription = "貼り付け"
                compoundDrawablePadding = dp(8)
                setCompoundDrawablesWithIntrinsicBounds(R.drawable.paste, 0, 0, 0)
                setOnClickListener { onPaste() }
            })
        } else {
            candidateViews()
        }
        for (view in views) bar.addView(view, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
    }

    /** 入力中の一覧は、ライブ変換で求めた候補だけなので、変換してすべての候補を出す */
    private fun openList() {
        if (selected == null) Engine.convert()
        fillList()
        listScroll.scrollTo(0, 0)
        listScroll.visibility = VISIBLE
        barScroll.visibility = INVISIBLE
        expand.icon(R.drawable.collapse, "候補の一覧を閉じる")
    }

    private fun closeList() {
        hideList()
        // 続けて打鍵しても確定しないように、入力中に戻す
        Engine.cancel()
    }

    private fun hideList() {
        listScroll.visibility = GONE
        barScroll.visibility = VISIBLE
        expand.icon(R.drawable.expand, "候補の一覧")
    }

    /** 候補を、幅に収まる数ずつ並べる */
    private fun fillList() {
        list.removeAllViews()
        val width = width - paddingLeft - paddingRight
        val height = resources.getDimensionPixelSize(R.dimen.candidates_height)
        var row = LinearLayout(context)
        var used = width
        for (view in candidateViews()) {
            view.maxWidth = width
            view.minHeight = height
            view.measure(MeasureSpec.UNSPECIFIED, MeasureSpec.UNSPECIFIED)
            if (used + view.measuredWidth > width) {
                row = LinearLayout(context)
                list.addView(row)
                used = 0
            }
            row.addView(view)
            used += view.measuredWidth
        }
    }

    private fun candidateViews() = candidates.mapIndexed { index, candidate ->
        barView(label(candidate)).apply {
            isSelected = index == selected
            setOnClickListener { Engine.accept(candidate.text) }
        }
    }

    private fun barView(label: CharSequence) = TextView(context).apply {
        text = label
        textSize = 18f
        gravity = Gravity.CENTER
        setPadding(dp(14), 0, dp(14), 0)
        setTextColor(context.getColor(R.color.text))
        setBackgroundResource(R.drawable.candidate)
    }

    private fun label(candidate: Candidate): CharSequence {
        val description = candidate.description ?: return candidate.text
        return SpannableStringBuilder(candidate.text).apply {
            append("  $description", RelativeSizeSpan(0.65f), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            setSpan(
                ForegroundColorSpan(context.getColor(R.color.secondary_text)),
                candidate.text.length,
                length,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
        }
    }

    fun show(panel: Panel) {
        this.panel = panel
        kana.visibility = if (panel == Panel.KANA) VISIBLE else GONE
        numbers.visibility = if (panel == Panel.NUMBERS) VISIBLE else GONE
        qwerty.visibility = if (kana.visibility == GONE && numbers.visibility == GONE) VISIBLE else GONE
        val isLetters = panel == Panel.LETTERS || panel == Panel.SHIFTED || panel == Panel.CAPS_LOCK
        characters.forEachIndexed { index, key ->
            val character = panel.characters()[index]
            key.showsHint = isLetters
            key.characters = if (isLetters) "$character ${LETTER_FLICKS[index]}" else character.toString()
        }
        qwertySymbols.visibility = if (isLetters) VISIBLE else GONE
        qwertyLetters.visibility = if (isLetters) GONE else VISIBLE
        qwertyNumbers.visibility = if (isLetters) GONE else VISIBLE
        when (panel) {
            Panel.SHIFTED -> shift.icon(R.drawable.shift_on, "Shift")
            Panel.CAPS_LOCK -> shift.icon(R.drawable.caps_lock, "Shift")
            Panel.SYMBOLS -> shift.label("[{<")
            Panel.MORE_SYMBOLS -> shift.label("-/:")
            else -> shift.icon(R.drawable.shift, "Shift")
        }
    }

    private fun prefer(panel: Panel) {
        preferences.edit().putBoolean(PREFERS_KANA, panel == Panel.KANA).apply()
        show(panel)
    }

    private fun kanaKey() = functionKey { prefer(Panel.KANA) }.apply { label("かな") }

    private fun lettersKey() = functionKey { prefer(Panel.LETTERS) }.apply { label("ABC") }

    private fun symbolsKey() = functionKey { show(Panel.SYMBOLS) }.apply { label("?#") }

    private fun numbersKey() = functionKey { show(Panel.NUMBERS) }.apply { label("123") }

    private fun column(vararg rows: View) = LinearLayout(context).apply {
        orientation = VERTICAL
        for (row in rows) addView(row, LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f))
    }

    private fun row(vararg views: Pair<View, Float>) = LinearLayout(context).apply {
        for ((view, weight) in views) addView(view, LayoutParams(0, LayoutParams.MATCH_PARENT, weight))
    }

    private fun kanaKeys(vararg keys: String) = keys.map { character(it) to 1.2f }.toTypedArray()

    private fun numberKeys(vararg keys: String) =
        keys.map { character(it).apply { showsHint = true } to 1.2f }.toTypedArray()

    private fun character(characters: String) = CharacterKey(context) {
        // 句読点と記号は、書式の設定に従って変換されるように、QWERTY と同じ文字で渡す
        Engine.key(
            when (it) {
                '、' -> ','
                '。' -> '.'
                '？' -> '?'
                '！' -> '!'
                '〜' -> '~'
                else -> it
            },
        )
        if (panel == Panel.SHIFTED) show(Panel.LETTERS)
    }.apply {
        this.characters = characters
        style(R.drawable.key, 22f)
    }

    /** 触れたときに切り替えると、指を離す操作が次のキーボードに届くので、離したときに切り替える */
    private fun switch(onSwitch: () -> Unit) = object : KeyView(context, false, {}) {
        override fun onTouchEvent(event: MotionEvent): Boolean {
            if (event.actionMasked == MotionEvent.ACTION_UP) onSwitch()
            return super.onTouchEvent(event)
        }
    }.apply {
        setOnClickListener { onSwitch() }
        style(R.drawable.function_key, 15f)
        icon(R.drawable.globe, "キーボードの切り替え")
    }

    private fun space() = KeyView(context, false) { Engine.key(' ') }.apply {
        style(R.drawable.key, 22f)
        contentDescription = "スペース"
    }

    private fun backspace() =
        functionKey(repeat = true) { Engine.key(Engine.BACKSPACE) }.apply { icon(R.drawable.backspace, "削除") }

    private fun enter() = functionKey { Engine.key(Engine.ENTER) }.apply { icon(R.drawable.enter, "確定") }

    private fun left() = functionKey(repeat = true) { Engine.key(Engine.LEFT) }.apply { icon(R.drawable.left, "左") }

    private fun right() = functionKey(repeat = true) { Engine.key(Engine.RIGHT) }.apply { icon(R.drawable.right, "右") }

    private fun functionKey(repeat: Boolean = false, onPress: () -> Unit) =
        KeyView(context, repeat, onPress).apply { style(R.drawable.function_key, 15f) }

    private fun KeyView.style(background: Int, size: Float) {
        textSize = size
        setBackgroundResource(background)
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
