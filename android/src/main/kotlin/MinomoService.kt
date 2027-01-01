package io.github.aster_void.minomo

import android.app.KeyguardManager
import android.content.ClipDescription
import android.content.ClipboardManager
import android.inputmethodservice.InputMethodService
import android.text.SpannableString
import android.text.Spanned
import android.text.style.BackgroundColorSpan
import android.text.style.UnderlineSpan
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputContentInfo

/**
 * エンジンに渡す左文脈の、UTF-16 の長さ。エンジンで最も長い文脈を使う src/english の `LEFT_LENGTH` (100 文字) が、
 * すべてサロゲートペアでも足りる長さにする
 */
private const val LEFT_LENGTH = 200

class MinomoService : InputMethodService() {
    /** 入力欄に表示している未確定文字列 */
    private var preedit: String? = null
    private var keyboard: KeyboardView? = null
    private val clipboard by lazy { getSystemService(ClipboardManager::class.java) }
    private val clipListener = ClipboardManager.OnPrimaryClipChangedListener(::receiveClip)

    override fun onCreate() {
        setTheme(R.style.Keyboard)
        super.onCreate()
        Engine.listener = ::apply
        Clips.listener = ::showClips
        clipboard.addPrimaryClipChangedListener(clipListener)
    }

    override fun onDestroy() {
        Engine.listener = null
        Clips.listener = null
        clipboard.removePrimaryClipChangedListener(clipListener)
        super.onDestroy()
    }

    override fun onCreateInputView(): View =
        KeyboardView(this, ::press, ::canRepeat, ::paste).also { keyboard = it }

    override fun onEvaluateFullscreenMode() = false

    override fun onStartInput(info: EditorInfo, restarting: Boolean) {
        super.onStartInput(info, restarting)
        reset()
    }

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        // 表示の前に届いた insets が古いままにならないようにする
        keyboard?.requestApplyInsets()
        keyboard?.contentMimeTypes = info.contentMimeTypes.orEmpty().toList()
        // OS は、ロック中の端末ではクリップボードを読ませない
        keyboard?.canOpenHistory =
            !info.isPassword() && !getSystemService(KeyguardManager::class.java).isDeviceLocked
        receiveClip()
        Clips.expire()
        showClips()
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
        sendSurrounding()
    }

    private fun sendSurrounding() {
        if (!acceptsJapanese()) return
        val connection = currentInputConnection ?: return
        val left = connection.getTextBeforeCursor(LEFT_LENGTH, 0) ?: return
        // 英単語の途中かどうかの判定に使うのは、右の 1 文字だけ
        val right = connection.getTextAfterCursor(1, 0) ?: ""
        Engine.surrounding(left, right)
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

    /** 変換しない欄では、エンジンの読み込み中でも入力できるように、エンジンを経由せずにアプリに渡す */
    private fun press(key: Char) {
        if (acceptsJapanese()) Engine.key(key) else passKey(key)
        // 文字キーだけで、空白と、制御文字で表すキーは含まない
        if (key > ' ') Clips.dismissLatest()
    }

    /** 指を離した後まで削除やカーソルの移動が続かないように、エンジンの処理が追いつくのを待つ */
    private fun canRepeat() = !acceptsJapanese() || !Engine.hasPending()

    /** 入力欄が無くなった後も、押し続けているキーから呼ぶ */
    private fun acceptsJapanese() = currentInputEditorInfo?.acceptsJapanese() == true

    private fun passKey(key: Char) {
        when (key) {
            Engine.BACKSPACE -> sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
            Engine.LEFT -> moveCursor(KeyEvent.KEYCODE_DPAD_LEFT, currentInputConnection?.getTextBeforeCursor(1, 0))
            Engine.RIGHT -> moveCursor(KeyEvent.KEYCODE_DPAD_RIGHT, currentInputConnection?.getTextAfterCursor(1, 0))
            Engine.KANA_MODIFIER, Engine.KANA_SEMIVOICED -> Unit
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

    private fun receiveClip() = Clips.receive(this, clipboard.primaryClip)

    private fun showClips() {
        keyboard?.showClips(Clips.latest, Clips.history)
    }

    private fun paste(clip: Clip) {
        val connection = currentInputConnection ?: return
        when (clip) {
            is Clip.Text -> connection.commitText(clip.text, 1)
            is Clip.Image -> connection.commitContent(
                InputContentInfo(clip.uri(this), ClipDescription("画像", arrayOf(clip.type))),
                InputConnection.INPUT_CONTENT_GRANT_READ_URI_PERMISSION,
                null,
            )
        }
        Clips.dismiss(clip)
    }
}

private fun EditorInfo.isNumeric() = when (inputType and EditorInfo.TYPE_MASK_CLASS) {
    EditorInfo.TYPE_CLASS_NUMBER, EditorInfo.TYPE_CLASS_PHONE, EditorInfo.TYPE_CLASS_DATETIME -> true
    else -> false
}

private fun EditorInfo.isPassword(): Boolean {
    val variation = inputType and EditorInfo.TYPE_MASK_VARIATION
    return when (inputType and EditorInfo.TYPE_MASK_CLASS) {
        EditorInfo.TYPE_CLASS_TEXT ->
            variation == EditorInfo.TYPE_TEXT_VARIATION_PASSWORD ||
                variation == EditorInfo.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
                variation == EditorInfo.TYPE_TEXT_VARIATION_WEB_PASSWORD
        EditorInfo.TYPE_CLASS_NUMBER -> variation == EditorInfo.TYPE_NUMBER_VARIATION_PASSWORD
        else -> false
    }
}

/** 未確定文字列を表示できない欄 (端末エミュレーターなどの `TYPE_NULL`)・数値の欄・パスワード欄では変換しない */
private fun EditorInfo.acceptsJapanese() =
    inputType and EditorInfo.TYPE_MASK_CLASS == EditorInfo.TYPE_CLASS_TEXT && !isPassword()
