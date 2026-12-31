package io.github.aster_void.minomo

import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.content.SharedPreferences
import android.database.MatrixCursor
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.math.max

private const val MAX_COUNT = 20
private const val LIFETIME = 60 * 60 * 1000L

/** 貼り付けたか、文字を入力したか、消した内容の [Clip.copiedAt] */
private const val DISMISSED_AT = "dismissed_at"

/** 画像の写し 1 件の上限 */
private const val MAX_IMAGE_BYTES = 16 shl 20

/** 縮小した画像の、長いほうの辺のおよその長さ (px) */
private const val THUMBNAIL_SIZE = 384

/** クリップボードの内容 */
sealed interface Clip {
    /** クリップボードに入った時刻 (`System.currentTimeMillis`) */
    val copiedAt: Long

    /** 等しければ、同じ内容とみなす */
    val key: Any

    class Text(val text: CharSequence, val isSensitive: Boolean, override val copiedAt: Long) : Clip {
        override val key = text.toString()
    }

    /** [file] は、このアプリのキャッシュにある写し */
    class Image(
        val file: File,
        val type: String,
        val thumbnail: Bitmap,
        override val key: ByteBuffer,
        override val copiedAt: Long,
    ) : Clip {
        fun uri(context: Context): Uri = Uri.parse("content://${context.packageName}.clips/${file.name}")
    }
}

/** クリップボードから受け取った内容。メインスレッドから呼ぶ。[history] だけは、[ClipProvider] が binder のスレッドからも読む。 */
object Clips {
    /** 新しい順 */
    @Volatile
    var history: List<Clip> = emptyList()
        private set

    /** 今のクリップボードの内容。貼り付けるか、文字を入力するか、消すと null になる。画像と、[Clip.Text.isSensitive] でない文字列は、[history] にもある */
    var latest: Clip? = null
        private set

    var listener: (() -> Unit)? = null
    private val main = Handler(Looper.getMainLooper())

    /** 写しのファイルの操作は、すべてこのスレッドで行う */
    private val loader = Executors.newSingleThreadExecutor()
    private val expirer = Runnable(::expire)

    private lateinit var preferences: SharedPreferences

    private var dismissedAt
        get() = preferences.getLong(DISMISSED_AT, 0)
        set(value) = preferences.edit().putLong(DISMISSED_AT, value).apply()

    /** 最後に受け取った [Clip.copiedAt]。表から消した内容を、同じクリップボードから受け取り直さない */
    private var received = 0L

    /** プロセスの起動時に、ほかの関数より前に呼ぶ */
    fun initialize(context: Context) {
        preferences = context.getSharedPreferences("clips", Context.MODE_PRIVATE)
        received = dismissedAt
        // 履歴はメモリにしか無いので、前のプロセスの写しはすべて不要になる
        loader.execute { directory(context).deleteRecursively() }
    }

    /** クリップボードの内容 [data] を、まだ受け取っていなければ [latest] と [history] に入れる。画像は、写し終わってから入れる。 */
    fun receive(context: Context, data: ClipData?) {
        if (data == null) {
            // OS は、ロック中の端末でも null を返す。ロックを解除した後に、同じ内容を受け取り直す
            received = dismissedAt
            return update(history, null)
        }
        val item = data.getItemAt(0)
        val copiedAt = data.description.timestamp
        if (copiedAt == received) return
        received = copiedAt
        // パスワードマネージャーなどが付ける印。キーは API 33 の ClipDescription.EXTRA_IS_SENSITIVE で、それより前の端末でも使われる
        val isSensitive = data.description.extras?.getBoolean("android.content.extra.IS_SENSITIVE") == true
        val text = item.text
        if (!text.isNullOrEmpty()) {
            val clip = Clip.Text(text, isSensitive, copiedAt)
            return update(if (isSensitive) history else history + clip, clip)
        }
        update(history, null)
        val uri = item.uri
        // file: の URI は、このアプリの権限で読むことになるので受け付けない
        if (!isSensitive && uri?.scheme == ContentResolver.SCHEME_CONTENT) {
            loader.execute {
                val image = copy(context.applicationContext, uri, copiedAt) ?: return@execute
                main.post { update(history + image, if (copiedAt == received) image else latest) }
            }
        }
    }

