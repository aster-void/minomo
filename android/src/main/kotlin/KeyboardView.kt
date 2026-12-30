package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.Context
import android.text.SpannableString
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.ImageSpan
import android.text.style.RelativeSizeSpan
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.TextView

private const val REPEAT_DELAY = 400L
private const val REPEAT_INTERVAL = 50L

/** 文字キーに割り当てる文字。上から 10・10・7 個ずつ並ぶ */
private enum class Layer(val keys: String) {
    LETTERS("qwertyuiopasdfghjkl-zxcvbnm"),
    SHIFTED("QWERTYUIOPASDFGHJKL-ZXCVBNM"),
    SYMBOLS("1234567890-/:;()@\"'&!?#%+=*"),
    MORE_SYMBOLS("1234567890[]{}<>_\\|~$^`!?+="),
    ;

    val shift: Layer
        get() = when (this) {
            LETTERS -> SHIFTED
            SHIFTED -> LETTERS
            SYMBOLS -> MORE_SYMBOLS
            MORE_SYMBOLS -> SYMBOLS
        }

    val isLetters get() = this == LETTERS || this == SHIFTED
}

/** 候補の一覧と QWERTY のキー */
@SuppressLint("ViewConstructor")
class KeyboardView(
    context: Context,
    private val onKey: (Char) -> Unit,
    private val onSelect: (Int) -> Unit,
    onSwitch: () -> Unit,
) : LinearLayout(context) {
    private var layer = Layer.LETTERS
    private val candidates = LinearLayout(context)
    private val candidatesScroll = HorizontalScrollView(context).apply {
        isHorizontalScrollBarEnabled = false
        addView(candidates, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
    }
    private val message = TextView(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        setPadding(dp(12), 0, dp(12), 0)
        setTextColor(context.getColor(R.color.text))
    }
    private val characters = List(27) { index -> key { type(layer.keys[index]) } }
    private val shift = functionKey { show(layer.shift) }
    private val symbols = functionKey { show(if (layer.isLetters) Layer.SYMBOLS else Layer.LETTERS) }

    init {
        orientation = VERTICAL
        setBackgroundColor(context.getColor(R.color.keyboard))
        val candidatesHeight = resources.getDimensionPixelSize(R.dimen.candidates_height)
        addView(candidatesScroll, LayoutParams.MATCH_PARENT, candidatesHeight)
        addView(message, LayoutParams.MATCH_PARENT, candidatesHeight)
        addRow(characters.subList(0, 10).map { it to 1f })
        addRow(characters.subList(10, 20).map { it to 1f })
        val backspace = functionKey(repeat = true) { onKey(Engine.BACKSPACE) }
        backspace.icon(R.drawable.backspace, "削除")
        addRow(listOf(shift to 1.5f) + characters.subList(20, 27).map { it to 1f } + (backspace to 1.5f))
        val switch = keyView(R.drawable.function_key, 15f)
        switch.setOnClickListener { onSwitch() }
        switch.icon(R.drawable.globe, "キーボードの切り替え")
        val space = key { onKey(' ') }
        space.contentDescription = "スペース"
        val enter = functionKey { onKey(Engine.ENTER) }
        enter.icon(R.drawable.enter, "確定")
        addRow(
            listOf(
                symbols to 1.5f,
                switch to 1f,
                key { type(',') }.apply { text = "," } to 1f,
                space to 4f,
                key { type('.') }.apply { text = "." } to 1f,
                enter to 1.5f,
            ),
        )
        setOnApplyWindowInsetsListener { _, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            setPadding(bars.left, 0, bars.right, bars.bottom)
            insets
        }
        showMessage(null)
        show(Layer.LETTERS)
    }

    fun showFirstLayer(numeric: Boolean) = show(if (numeric) Layer.SYMBOLS else Layer.LETTERS)

    fun showMessage(text: String?) {
        message.text = text
        message.visibility = if (text != null) VISIBLE else GONE
        candidatesScroll.visibility = if (text == null) VISIBLE else GONE
    }

    fun showCandidates(list: List<Candidate>, selected: Int?) {
        candidates.removeAllViews()
        list.forEachIndexed { index, candidate ->
            val view = TextView(context).apply {
                text = label(candidate)
                textSize = 18f
                gravity = Gravity.CENTER
                isSelected = index == selected
                setPadding(dp(14), 0, dp(14), 0)
                setTextColor(context.getColor(R.color.text))
                setBackgroundResource(R.drawable.candidate)
                setOnClickListener { onSelect(index) }
            }
            candidates.addView(view, LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT)
        }
        candidatesScroll.post {
            val view = candidates.getChildAt(selected ?: 0) ?: return@post
            candidatesScroll.scrollTo(view.left - (candidatesScroll.width - view.width) / 2, 0)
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

    private fun type(character: Char) {
        onKey(character)
        if (layer == Layer.SHIFTED) show(Layer.LETTERS)
    }

    private fun show(layer: Layer) {
        this.layer = layer
        characters.forEachIndexed { index, view -> view.text = layer.keys[index].toString() }
        symbols.text = if (layer.isLetters) "?123" else "ABC"
        when (layer) {
            Layer.LETTERS -> shift.icon(R.drawable.shift, "Shift")
            Layer.SHIFTED -> shift.icon(R.drawable.shift_on, "Shift")
            Layer.SYMBOLS -> shift.label("[{<")
            Layer.MORE_SYMBOLS -> shift.label("-/:")
        }
    }

    private fun addRow(keys: List<Pair<View, Float>>) {
        val row = LinearLayout(context)
        for ((key, weight) in keys) row.addView(key, LayoutParams(0, LayoutParams.MATCH_PARENT, weight))
        addView(row, LayoutParams.MATCH_PARENT, resources.getDimensionPixelSize(R.dimen.row_height))
    }

    private fun functionKey(repeat: Boolean = false, onPress: () -> Unit) =
        keyView(R.drawable.function_key, 15f).apply { onDown(repeat, onPress) }

    private fun key(onPress: () -> Unit) = keyView(R.drawable.key, 22f).apply { onDown(false, onPress) }

    private fun keyView(background: Int, size: Float) = TextView(context).apply {
        gravity = Gravity.CENTER
        textSize = size
        setTextColor(context.getColor(R.color.text))
        setBackgroundResource(background)
    }

    /** 2 本の指が重なる速い打鍵で順序が入れ替わらないように、指を離す前に入力する */
    @SuppressLint("ClickableViewAccessibility")
    private fun View.onDown(repeat: Boolean, onPress: () -> Unit) {
        val repeater = object : Runnable {
            override fun run() {
                // 指を離した後まで削除が続かないように、処理が追いつくのを待つ
                if (!Engine.hasPending()) onPress()
                postDelayed(this, REPEAT_INTERVAL)
            }
        }
        setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    view.isPressed = true
                    onPress()
                    if (repeat) postDelayed(repeater, REPEAT_DELAY)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    view.isPressed = false
                    removeCallbacks(repeater)
                }
            }
            true
        }
        // TalkBack はタッチの代わりにクリックを送る
        setOnClickListener { onPress() }
    }

    private fun TextView.label(label: String) {
        text = label
        contentDescription = null
    }

    private fun TextView.icon(drawable: Int, description: String) {
        text = SpannableString(" ").apply {
            val span = ImageSpan(context, drawable, ImageSpan.ALIGN_CENTER)
            setSpan(span, 0, 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        contentDescription = description
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
