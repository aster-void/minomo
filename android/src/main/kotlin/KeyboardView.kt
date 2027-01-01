package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.ClipDescription
import android.content.Context
import android.graphics.drawable.BitmapDrawable
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextUtils
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** クリップボードの文字列のうち、表示する長さ */
private const val LATEST_LENGTH = 40
private const val HISTORY_LENGTH = 200

/** キーに重ねて表示する一覧 */
private enum class Overlay { CANDIDATES, HISTORY }

/** 候補の一覧とキー。候補の一覧は、キーを押すまで 1 行だけ表示する */
@SuppressLint("ViewConstructor")
class KeyboardView(
    context: Context,
    onKey: (Char) -> Unit,
    canRepeat: () -> Boolean,
    private val onPaste: (Clip) -> Unit,
) : LinearLayout(context) {
    private var overlay: Overlay? = null

    /** [Clips.latest] */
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
    private val expand = functionKey(context) {
        when {
            overlay == Overlay.CANDIDATES -> closeList()
            overlay == Overlay.HISTORY -> show(null)
            candidates.isNotEmpty() -> openList()
            else -> openHistory()
        }
    }
    private val barRow = LinearLayout(context).apply { addView(barScroll, LayoutParams(0, LayoutParams.MATCH_PARENT, 1f)) }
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

    private val keys = Keys(context, onKey, canRepeat)

    init {
        orientation = VERTICAL
        setBackgroundColor(context.getColor(R.color.keyboard))
        val barHeight = resources.getDimensionPixelSize(R.dimen.candidates_height)
        barRow.addView(expand, LayoutParams(dp(48), LayoutParams.MATCH_PARENT))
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
        showMessage(null)
        showCandidates(emptyList(), null)
    }

    fun show(panel: Panel) {
        show(null)
        keys.show(panel)
    }

    /** [Keys.showPreferred] */
    fun showPreferred() {
        show(null)
        keys.showPreferred()
    }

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

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