    /** [clip] を貼り付けた。履歴には残す */
    fun dismiss(clip: Clip) {
        if (clip.key == latest?.key) dismissLatest()
    }

    /** [latest] は、コピーした直後だけ表示する。文字を入力したら、履歴だけに残す */
    fun dismissLatest() {
        val latest = latest ?: return
        dismissedAt = latest.copiedAt
        update(history, null)
    }

    fun remove(clip: Clip) {
        dismiss(clip)
        update(history - clip, latest)
    }

    fun clear() {
        latest?.let { dismissedAt = it.copiedAt }
        update(emptyList(), null)
    }

    /** 端末のスリープ中は [expirer] が進まないので、履歴を表示する前にも呼ぶ */
    fun expire() = update(history, latest)

    private fun update(clips: List<Clip>, newLatest: Clip?) {
        val now = System.currentTimeMillis()
        val old = history
        val oldLatest = latest
        latest = newLatest?.takeIf { now - it.copiedAt < LIFETIME }
        val next = clips.sortedByDescending { it.copiedAt }.distinctBy { it.key }
            .filter { now - it.copiedAt < LIFETIME }.take(MAX_COUNT)
        history = next
        for (clip in (old + clips).distinct() - next.toSet()) {
            if (clip is Clip.Image) loader.execute { clip.file.delete() }
        }
        main.removeCallbacks(expirer)
        (next + listOfNotNull(latest)).minOfOrNull { it.copiedAt }?.let { main.postDelayed(expirer, it + LIFETIME - now) }
        if (next != old || latest != oldLatest) listener?.invoke()
    }

    /** クリップボードの URI の読み取り権限は、クリップボードの内容が変わると失効する。画像でないか、読めなければ null */
    private fun copy(context: Context, uri: Uri, copiedAt: Long): Clip.Image? {
        val file = File(directory(context).apply { mkdirs() }, UUID.randomUUID().toString())
        try {
            val type = context.contentResolver.getType(uri)
            if (type?.startsWith("image/") != true) return null
            val digest = MessageDigest.getInstance("SHA-256")
            context.contentResolver.openInputStream(uri)!!.use { input ->
                file.outputStream().use { output ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    var total = 0
                    while (true) {
                        val size = input.read(buffer)
                        if (size < 0) break
                        total += size
                        check(total <= MAX_IMAGE_BYTES)
                        digest.update(buffer, 0, size)
                        output.write(buffer, 0, size)
                    }
                }
            }
            val thumbnail = ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, info, _ ->
                decoder.setTargetSampleSize(max(1, max(info.size.width, info.size.height) / THUMBNAIL_SIZE))
            }
            return Clip.Image(file, type, thumbnail, ByteBuffer.wrap(digest.digest()), copiedAt)
        } catch (_: Exception) {
            // コピー元の ContentProvider は、任意の例外を投げる。例外の理由は URI を含むので、出力しない
            file.delete()
            return null
        }
    }

    private fun directory(context: Context) = File(context.cacheDir, "clips")
}

/** 履歴にある画像を、貼り付け先のアプリに渡す */
class ClipProvider : ContentProvider() {
    override fun onCreate(): Boolean {
        Clips.initialize(context!!)
        return true
    }

    private fun find(uri: Uri) =
        Clips.history.firstNotNullOfOrNull { clip -> (clip as? Clip.Image)?.takeIf { it.file.name == uri.lastPathSegment } }

    override fun getType(uri: Uri) = find(uri)?.type

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val image = find(uri) ?: throw FileNotFoundException()
        return ParcelFileDescriptor.open(image.file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(
        uri: Uri,
        projection: Array<String>?,
        selection: String?,
        selectionArgs: Array<String>?,
        sortOrder: String?,
    ): MatrixCursor? {
        val image = find(uri) ?: return null
        val values = mapOf(
            OpenableColumns.DISPLAY_NAME to "image.${image.type.substringAfter('/')}",
            OpenableColumns.SIZE to image.file.length(),
        )
        val columns = projection ?: values.keys.toTypedArray()
        return MatrixCursor(columns).apply { addRow(columns.map(values::get)) }
    }

    override fun insert(uri: Uri, values: ContentValues?) = throw UnsupportedOperationException()

    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<String>?) =
        throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<String>?) =
        throw UnsupportedOperationException()
}
