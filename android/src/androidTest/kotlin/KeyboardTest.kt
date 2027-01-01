package io.github.aster_void.minomo

import android.app.Activity
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import android.os.PersistableBundle
import android.os.SystemClock
import android.provider.MediaStore
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.InputDevice
import android.view.MotionEvent
import android.view.inputmethod.EditorInfo
import android.webkit.WebView
import android.widget.EditText
import android.widget.LinearLayout
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

private const val TIMEOUT = 10_000L

/** かなの画面のキーの文字。中央・左・上・右・下の順 */
private val kanaKeys = listOf(
    "あいうえお", "かきくけこ", "さしすせそ", "たちつてと", "なにぬねの", "はひふへほ", "まみむめも", "や「ゆ」よ", "らりるれろ", "わをんー〜",
    "、。？！…",
)
private val directions = listOf(0 to 0, -1 to 0, 0 to -1, 1 to 0, 0 to 1)

/** 「゛゜小」を押すたびに替わる順 */
private val modified = listOf("かが", "てで", "はばぱ", "へべぺ", "よょ")

/** 表示しているキーボードをタッチして、入力欄の文字列を確かめる。 */
class KeyboardTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val device = UiDevice.getInstance(instrumentation)
    private lateinit var activity: Activity
    private lateinit var fields: Map<String, EditText>
    private val actions = CopyOnWriteArrayList<Int>()

    @Before
    fun open() {
        val service = "${instrumentation.targetContext.packageName}/.MinomoService"
        // 選択済みの IME を選択しても、instrumentation の開始で終了したプロセスには再接続しない
        device.executeShellCommand("ime reset")
        device.executeShellCommand("ime enable $service")
        device.executeShellCommand("ime set $service")
        // エミュレーターのハードウェアキーボードがあっても表示する
        device.executeShellCommand("settings put secure show_ime_with_hard_keyboard 1")
        val intent = Intent(instrumentation.targetContext, MainActivity::class.java)
        activity = instrumentation.startActivitySync(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        instrumentation.runOnMainSync {
            val column = LinearLayout(activity).apply {
                orientation = LinearLayout.VERTICAL
                fitsSystemWindows = true
            }
            fields = mapOf(
                "text" to InputType.TYPE_CLASS_TEXT,
                "lines" to (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE),
                "password" to (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD),
                "number" to InputType.TYPE_CLASS_NUMBER,
            ).mapValues { (name, type) ->
                EditText(activity).apply {
                    hint = name
                    inputType = type
                    imeOptions = EditorInfo.IME_ACTION_SEARCH
                    // 複数行の欄では、改行のキーも listener に渡る
                    if (name == "text") setOnEditorActionListener { _, action, _ -> actions.add(action) }
                    column.addView(this)
                }
            }
            activity.setContentView(column)
        }
        focus("text")
        // 前のテストで選んだ画面のままになっている
        if (device.hasObject(By.text("ABC"))) press("ABC")
    }

    @After
    fun close() {
        device.setOrientationNatural()
        device.unfreezeRotation()
        activity.finish()
    }

    @Test
    fun convertsWhileTyping() {
        kana("これはぺんです")
        expect("text", "これはペンです")
        press("確定")
        kana("。")
        expect("text", "これはペンです。")
    }

    @Test
    fun keepsLettersAsTyped() {
        type("kyouha")
        expect("text", "kyouha")
        device.wait(Until.findObject(By.text("今日は")), TIMEOUT).click()
        expect("text", "今日は")
        focusedText("")
        kana("これは")
        press("ABC")
        type("github")
        expect("text", "これは github")
        kana("、")
        kana("ぺん")
        expect("text", "これは github、ペン")
        press("ABC")
        type("a,")
        expect("text", "これは github、ペン a,")
        press("削除")
        press("削除")
        expect("text", "これは github、ペン")
    }

    @Test
    fun selectsCandidate() {
        kana("きかい")
        expect("text", "機械")
        device.wait(Until.findObject(By.text("機会")), TIMEOUT).click()
        expect("text", "機会")
        // 候補が消えていれば、確定している
        assertTrue(device.wait(Until.gone(By.desc("候補の一覧")), TIMEOUT))
        focusedText("")
        kana("きかい")
        press("スペース")
        assertTrue(device.wait(Until.hasObject(By.text("機械").selected(true)), TIMEOUT))
        press("確定")
        expect("text", "機械")
    }

    @Test
    fun opensCandidateList() {
        kana("きかい")
        expect("text", "機械")
        press("候補の一覧")
        device.wait(Until.findObject(By.desc("候補の一覧を閉じる")), TIMEOUT).click()
        // 変換をやめているので、続けて打っても確定しない
        kana("が")
        expect("text", "機会が")
        press("候補の一覧")
        // すべての候補に置き換わるのを待つ
        assertTrue(device.wait(Until.hasObject(By.text("機会が").selected(true)), TIMEOUT))
        device.wait(Until.findObject(By.text("機械が")), TIMEOUT).click()
        expect("text", "機械が")
        assertTrue(device.wait(Until.gone(By.desc("候補の一覧を閉じる")), TIMEOUT))
        press("か")
    }

    @Test
    fun flicks() {
        type("kyou")
        flick("w", 0, -1)
        flick(".", 0, -1)
        expect("text", "kyou2?")
        press("確定")
        focusedText("")
        press("かな")
        flick("か", -1, 0)
        flick("や", 0, 1)
        press("゛゜小")
        flick("あ", 0, -1)
        expect("text", "今日")
        // かなのまま渡すので、英単語 (`make`) にならない
        press("は")
        press("ま")
        flick("か", 1, 0)
        press("゛゜小")
        expect("text", "今日は曲げ")
    }

    @Test
    fun flicksKanaModifierRight() {
        press("かな")
        flick("は", 0, 1)
        flick("゛゜小", 1, 0)
        flick("あ", -1, 0)
        expect("text", "ポイ")
        press("確定")
        focusedText("")
        // 濁音からも半濁音にする
        flick("は", 0, 1)
        press("゛゜小")
        flick("゛゜小", 1, 0)
        flick("あ", -1, 0)
        expect("text", "ポイ")
        press("確定")
        focusedText("")
        // 指を離す前に次のキーに触れても、順序は変わらない
        press("か")
        overlap(listOf(key("゛゜小"), key("か")))
        expect("text", "画家")
    }

    @Test
    fun switchesPanels() {
        press("かな")
        press("?#")
        type("(")
        press("ABC")
        press("かな")
        press("123")
        type("3")
        press("かな")
        press("ABC")
        type("a")
        press("確定")
        expect("text", "(3a")
        // 最後に選んだ画面を、次の入力欄でも表示する
        press("かな")
        focus("password")
        type("a")
        focus("lines")
        press("あ")
        press("ABC")
    }

    /** 画面を切り替えるキーと同じ位置を押すと、元の画面に戻る */
    @Test
    fun returnsToPreviousPanel() {
        for ((from, back) in listOf("かな" to "ABC", "?#" to "ABC", "123" to "かな")) {
            // 123 はかなの画面にある
            if (from == "123") press("かな")
            val point = key(from)
            tap(point)
            waitUntil { has(back) && !has(from) }
            tap(point)
            waitUntil { has(from) }
            if (from == "123") press("ABC")
        }
    }

    @Test
    fun flicksPunctuation() {
        focus("password")
        flick(",", 0, -1)
        flick(".", 0, -1)
        press("?#")
        flick(",", 0, -1)
        flick(".", 0, -1)
        expect("password", "!?!?")
    }

    /** 記号の画面の 2・3 行目は、英字の画面の上フリックと同じ記号を同じ位置に置く */
    @Test
    fun placesSymbolsAtFlickPositions() {
        focus("password")
        val letters = "qwertyuiopasdfghjkl-zxcvbnm"
        val symbols = "%`[]{}<>|^@#_()/\\~&$*;:\"'=+"
        val points = letters.map { key(it.toString()) }
        for (letter in letters) flick(letter.toString(), 0, -1)
        expect("password", "1234567890" + symbols.drop(10))
        focusedText("")
        press("?#")
        assertEquals(points, symbols.map { key(it.toString()) })
        for (symbol in symbols) press(symbol.toString())
        expect("password", symbols)
        for (symbol in symbols.take(10)) flick(symbol.toString(), 0, -1)
        expect("password", symbols + "1234567890")
    }

    @Test
    fun opensNumbersFromSymbols() {
        focus("password")
        press("?#")
        press("123")
        type("3")
        press("?#")
        press("%")
        expect("password", "3%")
    }

    @Test
    fun enterKeyIsWide() {
        val width = device.findObject(By.pkg(activity.packageName).desc("確定")).visibleBounds.width()
        assertTrue(width in (device.displayWidth * 0.17).toInt()..(device.displayWidth * 0.19).toInt())
    }

    @Test
    fun flicksBackslash() {
        focus("password")
        flick("j", 0, -1)
        press("?#")
        press("\\")
        expect("password", "\\\\")
    }

    @Test
    fun locksShift() {
        focus("password")
        press("Shift")
        press("A")
        press("b")
        // key() は探すのに時間がかかるので、位置を先に求める
        val shift = key("Shift")
        tap(shift)
        tap(shift)
        press("C")
        press("D")
        press("Shift")
        press("e")
        expect("password", "AbCDe")
    }

    @Test
    fun pastesClipboard() {
        val clipboard = activity.getSystemService(ClipboardManager::class.java)
        instrumentation.runOnMainSync { clipboard.setPrimaryClip(ClipData.newPlainText("", "貼り 付け")) }
        assertTrue(device.wait(Until.hasObject(By.text("貼り 付け")), TIMEOUT))
        press("貼り付け")
        expect("text", "貼り 付け")
        // 貼り付けた内容は、履歴にだけ残す
        waitUntil { !has("貼り付け") && has("クリップボードの履歴") }
        focus("lines")
        focus("text")
        assertFalse(has("貼り付け"))
        press("クリップボードの履歴")
        waitUntil { has("すべて消す") }
        press("貼り 付け")
        expect("text", "貼り 付け貼り 付け")
        // 同じ内容でも、コピーし直せば表示する
        copy(ClipData.newPlainText("", "貼り 付け"))
        waitUntil { has("貼り付け") }
        kana("きょう")
        assertTrue(device.wait(Until.gone(By.desc("貼り付け")), TIMEOUT))
    }

    /** 最新のコピーは、文字を入力するまで表示する。入力した後は、履歴にだけ残す */
    @Test
    fun hidesLatestAfterTyping() {
        clearHistory()
        copy(ClipData.newPlainText("", "コピーした内容"))
        waitUntil { has("貼り付け") }
        type("a")
        waitUntil { !has("貼り付け") }
        press("確定")
        waitUntil { has("クリップボードの履歴") }
        assertFalse(has("貼り付け"))
        focus("lines")
        focus("text")
        assertFalse(has("貼り付け"))
        press("クリップボードの履歴")
        waitUntil { has("コピーした内容") }
    }

    @Test
    fun removesLatestFromHistory() {
        clearHistory()
        for (text in listOf("前の内容", "最新の内容")) copy(ClipData.newPlainText("", text))
        waitUntil { has("貼り付け") }
        press("クリップボードの履歴")
        waitUntil { has("すべて消す") }
        device.findObjects(By.desc("履歴から消す"))[0].click()
        waitUntil { !has("最新の内容") }
        press("クリップボードの履歴を閉じる")
        waitUntil { has("クリップボードの履歴") }
        assertFalse(has("貼り付け"))
        focus("lines")
        assertFalse(has("貼り付け"))
    }

    @Test
    fun pastesFromHistory() {
        clearHistory()
        for (text in listOf("一つ目", "二つ目", "一つ目", "三つ目")) copy(ClipData.newPlainText("", text))
        press("かな")
        // 閉じるボタンは、開くボタンと同じ位置にある
        val button = key("クリップボードの履歴")
        tap(button)
        assertEquals(button, key("クリップボードの履歴を閉じる"))
        assertEquals(listOf("三つ目", "一つ目", "二つ目"), texts("一つ目", "二つ目", "三つ目"))
        press("二つ目")
        expect("text", "二つ目")
        waitUntil { has("゛゜小") }
        tap(button)
        waitUntil { has("すべて消す") }
        tap(button)
        waitUntil { has("゛゜小") }
        tap(button)
        waitUntil { has("すべて消す") }
        device.findObjects(By.desc("履歴から消す"))[1].click()
        waitUntil { !has("一つ目") }
        assertEquals(listOf("三つ目", "二つ目"), texts("一つ目", "二つ目", "三つ目"))
        press("すべて消す")
        waitUntil { has("゛゜小") && !has("クリップボードの履歴") }
    }

    @Test
    fun hidesHistoryInPassword() {
        clearHistory()
        copy(ClipData.newPlainText("", "秘密でない"))
        waitUntil { has("クリップボードの履歴") }
        focus("password")
        assertFalse(has("クリップボードの履歴"))
        focus("text")
        press("クリップボードの履歴")
        focus("password")
        assertFalse(has("すべて消す"))
        type("a")
        expect("password", "a")
    }

    @Test
    fun keepsSensitiveClipOutOfHistory() {
        clearHistory()
        copy(ClipData.newPlainText("", "合言葉").apply {
            description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
        })
        assertTrue(device.wait(Until.hasObject(By.text("••••••")), TIMEOUT))
        assertFalse(has("クリップボードの履歴"))
        press("貼り付け")
        expect("text", "合言葉")
        waitUntil { !has("貼り付け") }
    }

    @Test
    fun pastesImage() {
        clearHistory()
        val received = CopyOnWriteArrayList<Uri>()
        instrumentation.runOnMainSync {
            fields.getValue("text").setOnReceiveContentListener(arrayOf("image/png")) { _, payload ->
                received.add(payload.clip.getItemAt(0).uri)
                null
            }
        }
        focus("lines")
        focus("text")
        val source = insertImage()
        val resolver = activity.contentResolver
        copy(ClipData.newUri(resolver, "", source))
        waitUntil { has("画像を貼り付け") }
        // 元の画像が読めなくなっても貼り付ける
        resolver.delete(source, null, null)
        press("画像を貼り付け")
        waitUntil { received.size == 1 }
        copy(ClipData.newPlainText("", "後の内容"))
        press("クリップボードの履歴")
        press("画像")
        waitUntil { received.size == 2 }
        assertEquals("image/png", resolver.getType(received[1]))
        val image = resolver.openInputStream(received[1]).use(BitmapFactory::decodeStream)
        assertEquals(listOf(1200, 800, Color.RED), listOf(image.width, image.height, image.getPixel(0, 0)))

        val copies = activity.cacheDir.resolve("clips")
        assertEquals(1, copies.list()!!.size)
        press("クリップボードの履歴")
        press("すべて消す")
        waitUntil { copies.list()!!.isEmpty() }
    }

    @Test
    fun hidesImageAfterTypingWhileCopying() {
        clearHistory()
        val source = insertImage()
        val resume = suspendImageCopy()
        copy(ClipData.newUri(activity.contentResolver, "", source))
        type("a")
        press("確定")
        resume()
        waitUntil { has("クリップボードの履歴") }
        assertEquals(1, Clips.history.size)
        assertEquals(null, Clips.latest)
        activity.contentResolver.delete(source, null, null)
    }

    @Test
    fun clearsImageWhileCopying() {
        clearHistory()
        val source = insertImage()
        copy(ClipData.newPlainText("", "前の内容"))
        press("クリップボードの履歴")
        val resume = suspendImageCopy()
        copy(ClipData.newUri(activity.contentResolver, "", source))
        press("すべて消す")
        resume()
        assertEquals(emptyList<Clip>(), Clips.history)
        assertEquals(null, Clips.latest)
        val copies = activity.cacheDir.resolve("clips")
        waitUntil { copies.list().orEmpty().isEmpty() }
        activity.contentResolver.delete(source, null, null)
    }

    /** 画像を写す作業を止める。返す関数は、写し終わって、メインスレッドが受け取るまで待つ */
    private fun suspendImageCopy(): () -> Unit {
        val latch = CountDownLatch(1)
        Clips.loader.execute(latch::await)
        return {
            latch.countDown()
            Clips.loader.submit {}.get()
            instrumentation.runOnMainSync {}
        }
    }

    @Test
    fun disablesImageInTextOnlyField() {
        clearHistory()
        val source = insertImage()
        copy(ClipData.newUri(activity.contentResolver, "", source))
        val label = By.text("この欄には貼り付けできません").enabled(false)
        assertTrue(device.wait(Until.hasObject(label), TIMEOUT))
        press("クリップボードの履歴")
        // 開くと、最新の貼り付けにある同じ文字列が消える
        waitUntil { has("すべて消す") }
        assertTrue(device.wait(Until.hasObject(label), TIMEOUT))
        press("この欄には貼り付けできません")
        // 押しても一覧を閉じない
        SystemClock.sleep(500)
        assertTrue(has("すべて消す"))
        expect("text", "")
        activity.contentResolver.delete(source, null, null)
    }

    @Test
    fun movesCursor() {
        kana("きょう")
        expect("text", "今日")
        press("左")
        kana("の")
        expect("text", "今の日")
        press("右")
        press("右")
        // 端では、隣の入力欄に移らない
        press("右")
        kana("は")
        expect("text", "今の日は")
    }

    @Test
    fun keepsLettersInsideEnglishWord() {
        focusedText("fixs")
        press("左")
        type("e")
        expect("text", "fixes")
        press("右")
        kana("を")
        expect("text", "fixes を")
    }

    /** 絵文字の途中で切った左文脈や、アプリの壊れた文字列を渡しても、変換する */
    @Test
    fun convertsAfterUnpairedSurrogate() {
        for (left in listOf("\uDE00", "\uD83D", "😀".repeat(200) + "→")) {
            focusedText(left)
            kana("きかい")
            expect("text", left + "機械")
            press("確定")
        }
    }

    @Test
    fun insertsSpaceAfterLetters() {
        type("kyou")
        expect("text", "kyou")
        press("スペース")
        type("Andr")
        expect("text", "kyou Andr")
    }

    @Test
    fun deletes() {
        kana("きょう")
        expect("text", "今日")
        press("確定")
        kana("か")
        press("削除")
        expect("text", "今日")
        press("削除")
        expect("text", "今")
        val key = key("削除")
        focusedText("abcdefghijklmnop")
        touch(MotionEvent.ACTION_DOWN, key)
        SystemClock.sleep(1500)
        touch(MotionEvent.ACTION_UP, key)
        expect("text", "")
    }

    @Test
    fun enterRunsActionOrBreaksLine() {
        type("a")
        press("確定")
        assertTrue(actions.isEmpty())
        press("確定")
        waitUntil { actions == listOf(EditorInfo.IME_ACTION_SEARCH) }
        focus("lines")
        press("確定")
        expect("lines", "\n")
    }

    @Test
    fun keepsTextWhenFieldOrCursorChanges() {
        kana("きょう")
        expect("text", "今日")
        focus("lines")
        kana("あした")
        expect("text", "今日")
        expect("lines", "明日")
        instrumentation.runOnMainSync { fields.getValue("lines").setSelection(0) }
        instrumentation.waitForIdleSync()
        SystemClock.sleep(500)
        kana("ねこ")
        expect("lines", "猫明日")
    }

    @Test
    fun passesKeysInPassword() {
        focus("password")
        type("kA")
        press("?#")
        flick("%", 0, -1)
        press("スペース")
        press("削除")
        expect("password", "kA1")
        val key = key("削除")
        focusedText("abcdefghijklmnop")
        touch(MotionEvent.ACTION_DOWN, key)
        SystemClock.sleep(1500)
        touch(MotionEvent.ACTION_UP, key)
        expect("password", "")
        focus("number")
        type("12")
        expect("number", "12")
    }

    @Test
    fun survivesRotation() {
        kana("きょう")
        expect("text", "今日")
        // MainActivity は回転で作り直されるので、元の画面を表示する
        device.setOrientationLeft()
        assertTrue(device.wait(Until.hasObject(By.res(activity.packageName, "trial")), TIMEOUT))
        device.findObject(By.res(activity.packageName, "trial")).click()
        SystemClock.sleep(1500)
        kana("これはぺんです")
        assertTrue(device.wait(Until.hasObject(By.text("これはペンです")), TIMEOUT))
    }

    /** 2 本の指が重なる、推論より速い打鍵 */
    @Test
    fun keepsFastKeys() {
        for ((text, expected) in listOf("watasihakyouhaasagohan" to "watasihakyouhaasagohan", "かたなやかさ" to "刀や傘")) {
            val keys = text.map { key(it.toString()) }
            repeat(3) {
                for (pair in keys.chunked(2)) overlap(pair)
                expect("text", expected)
                press("確定")
                focusedText("")
            }
            if (has("かな")) press("かな")
        }
    }

    /** アプリが、Enter で入力欄を空にする */
    @Test
    fun worksInWebView() {
        lateinit var web: WebView
        instrumentation.runOnMainSync {
            web = WebView(activity)
            web.settings.javaScriptEnabled = true
            activity.setContentView(web)
            val script = "if (event.key == 'Enter' && !event.isComposing) { document.title += value + '/'; value = '' }"
            val body = "<title>/</title><br><br><br><br><br><input style='width: 100%; font-size: 40px' onkeydown=\"$script\">"
            web.loadDataWithBaseURL(null, body, "text/html", "utf-8", null)
        }
        device.wait(Until.findObject(By.clazz(EditText::class.java)), TIMEOUT).click()
        assertTrue(device.wait(Until.hasObject(By.desc("スペース")), TIMEOUT))
        SystemClock.sleep(500)
        fun waitScript(script: String, expected: String) {
            var actual = ""
            val end = SystemClock.uptimeMillis() + TIMEOUT
            while (actual != "\"$expected\"" && SystemClock.uptimeMillis() < end) {
                instrumentation.runOnMainSync { web.evaluateJavascript(script) { actual = it } }
                SystemClock.sleep(50)
            }
            assertEquals("\"$expected\"", actual)
        }
        val value = "document.querySelector('input').value"
        kana("これはぺんです")
        waitScript(value, "これはペンです")
        press("削除")
        waitScript(value, "これはペンで")
        press("確定")
        press("確定")
        waitScript("document.title", "/これはペンで/")
        waitScript(value, "")
        kana("きかい")
        waitScript(value, "機械")
        press("スペース")
        device.wait(Until.findObject(By.text("機会")), TIMEOUT).click()
        waitScript(value, "機会")
        press("左")
        kana("の")
        waitScript(value, "機の会")
    }

    /** 応答時間を logcat に出す。`adb logcat -s KeyboardTest` */
    @Test
    fun measuresLatency() {
        val changes = CopyOnWriteArrayList<Long>()
        fields.getValue("text").addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence, start: Int, count: Int, after: Int) = Unit

            override fun onTextChanged(s: CharSequence, start: Int, before: Int, count: Int) {
                changes.add(SystemClock.uptimeMillis())
            }

            override fun afterTextChanged(s: Editable) = Unit
        })
        val shown = mutableListOf<Long>()
        val converted = mutableListOf<Long>()
        for ((panel, line) in listOf("ABC" to "githubactions", "かな" to "かたなやかさ", "かな" to "あなたはまた")) {
            if (has(panel)) press(panel)
            for (key in line.map { key(it.toString()) }) {
                changes.clear()
                val start = SystemClock.uptimeMillis()
                tap(key)
                SystemClock.sleep(700)
                shown.add(changes.first() - start)
                converted.add(changes.last() - start)
            }
            press("確定")
            SystemClock.sleep(500)
        }
        for ((name, times) in listOf("shown" to shown, "converted" to converted)) {
            val sorted = times.sorted()
            val p95 = sorted[(sorted.size * 95 / 100).coerceAtMost(sorted.lastIndex)]
            android.util.Log.i("KeyboardTest", "$name: n=${times.size} mean=${times.average()} p95=$p95 max=${sorted.last()}")
        }
    }

    /** 前のテストの履歴と、クリップボードを消す */
    private fun clearHistory() {
        instrumentation.runOnMainSync {
            activity.getSystemService(ClipboardManager::class.java).clearPrimaryClip()
            Clips.clear()
        }
        waitUntil { !has("貼り付け") && !has("クリップボードの履歴") }
    }

    private fun copy(clip: ClipData) {
        instrumentation.runOnMainSync { activity.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip) }
        SystemClock.sleep(300)
    }

    /** [names] のうち、クリップボードの履歴に表示しているものを、上から順に返す */
    private fun texts(vararg names: String): List<String> {
        val views = names.flatMap { device.findObjects(By.pkg(activity.packageName).clazz("android.widget.TextView").text(it)) }
        return views.sortedBy { it.visibleBounds.top }.map { it.text }
    }

    private fun insertImage(): Uri {
        val resolver = activity.contentResolver
        val values = ContentValues().apply { put(MediaStore.MediaColumns.MIME_TYPE, "image/png") }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)!!
        val bitmap = Bitmap.createBitmap(1200, 800, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.RED) }
        resolver.openOutputStream(uri)!!.use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return uri
    }

    private fun focus(name: String) {
        val field = fields.getValue(name)
        device.wait(Until.findObject(By.hint(name)), TIMEOUT).click()
        waitUntil { field.isFocused }
        assertTrue(device.wait(Until.hasObject(By.desc("スペース")), TIMEOUT))
        SystemClock.sleep(500)
    }

    private fun focusedText(text: String) {
        instrumentation.runOnMainSync {
            val field = activity.currentFocus as EditText
            field.setText(text)
            field.setSelection(text.length)
        }
        SystemClock.sleep(300)
    }

    /** 大文字の前には Shift を押す */
    private fun type(text: String) {
        for (c in text) {
            if (c.isUpperCase()) press("Shift")
            tap(key(c.toString()))
        }
    }

    /** かなの画面を表示して、フリックで打つ */
    private fun kana(text: String) {
        if (has("かな")) press("かな")
        for (c in text) {
            // 濁音・半濁音・小書きのかなは、清音の後の「゛゜小」で打つ
            val presses = modified.firstNotNullOfOrNull { cycle -> cycle.indexOf(c).takeIf { it > 0 }?.let { cycle[0] to it } }
            val (base, count) = presses ?: (c to 0)
            val key = kanaKeys.first { base in it }
            val (x, y) = directions[key.indexOf(base)]
            flick(if (key[0] == '、') "、。？！" else key[0].toString(), x, y)
            repeat(count) { press("゛゜小") }
        }
    }

    private fun press(name: String) = tap(key(name))

    private fun has(name: String): Boolean {
        val packageName = activity.packageName
        return device.hasObject(By.pkg(packageName).desc(name)) || device.hasObject(By.pkg(packageName).text(name))
    }

    private fun key(name: String): Pair<Float, Float> {
        val packageName = activity.packageName
        val selectors = listOf(By.pkg(packageName).desc(name), By.pkg(packageName).text(name))
        waitUntil { selectors.any { device.hasObject(it) } }
        // 入力欄に同じ文字があっても、画面の下にあるキーを選ぶ
        val center = selectors.flatMap { device.findObjects(it) }.maxBy { it.visibleCenter.y }.visibleCenter
        return center.x.toFloat() to center.y.toFloat()
    }

    private fun tap(point: Pair<Float, Float>) {
        touch(MotionEvent.ACTION_DOWN, point)
        touch(MotionEvent.ACTION_UP, point)
    }

    private fun flick(name: String, x: Int, y: Int) {
        val from = key(name)
        val distance = 40 * activity.resources.displayMetrics.density
        val to = from.first + x * distance to from.second + y * distance
        touch(MotionEvent.ACTION_DOWN, from)
        touch(MotionEvent.ACTION_MOVE, to)
        touch(MotionEvent.ACTION_UP, to)
    }

    private fun overlap(points: List<Pair<Float, Float>>) {
        if (points.size == 1 || points[0] == points[1]) return points.forEach(::tap)
        val second = 1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT
        touch(MotionEvent.ACTION_DOWN, points[0])
        touch(MotionEvent.ACTION_POINTER_DOWN or second, *points.toTypedArray())
        touch(MotionEvent.ACTION_POINTER_UP, *points.toTypedArray())
        touchPointer(1, MotionEvent.ACTION_UP, points[1])
    }

    private var downTime = 0L

    private fun touch(action: Int, vararg points: Pair<Float, Float>) = inject(action, points.toList(), 0)

    private fun touchPointer(id: Int, action: Int, point: Pair<Float, Float>) = inject(action, listOf(point), id)

    private fun inject(action: Int, points: List<Pair<Float, Float>>, firstId: Int) {
        val now = SystemClock.uptimeMillis()
        if (action == MotionEvent.ACTION_DOWN) downTime = now
        val properties = Array(points.size) {
            MotionEvent.PointerProperties().apply {
                id = firstId + it
                toolType = MotionEvent.TOOL_TYPE_FINGER
            }
        }
        val coords = Array(points.size) {
            MotionEvent.PointerCoords().apply {
                x = points[it].first
                y = points[it].second
                pressure = 1f
                size = 1f
            }
        }
        val event = MotionEvent.obtain(
            downTime, now, action, points.size, properties, coords, 0, 0, 1f, 1f, 0, 0,
            InputDevice.SOURCE_TOUCHSCREEN, 0,
        )
        assertTrue(instrumentation.uiAutomation.injectInputEvent(event, true))
    }

    private fun expect(name: String, text: String) {
        val field = fields.getValue(name)
        val end = SystemClock.uptimeMillis() + TIMEOUT
        while (field.text.toString() != text && SystemClock.uptimeMillis() < end) SystemClock.sleep(20)
        assertEquals(text, field.text.toString())
    }

    private fun waitUntil(condition: () -> Boolean) {
        val end = SystemClock.uptimeMillis() + TIMEOUT
        while (!condition()) {
            assertTrue(SystemClock.uptimeMillis() < end)
            SystemClock.sleep(20)
        }
    }
}
