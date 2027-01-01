package io.github.aster_void.minomo

import android.os.Handler
import android.os.Looper
import java.util.concurrent.LinkedBlockingQueue
import org.json.JSONArray
import org.json.JSONObject

data class Candidate(val text: String, val description: String?)

/** 入力欄への指示。src/session の `Effect` と対応する */
sealed interface Effect {
    data class Commit(val text: String) : Effect

    data class Preedit(val text: String?, val converted: Boolean) : Effect

    /** [index] は選択中の候補。変換キーを押す前は null */
    data class Candidates(val list: List<Candidate>, val index: Int?) : Effect

    data class Message(val text: String?) : Effect

    /** [key] をアプリに渡す */
    data class PassKey(val key: Char) : Effect
}

/**
 * 変換エンジン。プロセスが終わるまで、専用のスレッド 1 つで動かす。MoonBit の参照カウントは atomic でないので、MoonBit の値はほかのスレッドに渡さない。
 *
 * 公開しているメンバーは、メインスレッドから呼ぶ。[hasPending] だけは、エンジンのスレッドも呼ぶ。
 */
object Engine {
    const val BACKSPACE = '\b'
    const val ENTER = '\n'
    const val LEFT = '\u001c'
    const val RIGHT = '\u001d'

    /** フリック入力の「゛゜小」。直前のかなを、濁音・半濁音・小書きのかなに替える */
    const val KANA_MODIFIER = '\u001e'

    /** 「゛゜小」の右フリック。直前のかなを半濁音にする */
    const val KANA_SEMIVOICED = '\u001f'

    /** 正規表現は、対になったサロゲートを 1 文字として読む */
    private val UNPAIRED_SURROGATE = Regex("\\p{Cs}")

    private class Event(val session: Int, val json: String, val key: Char?)

    private val events = LinkedBlockingQueue<Event>()
    private val main = Handler(Looper.getMainLooper())

    /** エンジンのスレッドだけが使う */
    private var received: Event? = null

    private var session = 0

    var listener: ((List<Effect>) -> Unit)? = null

    init {
        System.loadLibrary("minomo")
        // Linux のメインスレッドと同じ大きさのスタックにする
        Thread(null, ::run, "minomo", 8L shl 20).start()
    }

    /** 未確定の入力を破棄する。以前の入力への指示は、遅れて届いても [listener] に渡さない。 */
    fun reset() {
        put("closed", true)
        session++
    }

    /** 以後、[reset] までのキーをすべてアプリに渡す */
    fun passKeys() = put("secret", true)

    /** カーソルの左右の文章。UTF-16 の長さで切った文章は、端がサロゲートペアの片方になることがある */
    fun surrounding(left: CharSequence, right: CharSequence) =
        put(JSONObject().put("left", withoutUnpairedSurrogates(left)).put("right", withoutUnpairedSurrogates(right)))

    fun key(key: Char) = put("key", key.toString(), key)

    /** 表示している候補を確定する。候補の一覧が打鍵に追いついていなければ、何も起きない */
    fun accept(text: String) = put("accept", text)

    fun convert() = put("convert", true)

    /** 変換をやめて、入力中に戻る */
    fun cancel() = put("cancel", true)

    /** MoonBit の `@utf8.encode` は、対になっていないサロゲートがあると panic する */
    private fun withoutUnpairedSurrogates(text: CharSequence) = text.replace(UNPAIRED_SURROGATE, "")

    private fun put(name: String, value: Any, key: Char? = null) = put(JSONObject().put(name, value), key)

    private fun put(json: JSONObject, key: Char? = null) {
        events.put(Event(session, json.put("id", session.toString()).toString(), key))
    }

    private external fun run()

    // 以下は、エンジンのスレッドが jni.c から呼ぶ

    private fun receive(): String = events.take().also { received = it }.json

    fun hasPending(): Boolean = events.isNotEmpty()

    /** [json] の形式は src/connection/jni の `write_effects` */
    private fun send(id: String, json: String) {
        val key = received?.key
        val array = JSONArray(json)
        val effects = List(array.length()) { read(array.getJSONObject(it), key) }
        main.post { if (id == session.toString()) listener?.invoke(effects) }
    }

    private fun read(json: JSONObject, key: Char?): Effect = when {
        json.has("commit") -> Effect.Commit(json.getString("commit"))
        json.has("preedit") -> Effect.Preedit(json.stringOrNull("preedit"), json.optBoolean("converted"))
        json.has("candidates") -> {
            val list = json.optJSONArray("candidates") ?: JSONArray()
            Effect.Candidates(
                List(list.length()) {
                    val candidate = list.getJSONObject(it)
                    Candidate(candidate.getString("text"), candidate.stringOrNull("description"))
                },
                if (json.isNull("index")) null else json.getInt("index"),
            )
        }
        json.has("message") -> Effect.Message(json.stringOrNull("message"))
        json.has("passKey") -> Effect.PassKey(checkNotNull(key))
        else -> error("未知の指示")
    }

    private fun JSONObject.stringOrNull(name: String) = if (isNull(name)) null else getString(name)
}
