package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.Context
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** [KeyboardView] が、キーの上と、キーに重ねる一覧に表示する内容 */
data class KeyboardContent(
    /** 候補の代わりに表示するエラー */
    val message: String? = null,
    val candidates: List<Candidate> = emptyList(),
    /** 選択中の候補。選び始める前は null */
    val selected: Int? = null,
    /** 未確定文字列があるか */
    val isComposing: Boolean = false,
    /** 入力していないときに、貼り付けのボタンにする内容 */
    val latestClip: Clip? = null,
    /** 開ける履歴。履歴を表示しない欄では空 */
    val clipHistory: List<Clip> = emptyList(),
    /** 入力欄が受け付ける、文字列以外の形式 */
    val contentMimeTypes: List<String> = emptyList(),
) {
    val isIdle get() = candidates.isEmpty() && !isComposing
}

/** [KeyboardView] の操作 */
interface KeyboardActions {
    fun press(key: Char)

    /** 押し続けているキーを、もう一度 [press] に渡してよいか */
    fun canRepeat(): Boolean

    fun accept(candidate: Candidate)

    /** すべての候補を求めて、選択できるようにする */
    fun expand()

    /** 変換をやめて、入力中に戻る */
    fun cancel()

    fun paste(clip: Clip)

    fun remove(clip: Clip)

    fun clearClips()
}

/** キーに重ねて表示する一覧 */
private enum class Overlay {
    CANDIDATES, HISTORY;

    fun isAvailable(content: KeyboardContent) = content.message == null && when (this) {
        CANDIDATES -> content.candidates.isNotEmpty()
        HISTORY -> content.isIdle && content.clipHistory.isNotEmpty()
    }
}

