package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.ClipDescription
import android.content.Context
import android.graphics.drawable.BitmapDrawable
import android.os.SystemClock
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextUtils
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.view.Gravity
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

enum class Panel { KANA, LETTERS, SHIFTED, CAPS_LOCK, SYMBOLS, MORE_SYMBOLS, NUMBERS }

/** QWERTY のキーの文字。上から 10・10・7 個ずつ並ぶ */
private fun Panel.characters() = when (this) {
    Panel.SHIFTED, Panel.CAPS_LOCK -> "QWERTYUIOPASDFGHJKL-ZXCVBNM"
    Panel.SYMBOLS -> "1234567890-/:;()@\"'&!?#%\\=*"
    Panel.MORE_SYMBOLS -> "1234567890[]{}<>_*|~$^`!?+="
    else -> "qwertyuiopasdfghjkl-zxcvbnm"
}

/** 英字のキーを上にフリックすると入力する文字 */
private const val LETTER_FLICKS = "1234567890@#$&_~\\()/*\"':;!?"

private const val PREFERS_KANA = "prefers_kana"

/** クリップボードの文字列のうち、表示する長さ */
private const val LATEST_LENGTH = 40
private const val HISTORY_LENGTH = 200

/** キーに重ねて表示する一覧 */
private enum class Overlay { CANDIDATES, HISTORY }

