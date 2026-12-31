package org.dictbund.dictbund

import android.content.Context
import android.util.Log
import java.io.File
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

/**
 * Keeps what [SelectionLookupService] did in a file, because the system's own
 * log is overwritten within minutes. Never pass it any text from the screen.
 *
 * There are at most two files of [MAX_BYTES]: a full one replaces the old one.
 */
class SelectionLog(private val context: Context) {
    fun add(message: String) {
        Log.i(TAG, message)
        val now = Date()
        writer.execute { write(now, message) }
    }

    private fun write(time: Date, message: String) {
        try {
            // Other apps cannot read this directory, but ADB can.
            val directory = context.getExternalFilesDir(null) ?: return
            val file = File(directory, "selection.log")
            if (file.length() > MAX_BYTES) {
                val old = File(directory, "selection.old.log")
                old.delete()
                if (!file.renameTo(old)) file.delete()
            }
            file.appendText("${stamp.format(time)} $message\n")
        } catch (e: IOException) {
            Log.w(TAG, "log could not be written", e)
        }
    }

    private companion object {
        const val TAG = "DictBundSelection"
        const val MAX_BYTES = 512 * 1024L

        /** One thread, so the lines stay in order and [stamp] is safe. */
        val writer = Executors.newSingleThreadExecutor()
        val stamp = SimpleDateFormat("MM-dd HH:mm:ss.SSS", Locale.ROOT)
    }
}
