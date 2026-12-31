package org.dictbund.dictbund

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.concurrent.thread

/**
 * Notices text being copied in other apps.
 *
 * Since version 10, Android tells an app of a new clipboard only while it has
 * the focus. For one that listens anyway it writes a refusal to the system
 * log, so that line is the sign. It takes a permission that only adb grants.
 */
class CopyWatcher(
    private val service: AccessibilityService,
    private val onCopy: () -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private val clipboard = service.getSystemService(ClipboardManager::class.java)

    /** Without a listener there would be nothing to refuse. */
    private val listener = ClipboardManager.OnPrimaryClipChangedListener {}

    /** One copy can write several lines. */
    private val report = Runnable { onCopy() }

    @Volatile
    private var logcat: Process? = null

    @Volatile
    private var watching = false
    private var lastCopy = 0L

    /**
     * Since version 13, Android asks before the log is read, but only while
     * DictBund is in front. Otherwise it refuses without a word.
     */
    @Volatile
    private var couldAsk = true

    @Volatile
    private var again = false

    @Volatile
    private var openedAt = 0L
    private val ask = Runnable { askAgain() }

    /** Until when refusals are only an echo of the reading itself. */
    @Volatile
    private var quietUntil = 0L

    fun start() {
        if (watching) return
        watching = true
        clipboard.addPrimaryClipChangedListener(listener)
        thread(name = "dictbund-copies", isDaemon = true) {
            while (watching) {
                readLog()
                if (watching && !again) SystemClock.sleep(RETRY_MS)
                again = false
            }
        }
    }

    /** Opens the log anew, now that DictBund is in front, if it was refused. */
    fun askAgain() {
        main.removeCallbacks(ask)
        if (!watching || couldAsk || MainActivity.onScreen == null) return
        val wait = openedAt + REFUSED_MS - SystemClock.elapsedRealtime()
        if (wait > 0) {
            main.postDelayed(ask, wait)
            return
        }
        again = true
        logcat?.destroy()
    }

    fun stop() {
        if (!watching) return
        watching = false
        clipboard.removePrimaryClipChangedListener(listener)
        main.removeCallbacks(report)
        main.removeCallbacks(ask)
        logcat?.destroy()
    }

    /** Returns once the log ends or [stop] is called. */
    private fun readLog() {
        couldAsk = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            MainActivity.onScreen != null
        openedAt = SystemClock.elapsedRealtime()
        val now = SimpleDateFormat("MM-dd HH:mm:ss.SSS", Locale.US).format(Date())
        try {
            val process = ProcessBuilder(
                "logcat", "-v", "raw", "-T", now, "ClipboardService:E", "*:S",
            ).redirectErrorStream(true).start()
            logcat = process
            if (!watching) process.destroy()
            process.inputStream.bufferedReader().forEachLine { line ->
                if (watching && REFUSAL in line && service.packageName in line &&
                    SystemClock.uptimeMillis() >= quietUntil
                ) {
                    main.removeCallbacks(report)
                    main.postDelayed(report, SETTLE_MS)
                }
            }
        } catch (e: IOException) {
            if (watching) Log.w(TAG, "the log could not be read", e)
        }
    }

    /**
     * Hands [then] the text that was just copied, or null if there is none.
     * Only the app with the focus may read it, so a window of one pixel takes
     * the focus for that moment.
     */
    fun read(then: (String?) -> Unit) {
        val windows = service.getSystemService(WindowManager::class.java)
        var done = false
        lateinit var view: View
        fun finish(focused: Boolean) {
            if (done) return
            done = true
            val text = if (focused) justCopied() else null
            quietUntil = SystemClock.uptimeMillis() + ECHO_MS
            main.removeCallbacks(report)
            try {
                windows.removeViewImmediate(view)
            } catch (e: RuntimeException) {
                Log.w(TAG, "the reading window was already gone", e)
            }
            then(text)
        }
        view = object : View(service) {
            override fun onWindowFocusChanged(hasFocus: Boolean) {
                super.onWindowFocusChanged(hasFocus)
                if (hasFocus) main.post { finish(true) }
            }
        }
        val params = WindowManager.LayoutParams(
            1,
            1,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            // Takes the focus, but neither touches nor the keyboard.
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            title = "DictBundClipboard"
        }
        try {
            windows.addView(view, params)
        } catch (e: RuntimeException) {
            Log.w(TAG, "the clipboard could not be read", e)
            then(null)
            return
        }
        main.postDelayed({ finish(false) }, FOCUS_LIMIT_MS)
    }

    /** The refusal also comes when nothing is new, so the time decides. */
    private fun justCopied(): String? {
        val clip = clipboard.primaryClip ?: return null
        val about = clip.description
        val time = about.timestamp
        if (time == lastCopy || System.currentTimeMillis() - time > FRESH_MS) return null
        lastCopy = time
        if (about.extras?.getBoolean(SENSITIVE) == true) return null
        if (!about.hasMimeType(ClipDescription.MIMETYPE_TEXT_PLAIN) &&
            !about.hasMimeType(ClipDescription.MIMETYPE_TEXT_HTML)
        ) {
            return null
        }
        return clip.getItemAt(0)?.text?.toString()
    }

    companion object {
        private const val TAG = "DictBundSelection"
        private const val REFUSAL = "Denying clipboard access"

        /** ClipDescription.EXTRA_IS_SENSITIVE, which needs Android 13. */
        private const val SENSITIVE = "android.content.extra.IS_SENSITIVE"
        private const val SETTLE_MS = 120L
        private const val FOCUS_LIMIT_MS = 1000L
        private const val FRESH_MS = 5000L
        private const val ECHO_MS = 700L
        private const val RETRY_MS = 5000L

        /** Android repeats a refusal for a minute without asking. */
        private const val REFUSED_MS = 62000L

        fun isAllowed(context: Context): Boolean =
            context.checkSelfPermission(Manifest.permission.READ_LOGS) ==
                PackageManager.PERMISSION_GRANTED
    }
}