/** 候補の一覧とキー。候補の一覧は、キーを押すまで 1 行だけ表示する */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val onPaste: (Clip) -> Unit) : LinearLayout(context) {
    private val preferences = context.getSharedPreferences("keyboard", Context.MODE_PRIVATE)
    private var panel = Panel.LETTERS

    private var shiftedAt = 0L

    private var overlay: Overlay? = null

    /** 今のクリップボードの内容 */
    private var latest: Clip? = null
    private var history: List<Clip> = emptyList()

    /** 入力欄が受け付ける、文字列以外の形式。[showClips] より前に設定する */
    var contentMimeTypes: List<String> = emptyList()

    /** [showClips] より前に設定する */
    var canOpenHistory = false

    /** 未確定文字列があるか */
    var isComposing = false
        set(value) {
            if (field == value) return
            field = value
            // 履歴を開く前の打鍵の結果が、遅れて届いた
            if (overlay == Overlay.HISTORY) show(null)
            showBar()
        }
    private var candidates: List<Candidate> = emptyList()
    private var selected: Int? = null
    private val bar = LinearLayout(context)
    private val barScroll = HorizontalScrollView(context).apply {
        isHorizontalScrollBarEnabled = false
        addView(bar, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
    }
    private val expand = functionKey {
        when {
            overlay == Overlay.CANDIDATES -> closeList()
            overlay == Overlay.HISTORY -> show(null)
            candidates.isNotEmpty() -> openList()
            else -> openHistory()
        }
    }
    private val barRow = row(barScroll to 1f)
    private val message = TextView(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        setPadding(dp(12), 0, dp(12), 0)
        setTextColor(context.getColor(R.color.text))
    }
    private val list = LinearLayout(context).apply { orientation = VERTICAL }
    private val listScroll = ScrollView(context).apply {
        visibility = GONE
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
    private val qwerty = column(
        row(*characters.subList(0, 10).map { it to 1f }.toTypedArray()),
        row(*characters.subList(10, 20).map { it to 1f }.toTypedArray()),
        row(shift to 1.5f, *characters.subList(20, 27).map { it to 1f }.toTypedArray(), backspace() to 1.5f),
        row(
            kanaKey() to 1.3f,
            qwertySymbols to 1.3f,
            qwertyLetters to 1.3f,
            character(",") to 0.9f,
            space() to 3.4f,
            character(".") to 0.9f,
            left() to 1f,
            right() to 1f,
            enter() to 1.3f,
        ),
    )

    /** 画面を切り替えるキーと同じ位置に、元の画面に戻るキーがある */
    private val kana = column(
        row(numbersKey() to 1f, *kanaKeys("あいうえお", "かきくけこ", "さしすせそ"), backspace() to 1f),
        row(left() to 1f, *kanaKeys("たちつてと", "なにぬねの", "はひふへほ"), right() to 1f),
        row(symbolsKey() to 1f, *kanaKeys("まみむめも", "や「ゆ」よ", "らりるれろ"), space("空白") to 1f),
        row(
            lettersKey() to 1f,
            kanaModifier() to 1.2f,
            *kanaKeys("わをんー〜", "、。？！…"),
            enter() to 1f,
        ),
    )
    private val numbers = column(
        row(kanaKey() to 1f, *numberKeys("1", "2", "3"), backspace() to 1f),
        row(left() to 1f, *numberKeys("4", "5", "6"), right() to 1f),
        row(symbolsKey() to 1f, *numberKeys("7", "8", "9"), space("空白") to 1f),
        row(lettersKey() to 1f, *numberKeys("- +", "0", ". ,"), enter() to 1f),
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
        if (text != null) show(null)
    }

    fun showCandidates(candidates: List<Candidate>, selected: Int?) {
        this.candidates = candidates
        this.selected = selected
        showBar()
        barScroll.post {
            val view = selected?.let(bar::getChildAt)
            barScroll.scrollTo(if (view == null) 0 else view.left - (barScroll.width - view.width) / 2, 0)
        }
        if (candidates.isNotEmpty() && overlay == Overlay.CANDIDATES) fillList() else show(null)
    }

    fun showClips(latest: Clip?, history: List<Clip>) {
        this.latest = latest
        this.history = if (canOpenHistory) history else emptyList()
        if (overlay == Overlay.HISTORY) {
            if (this.history.isEmpty()) show(null) else fillHistory()
        }
        showBar()
    }

    /** 候補を表示する。入力していなければ、貼り付けのボタンを表示する */
    private fun showBar() {
        val isIdle = candidates.isEmpty() && !isComposing
        expand.visibility = if (candidates.isNotEmpty() || isIdle && history.isNotEmpty()) VISIBLE else INVISIBLE
        when {
            overlay == Overlay.CANDIDATES -> expand.icon(R.drawable.collapse, "候補の一覧を閉じる")
            overlay == Overlay.HISTORY -> expand.icon(R.drawable.collapse, "クリップボードの履歴を閉じる")
            isIdle -> expand.icon(R.drawable.history, "クリップボードの履歴")
            else -> expand.icon(R.drawable.expand, "候補の一覧")
        }
        bar.removeAllViews()
        val latest = latest
        val views = when {
            overlay == Overlay.HISTORY -> listOf(barView("すべて消す").apply { setOnClickListener { Clips.clear() } })
            isIdle && latest != null -> listOf(latestView(latest))
            else -> candidateViews()
        }
        for (view in views) bar.addView(view, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
    }

    /** 入力中の一覧は、ライブ変換で求めた候補だけなので、変換してすべての候補を出す */
    private fun openList() {
        if (selected == null) Engine.convert()
        fillList()
        listScroll.scrollTo(0, 0)
        show(Overlay.CANDIDATES)
    }

    private fun closeList() {
        show(null)
        // 続けて打鍵しても確定しないように、入力中に戻す
        Engine.cancel()
    }

    private fun openHistory() {
        fillHistory()
        listScroll.scrollTo(0, 0)
        show(Overlay.HISTORY)
    }

    private fun show(overlay: Overlay?) {
        if (this.overlay == overlay) return
        this.overlay = overlay
        listScroll.visibility = if (overlay != null) VISIBLE else GONE
        barScroll.visibility = if (overlay == Overlay.CANDIDATES) INVISIBLE else VISIBLE
        showBar()
    }

    private fun latestView(clip: Clip): View {
        val paste = context.getDrawable(R.drawable.paste)
        return when (clip) {
            is Clip.Text -> barView(if (clip.isSensitive) "••••••" else label(clip, LATEST_LENGTH)).apply {
                contentDescription = "貼り付け"
                setCompoundDrawablesWithIntrinsicBounds(paste, null, null, null)
            }
            is Clip.Image -> barView("").apply {
                contentDescription = "画像を貼り付け"
                val height = resources.getDimensionPixelSize(R.dimen.candidates_height) - dp(8)
                setCompoundDrawablesWithIntrinsicBounds(paste, null, thumbnail(clip, height), null)
            }
        }.apply { pastes(clip) }
    }

    private fun fillHistory() {
        list.removeAllViews()
        for (clip in history) {
            val item = barView(if (clip is Clip.Text) label(clip, HISTORY_LENGTH) else "").apply {
                gravity = Gravity.CENTER_VERTICAL
                textSize = 16f
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
                setBackgroundResource(R.drawable.key)
                setPadding(dp(14), dp(10), dp(14), dp(10))
                minHeight = resources.getDimensionPixelSize(R.dimen.row_height)
                if (clip is Clip.Image) {
                    contentDescription = "画像"
                    setCompoundDrawablesWithIntrinsicBounds(thumbnail(clip, dp(56)), null, null, null)
                }
                pastes(clip)
            }
            val remove = ImageView(context).apply {
                setImageResource(R.drawable.close)
                scaleType = ImageView.ScaleType.CENTER
                setBackgroundResource(R.drawable.candidate)
                contentDescription = "履歴から消す"
                setOnClickListener { Clips.remove(clip) }
            }
            val row = LinearLayout(context)
            row.addView(item, LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
            row.addView(remove, LayoutParams(dp(48), LayoutParams.MATCH_PARENT))
            list.addView(row)
        }
    }

    private fun TextView.pastes(clip: Clip) {
        compoundDrawablePadding = dp(8)
        if (clip is Clip.Image && contentMimeTypes.none { ClipDescription.compareMimeTypes(clip.type, it) }) {
            contentDescription = null
            text = "この欄には貼り付けできません"
            textSize = 14f
            alpha = 0.6f
            isEnabled = false
            return
        }
        setOnClickListener {
            show(null)
            onPaste(clip)
        }
    }

    private fun label(clip: Clip.Text, length: Int) = clip.text.take(length).replace(Regex("\\s+"), " ")

    /** 縦横比を保って、[height] と、その 2 倍の幅に収める */
    private fun thumbnail(clip: Clip.Image, height: Int): BitmapDrawable {
        val bitmap = clip.thumbnail
        val scale = minOf(height.toFloat() / bitmap.height, height * 2f / bitmap.width)
        return object : BitmapDrawable(resources, bitmap) {
            override fun getIntrinsicWidth() = (bitmap.width * scale).toInt().coerceAtLeast(1)

            override fun getIntrinsicHeight() = (bitmap.height * scale).toInt().coerceAtLeast(1)
        }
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
        show(null)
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

    /** 句読点のキーは 4 文字を並べるので、キーに収まる大きさにする */
    private fun kanaKeys(vararg keys: String) = keys.map {
        character(it).apply { if (it.startsWith("、")) textSize = 14f } to 1.2f
    }.toTypedArray()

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

    private fun kanaModifier() = CharacterKey(context, Engine::key).apply {
        characters = "${Engine.KANA_MODIFIER}  ${Engine.KANA_SEMIVOICED}"
        fixedName = "゛゜小"
        style(R.drawable.function_key, 15f)
    }

    private fun space(label: String? = null) = KeyView(context, false) { Engine.key(' ') }.apply {
        style(R.drawable.key, 15f)
        if (label != null) text = label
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
