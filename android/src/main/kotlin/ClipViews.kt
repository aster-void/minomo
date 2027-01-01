package io.github.aster_void.minomo

import android.content.ClipDescription
import android.content.Context
import android.graphics.drawable.BitmapDrawable
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

/** クリップボードの文字列のうち、表示する長さ */
private const val LATEST_LENGTH = 40
private const val HISTORY_LENGTH = 200

/** クリップボードの内容の表示。[mimeTypes] に無い形式の画像は、貼り付けられないことを示す */
class ClipViews(
    private val context: Context,
    private val mimeTypes: List<String>,
    private val onPaste: (Clip) -> Unit,
    private val onRemove: (Clip) -> Unit,
) {
    /** キーの上に表示する、貼り付けのボタン */
    fun latest(clip: Clip): View {
        val paste = context.getDrawable(R.drawable.paste)
        return when (clip) {
            is Clip.Text -> barItem(context, if (clip.isSensitive) "••••••" else label(clip, LATEST_LENGTH)).apply {
                contentDescription = "貼り付け"
                setCompoundDrawablesWithIntrinsicBounds(paste, null, null, null)
            }
            is Clip.Image -> barItem(context, "").apply {
                contentDescription = "画像を貼り付け"
                val height = resources.getDimensionPixelSize(R.dimen.candidates_height) - dp(8)
                setCompoundDrawablesWithIntrinsicBounds(paste, null, thumbnail(clip, height), null)
            }
        }.apply { pastes(clip) }
    }

    /** 履歴の 1 行 */
    fun historyRow(clip: Clip): View {
        val item = barItem(context, if (clip is Clip.Text) label(clip, HISTORY_LENGTH) else "").apply {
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
            setOnClickListener { onRemove(clip) }
        }
        return LinearLayout(context).apply {
            addView(item, LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
            addView(remove, LinearLayout.LayoutParams(dp(48), LayoutParams.MATCH_PARENT))
        }
    }

    private fun TextView.pastes(clip: Clip) {
        compoundDrawablePadding = dp(8)
        if (clip is Clip.Image && mimeTypes.none { ClipDescription.compareMimeTypes(clip.type, it) }) {
            contentDescription = null
            text = "この欄には貼り付けできません"
            textSize = 14f
            alpha = 0.6f
            isEnabled = false
            return
        }
        setOnClickListener { onPaste(clip) }
    }

    private fun label(clip: Clip.Text, length: Int) = clip.text.take(length).replace(Regex("\\s+"), " ")

    /** 縦横比を保って、[height] と、その 2 倍の幅に収める */
    private fun thumbnail(clip: Clip.Image, height: Int): BitmapDrawable {
        val bitmap = clip.thumbnail
        val scale = minOf(height.toFloat() / bitmap.height, height * 2f / bitmap.width)
        return object : BitmapDrawable(context.resources, bitmap) {
            override fun getIntrinsicWidth() = (bitmap.width * scale).toInt().coerceAtLeast(1)

            override fun getIntrinsicHeight() = (bitmap.height * scale).toInt().coerceAtLeast(1)
        }
    }
}
