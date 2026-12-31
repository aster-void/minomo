package io.github.aster_void.minomo

import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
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

/** クリップボードの履歴。メインスレッドから呼ぶ。[history] だけは、[ClipProvider] が binder のスレッドからも読む。 */
object Clips {
    /** 新しい順 */
    @Volatile
    var history: List<Clip> = emptyList()
        private set

    var listener: (() -> Unit)? = null
    private val main = Handler(Looper.getMainLooper())

    /** 写しのファイルの操作は、すべてこのスレッドで行う */
    private val loader = Executors.newSingleThreadExecutor()
    private val expirer = Runnable(::expire)

    /** 履歴に入れたことのある、最新の [Clip.copiedAt]。履歴から消した内容を、同じクリップボードから入れ直さない */
    private var received = 0L

    /** 履歴はメモリにしか無いので、前のプロセスの写しはすべて不要になる */
    fun deleteOldFiles(context: Context) = loader.execute { directory(context).deleteRecursively() }

    /**
     * まだ受け取っていない [data] を履歴に入れ、最新の内容として表示するものを返す。
     *
     * 画像は写し終わってから履歴に入るので、それまでは null を返す。
     */
    fun receive(context: Context, data: ClipData?): Clip? {
        val item = data?.getItemAt(0) ?: return null
        val copiedAt = data.description.timestamp
        // パスワードマネージャーなどが付ける印。キーは API 33 の ClipDescription.EXTRA_IS_SENSITIVE で、それより前の端末でも使われる
        val isSensitive = data.description.extras?.getBoolean("android.content.extra.IS_SENSITIVE") == true
        val isNew = copiedAt != received && !isSensitive
        received = copiedAt
        val text = item.text
        if (!text.isNullOrEmpty()) {
            return Clip.Text(text, isSensitive, copiedAt).also { if (isNew) update(history + it) }
        }
        val uri = item.uri
        // file: の URI は、このアプリの権限で読むことになるので受け付けない
        if (isNew && uri?.scheme == ContentResolver.SCHEME_CONTENT) {
            loader.execute {
                val image = copy(context.applicationContext, uri, copiedAt) ?: return@execute
                main.post { update(history + image) }
            }
        }
        return history.find { it is Clip.Image && it.copiedAt == copiedAt }
    }

    fun remove(clip: Clip) = update(history - clip)

    fun clear() = update(emptyList())

    /** 端末のスリープ中は [expirer] が進まないので、履歴を表示する前にも呼ぶ */
    fun expire() = update(history)

    private fun update(clips: List<Clip>) {
        val now = System.currentTimeMillis()
        val old = history
        val next = clips.sortedByDescending { it.copiedAt }.distinctBy { it.key }
            .filter { now - it.copiedAt < LIFETIME }.take(MAX_COUNT)
        history = next
        for (clip in (old + clips).distinct() - next.toSet()) {
            if (clip is Clip.Image) loader.execute { clip.file.delete() }
        }
        main.removeCallbacks(expirer)
        next.lastOrNull()?.let { main.postDelayed(expirer, it.copiedAt + LIFETIME - now) }
        if (next != old) listener?.invoke()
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
        Clips.deleteOldFiles(context!!)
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
