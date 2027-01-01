package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Paint
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ImageSpan
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.TextView
import kotlin.math.abs
import kotlin.math.max

private const val REPEAT_DELAY = 400L
private const val REPEAT_INTERVAL = 50L

/** フリックとみなす移動の距離 (dp) */
private const val FLICK_DISTANCE = 18

/** キーの形の背景。[color] は、触れていないときの色のリソース */
fun View.setKeyBackground(color: Int) {
    setBackgroundResource(R.drawable.key)
    backgroundTintList = ColorStateList(
        arrayOf(intArrayOf(android.R.attr.state_pressed), intArrayOf()),
        intArrayOf(context.getColor(R.color.pressed_key), context.getColor(color)),
    )
}

/** キーの見た目 */
@SuppressLint("ViewConstructor", "AppCompatCustomView")
abstract class KeyView(context: Context, color: Int, size: Float) : TextView(context) {
    init {
        gravity = Gravity.CENTER
        textSize = size
        setTextColor(context.getColor(R.color.text))
        setKeyBackground(color)
    }
}

/** 触れたときに [onPress] を呼ぶキー。[canRepeat] があれば、触れている間、[canRepeat] が true を返すたびに [onPress] を繰り返す */
@SuppressLint("ViewConstructor")
class PressKey(
    context: Context,
    color: Int = R.color.function_key,
    private val canRepeat: (() -> Boolean)? = null,
    private val onPress: () -> Unit,
) : KeyView(context, color, 15f) {
    private val repeater = object : Runnable {
        override fun run() {
            if (canRepeat?.invoke() == true) onPress()
            postDelayed(this, REPEAT_INTERVAL)
        }
    }

    init {
        // TalkBack はタッチの代わりにクリックを送る
        setOnClickListener { onPress() }
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                isPressed = true
                // 2 本の指が重なる速い打鍵で、順序が入れ替わらないようにする
                CharacterKey.finishTouched()
                onPress()
                if (canRepeat != null) postDelayed(repeater, REPEAT_DELAY)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                isPressed = false
                removeCallbacks(repeater)
            }
        }
        return true
    }

    fun label(label: String) {
        text = label
        contentDescription = null
    }

    fun icon(drawable: Int, description: String) {
        text = SpannableString(" ").apply {
            val span = ImageSpan(context, drawable, ImageSpan.ALIGN_CENTER)
            setSpan(span, 0, 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        contentDescription = description
    }
}

/** 触れて離すか、フリックしたときに入力する文字。null の方向へのフリックは、[center] を入力する */
data class Flicks(
    val center: Char,
    val left: Char? = null,
    val up: Char? = null,
    val right: Char? = null,
    val down: Char? = null,
)

/**
 * 文字を入力するキー。どの方向へのフリックかが決まるように、指を離すか、ほかのキーに触れたときに入力する。
 *
 * [label] は、触れていないときに [Flicks.center] の代わりに表示する文字列。[showsChosen] なら、触れている間は、入力する文字を表示する。
 * [showsHint] なら、[Flicks.up] を右上に表示する。
 */
@SuppressLint("ViewConstructor")
class CharacterKey(
    context: Context,
    flicks: Flicks,
    color: Int = R.color.key,
    size: Float = 22f,
    private val label: String? = null,
    private val showsChosen: Boolean = true,
    private val showsHint: Boolean = false,
    private val onType: (Char) -> Unit,
) : KeyView(context, color, size) {
    var flicks = flicks
        set(value) {
            field = value
            text = name
            invalidate()
        }

    private val name get() = label ?: flicks.center.toString()
    private val hintPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = context.getColor(R.color.secondary_text)
        textAlign = Paint.Align.RIGHT
        textSize = resources.getDimension(R.dimen.hint)
    }
    private var downX = 0f
    private var downY = 0f
    private var chosen = flicks.center

    init {
        text = name
        // TalkBack はタッチの代わりにクリックを送る
        setOnClickListener { onType(this.flicks.center) }
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val hint = flicks.up?.takeIf { showsHint } ?: return
        val right = width - resources.getDimension(R.dimen.key_gap) * 2
        val top = resources.getDimension(R.dimen.row_gap)
        canvas.drawText(hint.toString(), right, top - hintPaint.ascent(), hintPaint)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                finishTouched()
                touched = this
                isPressed = true
                downX = event.x
                downY = event.y
                choose(flicks.center)
            }
            MotionEvent.ACTION_MOVE -> if (touched == this) choose(flicked(event.x - downX, event.y - downY))
            MotionEvent.ACTION_UP -> finish()
            MotionEvent.ACTION_CANCEL -> release()
        }
        return true
    }

    private fun flicked(x: Float, y: Float) = when {
        max(abs(x), abs(y)) < FLICK_DISTANCE * resources.displayMetrics.density -> null
        abs(x) > abs(y) -> if (x < 0) flicks.left else flicks.right
        else -> if (y < 0) flicks.up else flicks.down
    } ?: flicks.center

    private fun choose(character: Char) {
        chosen = character
        val shown = if (showsChosen) character.toString() else name
        if (!text.contentEquals(shown)) text = shown
    }

    private fun finish() {
        if (touched != this) return
        release()
        onType(chosen)
    }

    private fun release() {
        isPressed = false
        if (touched != this) return
        touched = null
        text = name
    }

    companion object {
        /** 触れていて、まだ入力していないキー */
        private var touched: CharacterKey? = null

        fun finishTouched() = touched?.finish()
    }
}
