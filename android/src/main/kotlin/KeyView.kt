package io.github.aster_void.minomo

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ImageSpan
import android.view.Gravity
import android.view.MotionEvent
import android.widget.TextView
import kotlin.math.abs
import kotlin.math.max

private const val REPEAT_DELAY = 400L
private const val REPEAT_INTERVAL = 50L

/** フリックとみなす移動の距離 (dp) */
private const val FLICK_DISTANCE = 18

/** 触れたときに入力するキー。[canRepeat] があれば、触れている間、[canRepeat] が true を返すたびに入力を繰り返す */
@SuppressLint("ViewConstructor", "AppCompatCustomView")
open class KeyView(
    context: Context,
    private val canRepeat: (() -> Boolean)?,
    private val onPress: () -> Unit,
) : TextView(context) {
    private val repeater = object : Runnable {
        override fun run() {
            if (canRepeat?.invoke() == true) onPress()
            postDelayed(this, REPEAT_INTERVAL)
        }
    }

    init {
        gravity = Gravity.CENTER
        setTextColor(context.getColor(R.color.text))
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

    fun style(background: Int, size: Float) {
        textSize = size
        setBackgroundResource(background)
    }
}

/** 文字以外のキー */
fun functionKey(context: Context, canRepeat: (() -> Boolean)? = null, onPress: () -> Unit) =
    KeyView(context, canRepeat, onPress).apply { style(R.drawable.function_key, 15f) }

/** 文字を入力するキー。どの方向へのフリックかが決まるように、指を離すか、ほかのキーに触れたときに入力する */
@SuppressLint("ViewConstructor")
class CharacterKey(context: Context, private val onType: (Char) -> Unit) : KeyView(context, null, {}) {
    /** 中央・左・上・右・下の順に並べた文字。無い方向は、空白にするか省く */
    var characters = ""
        set(value) {
            field = value
            text = name
            invalidate()
        }

    /** 入力する文字の代わりに、常に表示する文字列 */
    var fixedName: String? = null
        set(value) {
            field = value
            text = name
        }

    /** 触れていないときに表示する文字列 */
    private val name
        // 句読点と記号は、行の名前が無いので、すべて表示する
        get() = fixedName ?: if (characters.startsWith("、")) characters.take(4) else characters.take(1)

    /** 上へのフリックで入力する文字を、右上に表示するか */
    var showsHint = false
    private val hintPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = context.getColor(R.color.secondary_text)
        textAlign = Paint.Align.RIGHT
        textSize = resources.getDimension(R.dimen.hint)
    }
    private var downX = 0f
    private var downY = 0f
    private var chosen = ' '

    init {
        setOnClickListener { onType(characters[0]) }
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (!showsHint) return
        val right = width - resources.getDimension(R.dimen.key_gap) * 2
        val top = resources.getDimension(R.dimen.row_gap)
        canvas.drawText(characters.drop(2).take(1), right, top - hintPaint.ascent(), hintPaint)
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
                choose(characters[0])
            }
            MotionEvent.ACTION_MOVE -> if (touched == this) choose(flicked(event.x - downX, event.y - downY))
            MotionEvent.ACTION_UP -> finish()
            MotionEvent.ACTION_CANCEL -> release()
        }
        return true
    }

    private fun flicked(x: Float, y: Float): Char {
        val direction = when {
            max(abs(x), abs(y)) < FLICK_DISTANCE * resources.displayMetrics.density -> 0
            abs(x) > abs(y) -> if (x < 0) 1 else 3
            else -> if (y < 0) 2 else 4
        }
        return characters.getOrNull(direction)?.takeIf { it != ' ' } ?: characters[0]
    }

    /** 指を離すまで、入力する文字をキーに表示する */
    private fun choose(character: Char) {
        chosen = character
        val shown = fixedName ?: character.toString()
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
