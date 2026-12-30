package io.github.aster_void.minomo

import android.content.ClipboardManager
import android.inputmethodservice.InputMethodService
import android.text.SpannableString
import android.text.Spanned
import android.text.style.BackgroundColorSpan
import android.text.style.UnderlineSpan
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager

/** エンジンに渡す左文脈の長さ。src/zenz の `LEFT_LENGTH` は、記号を除いた 40 文字 */
private const val LEFT_LENGTH = 64

/** 貼り付けのボタンに表示する長さ */
private const val CLIP_LENGTH = 40

class MinomoService : InputMethodService() {
    /** 入力欄に表示している未確定文字列 */
    private var preedit: String? = null
    private var keyboard: KeyboardView? = null
    private val clipboard by lazy { getSystemService(ClipboardManager::class.java) }
    private val showClip = ClipboardManager.OnPrimaryClipChangedListener { keyboard?.clip = clipLabel() }

    override fun onCreate() {
        setTheme(R.style.Keyboard)
        super.onCreate()
        Engine.listener = ::apply
        clipboard.addPrimaryClipChangedListener(showClip)
    }

    override fun onDestroy() {
        Engine.listener = null
        clipboard.removePrimaryClipChangedListener(showClip)
        super.onDestroy()
    }

    override fun onCreateInputView(): View =
        KeyboardView(this, ::paste, ::switchKeyboard).also { keyboard = it }

    override fun onEvaluateFullscreenMode() = false

    override fun onStartInput(info: EditorInfo, restarting: Boolean) {
        super.onStartInput(info, restarting)
        reset()
    }

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        keyboard?.clip = clipLabel()
        if (restarting) return
        when {
            info.isNumeric() -> keyboard?.show(Panel.NUMBERS)
            info.acceptsJapanese() -> keyboard?.showPreferred()
            else -> keyboard?.show(Panel.LETTERS)
        }
    }

    override fun onUpdateSelection(
        oldSelStart: Int,
        oldSelEnd: Int,
        newSelStart: Int,
        newSelEnd: Int,
        candidatesStart: Int,
        candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        val preedit = preedit ?: return sendSurrounding()
        val moved = if (candidatesEnd >= 0) {
            newSelStart != candidatesEnd || newSelEnd != candidatesEnd
        } else {
            // 未確定文字列を表示する前の通知が遅れて届いたか、アプリが未確定文字列を破棄した
            currentInputConnection?.getTextBeforeCursor(preedit.length, 0)?.endsWith(preedit) == false
        }
        if (moved) reset()
    }

    /** 未確定文字列を、表示しているとおりに確定し、カーソルの位置から始め直す */
    private fun reset() {
        currentInputConnection?.finishComposingText()
        preedit = null
        keyboard?.showCandidates(emptyList(), null)
        keyboard?.showMessage(null)
        keyboard?.isComposing = false
        Engine.reset()
        if (currentInputEditorInfo.acceptsJapanese()) sendSurrounding() else Engine.passKeys()
    }

    private fun sendSurrounding() {
        if (!currentInputEditorInfo.acceptsJapanese()) return
        val connection = currentInputConnection ?: return
        val left = connection.getTextBeforeCursor(LEFT_LENGTH, 0) ?: return
        // 英単語の途中かどうかの判定に使うのは、右の 1 文字だけ
        val right = connection.getTextAfterCursor(1, 0) ?: ""
        Engine.surrounding(left.toString(), right.toString())
    }

    private fun apply(effects: List<Effect>) {
        val connection = currentInputConnection ?: return
        connection.beginBatchEdit()
        for (effect in effects) {
            when (effect) {
                is Effect.Commit -> {
                    connection.commitText(effect.text, 1)
                    preedit = null
                }
                is Effect.Preedit -> {
                    if (effect.text != null) {
                        connection.setComposingText(decorate(effect.text, effect.converted), 1)
                    } else if (preedit != null) {
                        connection.commitText("", 1)
                    }
                    preedit = effect.text
                }
                is Effect.Candidates -> keyboard?.showCandidates(effect.list, effect.index)
                is Effect.Message -> keyboard?.showMessage(effect.text)
                is Effect.PassKey -> Unit
            }
        }
        connection.endBatchEdit()
        keyboard?.isComposing = preedit != null
        // src/session は PassKey を最後に置く
        val last = effects.lastOrNull()
        if (last is Effect.PassKey) passKey(last.key)
    }

    private fun passKey(key: Char) {
        when (key) {
            Engine.BACKSPACE -> sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
            Engine.LEFT -> moveCursor(KeyEvent.KEYCODE_DPAD_LEFT, currentInputConnection?.getTextBeforeCursor(1, 0))
            Engine.RIGHT -> moveCursor(KeyEvent.KEYCODE_DPAD_RIGHT, currentInputConnection?.getTextAfterCursor(1, 0))
            Engine.KANA_MODIFIER -> Unit
            else -> sendKeyChar(key)
        }
    }

    /** 文章の端で矢印キーを送ると、隣の入力欄にフォーカスが移る。[next] は移動する先の文字で、アプリが答えなければ null */
    private fun moveCursor(keyCode: Int, next: CharSequence?) {
        val canMove = next == null || next.isNotEmpty() || currentInputEditorInfo.inputType == EditorInfo.TYPE_NULL
        if (canMove) sendDownUpKeyEvents(keyCode)
    }

    private fun decorate(text: String, converted: Boolean) = SpannableString(text).apply {
        setSpan(UnderlineSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (converted) setSpan(BackgroundColorSpan(getColor(R.color.converted)), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }

    private fun clipText() = clipboard.primaryClip?.getItemAt(0)?.text?.takeIf { it.isNotEmpty() }

    private fun clipLabel(): String? {
        val text = clipText() ?: return null
        // パスワードマネージャーなどが付ける印。キーは API 33 の ClipDescription.EXTRA_IS_SENSITIVE で、それより前の端末でも使われる
        val isSensitive = clipboard.primaryClipDescription?.extras?.getBoolean("android.content.extra.IS_SENSITIVE") == true
        return if (isSensitive) "••••••" else text.take(CLIP_LENGTH).replace(Regex("\\s+"), " ")
    }

    private fun paste() {
        currentInputConnection?.commitText(clipText() ?: return, 1)
    }

    private fun switchKeyboard() {
        if (!switchToNextInputMethod(false)) {
            getSystemService(InputMethodManager::class.java).showInputMethodPicker()
        }
    }
}

private fun EditorInfo.isNumeric() = when (inputType and EditorInfo.TYPE_MASK_CLASS) {
    EditorInfo.TYPE_CLASS_NUMBER, EditorInfo.TYPE_CLASS_PHONE, EditorInfo.TYPE_CLASS_DATETIME -> true
    else -> false
}

/** 未確定文字列を表示できない欄 (端末エミュレーターなどの `TYPE_NULL`)・数値の欄・パスワード欄では変換しない */
private fun EditorInfo.acceptsJapanese(): Boolean {
    if (inputType and EditorInfo.TYPE_MASK_CLASS != EditorInfo.TYPE_CLASS_TEXT) return false
    return when (inputType and EditorInfo.TYPE_MASK_VARIATION) {
        EditorInfo.TYPE_TEXT_VARIATION_PASSWORD,
        EditorInfo.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
        EditorInfo.TYPE_TEXT_VARIATION_WEB_PASSWORD,
        -> false
        else -> true
    }
}
