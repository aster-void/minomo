package io.github.aster_void.minomo

import android.content.ContentProvider
import android.content.ContentValues
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.FileNotFoundException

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