/** 候補の一覧とキー。候補の一覧は、キーを押すまで 1 行だけ表示する */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val actions: KeyboardActions) : LinearLayout(context) {
    private var content = KeyboardContent()
    private var overlay: Overlay? = null
    private val bar = LinearLayout(context)
    private val barScroll = HorizontalScrollView(context).apply {
        isHorizontalScrollBarEnabled = false
        addView(bar, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
    }
    private val toggle = PressKey(context) { toggleOverlay() }
    private val barRow = LinearLayout(context).apply { addView(barScroll, LayoutParams(0, LayoutParams.MATCH_PARENT, 1f)) }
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

    private val keys = Keys(context, actions::press, actions::canRepeat)

    init {
        orientation = VERTICAL
        setBackgroundColor(context.getColor(R.color.keyboard))
        val barHeight = resources.getDimensionPixelSize(R.dimen.candidates_height)
        barRow.addView(toggle, LayoutParams(dp(48), LayoutParams.MATCH_PARENT))
        addView(barRow, LayoutParams.MATCH_PARENT, barHeight)
        addView(message, LayoutParams.MATCH_PARENT, barHeight)
        val area = FrameLayout(context)
        for (view in listOf(keys, listScroll)) area.addView(view)
        addView(area, LayoutParams.MATCH_PARENT, resources.getDimensionPixelSize(R.dimen.row_height) * 4)
        setOnApplyWindowInsetsListener { _, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            setPadding(bars.left, 0, bars.right, bars.bottom)
            // 実機 (Android 16・3 ボタンナビゲーション) で、4 行目がナビゲーションバーの裏に隠れたままになることがあった。
            // 原因は未確認で、レイアウト中の requestLayout が失われた場合に備えて、レイアウトの後にもう一度求める
            post { requestLayout() }
            insets
        }
        draw()
    }

    fun show(panel: Panel) {
        open(null)
        keys.show(panel)
    }

    /** [Keys.showPreferred] */
    fun showPreferred() {
        open(null)
        keys.showPreferred()
    }

    /** [next] を表示する。[next] に無い一覧を開いていれば、閉じる */
    fun render(next: KeyboardContent) {
        val previous = content
        if (next == previous) return
        content = next
        overlay = overlay?.takeIf { it.isAvailable(next) }
        draw()
        if (next.candidates != previous.candidates || next.selected != previous.selected) {
            barScroll.post {
                val view = content.selected?.let(bar::getChildAt)
                barScroll.scrollTo(if (view == null) 0 else view.left - (barScroll.width - view.width) / 2, 0)
            }
        }
    }

    private fun toggleOverlay() {
        when {
            overlay == Overlay.CANDIDATES -> {
                open(null)
                // 続けて打鍵しても確定しないように、入力中に戻す
                actions.cancel()
            }
            overlay == Overlay.HISTORY -> open(null)
            content.candidates.isNotEmpty() -> {
                // 入力中の一覧は、ライブ変換で求めた候補だけなので、すべての候補を求める
                if (content.selected == null) actions.expand()
                open(Overlay.CANDIDATES)
            }
            else -> open(Overlay.HISTORY)
        }
    }

    private fun open(next: Overlay?) {
        if (overlay == next) return
        overlay = next
        draw()
        listScroll.scrollTo(0, 0)
    }

    /** [content] と [overlay] を表示する */
    private fun draw() {
        message.text = content.message
        message.visibility = if (content.message != null) VISIBLE else GONE
        barRow.visibility = if (content.message == null) VISIBLE else GONE
        barScroll.visibility = if (overlay == Overlay.CANDIDATES) INVISIBLE else VISIBLE
        listScroll.visibility = if (overlay != null) VISIBLE else GONE
        drawToggle()

        val clips = ClipViews(context, content.contentMimeTypes, ::paste, actions::remove)
        val latest = content.latestClip
        val items = when {
            overlay == Overlay.HISTORY ->
                listOf(barItem(context, "すべて消す").apply { setOnClickListener { actions.clearClips() } })
            content.isIdle && latest != null -> listOf(clips.latest(latest))
            else -> candidateViews()
        }
        bar.removeAllViews()
        for (view in items) bar.addView(view, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)

        val rows = when (overlay) {
            Overlay.CANDIDATES -> candidateRows()
            Overlay.HISTORY -> content.clipHistory.map(clips::historyRow)
            null -> emptyList()
        }
        list.removeAllViews()
        for (row in rows) list.addView(row)
    }

    private fun drawToggle() {
        val isUsed = Overlay.entries.any { it.isAvailable(content) }
        toggle.visibility = if (isUsed) VISIBLE else INVISIBLE
        when {
            overlay == Overlay.CANDIDATES -> toggle.icon(R.drawable.collapse, "候補の一覧を閉じる")
            overlay == Overlay.HISTORY -> toggle.icon(R.drawable.collapse, "クリップボードの履歴を閉じる")
            content.isIdle -> toggle.icon(R.drawable.history, "クリップボードの履歴")
            else -> toggle.icon(R.drawable.expand, "候補の一覧")
        }
    }

    private fun paste(clip: Clip) {
        open(null)
        actions.paste(clip)
    }

    /** 候補を、幅に収まる数ずつ並べる */
    private fun candidateRows(): List<View> {
        val width = width - paddingLeft - paddingRight
        val height = resources.getDimensionPixelSize(R.dimen.candidates_height)
        val rows = mutableListOf<LinearLayout>()
        var used = width
        for (view in candidateViews()) {
            view.maxWidth = width
            view.minHeight = height
            view.measure(MeasureSpec.UNSPECIFIED, MeasureSpec.UNSPECIFIED)
            if (used + view.measuredWidth > width) {
                rows.add(LinearLayout(context))
                used = 0
            }
            rows.last().addView(view)
            used += view.measuredWidth
        }
        return rows
    }

    private fun candidateViews() = content.candidates.mapIndexed { index, candidate ->
        barItem(context, label(candidate)).apply {
            isSelected = index == content.selected
            setOnClickListener { actions.accept(candidate) }
        }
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
}

/** キーの上に並べるボタン */
fun barItem(context: Context, label: CharSequence) = TextView(context).apply {
    text = label
    textSize = 18f
    gravity = Gravity.CENTER
    setPadding(dp(14), 0, dp(14), 0)
    setTextColor(context.getColor(R.color.text))
    setBackgroundResource(R.drawable.candidate)
}

fun View.dp(value: Int) = (value * resources.displayMetrics.density).toInt()
