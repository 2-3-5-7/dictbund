package org.dictbund.dictbund

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.util.Patterns
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Notices text being selected in other apps and offers [LookupButton] to look
 * it up in the half-screen popup.
 *
 * The selected text stays in memory until the button goes away. It is never
 * stored or logged; the log only says which app reported how many characters.
 */
class SelectionLookupService : AccessibilityService() {
    private val main = Handler(Looper.getMainLooper())
    private var scanThread: HandlerThread? = null
    private var scanner: Handler? = null
    private var button: LookupButton? = null
    private var anchor: View? = null

    private var selected = ""
    private var selectedIn = ""

    /** A selection whose button already went away; a scan may find it again. */
    private var dismissed = ""

    private val timeout = Runnable { dismiss() }
    private val scan = Runnable { scanActiveWindow() }

    override fun onServiceConnected() {
        super.onServiceConnected()
        button = LookupButton(this, onTap = ::lookUp)
        showAnchor()
        scanThread = HandlerThread("dictbund-selection").also {
            it.start()
            scanner = Handler(it.looper)
        }
        Log.i(TAG, "connected")
    }

    /**
     * One transparent pixel that takes no touches. Xiaomi's system freezes an
     * app a few seconds after its last window is gone, even with no battery
     * limits set, and a frozen service hears of no selection.
     */
    private fun showAnchor() {
        if (anchor != null) return
        val view = View(this)
        val params = WindowManager.LayoutParams(
            1,
            1,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            title = "DictBundAnchor"
        }
        try {
            getSystemService(WindowManager::class.java).addView(view, params)
            anchor = view
        } catch (e: RuntimeException) {
            Log.w(TAG, "anchor could not be shown", e)
        }
    }

    private fun hideAnchor() {
        val view = anchor ?: return
        anchor = null
        try {
            getSystemService(WindowManager::class.java).removeViewImmediate(view)
        } catch (e: RuntimeException) {
            Log.w(TAG, "anchor was already gone", e)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val app = event.packageName?.toString().orEmpty()
        if (app == packageName) return
        when (event.eventType) {
            AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED ->
                onSelectionEvent(event, app)

            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ->
                if (selected.isNotEmpty() && app != selectedIn && !isStillInFront()) {
                    dismiss()
                }

            // The selection menu has just opened. Some apps, browsers above
            // all, do not say in an event what was selected.
            AccessibilityEvent.TYPE_VIEW_LONG_CLICKED,
            AccessibilityEvent.TYPE_WINDOWS_CHANGED,
            -> scheduleScan()
        }
    }

    private fun onSelectionEvent(event: AccessibilityEvent, app: String) {
        if (event.isPassword) return
        val start = minOf(event.fromIndex, event.toIndex)
        val end = maxOf(event.fromIndex, event.toIndex)
        if (start >= 0 && start == end) {
            // Only a cursor: nothing is selected any more.
            if (app == selectedIn) dismiss()
            dismissed = ""
            return
        }
        val source = event.source
        val text = cut(event.text.firstOrNull(), start, end, source)
            ?: source?.let(::selectionOf)
        if (text == null) {
            Log.i(TAG, "$app: selection event without text")
            scheduleScan()
        } else {
            offer(text, app, "event")
        }
    }

    private fun isStillInFront(): Boolean =
        rootInActiveWindow?.packageName?.toString() == selectedIn

    private fun scheduleScan() {
        val handler = scanner ?: return
        handler.removeCallbacks(scan)
        handler.postDelayed(scan, SCAN_DELAY_MS)
    }

    /** Runs on the scan thread: asking other apps for nodes can be slow. */
    private fun scanActiveWindow() {
        val root = rootInActiveWindow ?: return
        val app = root.packageName?.toString().orEmpty()
        if (app == packageName) return
        val text = findSelection(root)
        main.post {
            when {
                // Nothing selected now, so the same word may be offered again.
                text == null -> dismissed = ""
                text != selected && text != dismissed -> offer(text, app, "scan")
            }
        }
    }

    private fun findSelection(root: AccessibilityNodeInfo): String? {
        root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
            ?.let(::selectionOf)
            ?.let { return it }
        val deadline = SystemClock.uptimeMillis() + SCAN_LIMIT_MS
        val queue = ArrayDeque(listOf(root))
        var seen = 0
        while (queue.isNotEmpty() && seen < SCAN_LIMIT_NODES) {
            if (SystemClock.uptimeMillis() > deadline) return null
            val node = queue.removeFirst()
            seen++
            selectionOf(node)?.let { return it }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let(queue::addLast)
            }
        }
        return null
    }

    private fun selectionOf(node: AccessibilityNodeInfo): String? {
        if (node.isPassword) return null
        val a = node.textSelectionStart
        val b = node.textSelectionEnd
        return cut(node.text, minOf(a, b), maxOf(a, b), node)
    }

    private fun cut(
        text: CharSequence?,
        start: Int,
        end: Int,
        node: AccessibilityNodeInfo?,
    ): String? {
        if (text == null || start < 0 || end <= start || end > text.length) return null
        val part = text.subSequence(start, end)
        if (OBJECT !in part) return part.toString()
        // Firefox puts one placeholder for each link in a paragraph. The words
        // are in the child nodes that have no text of their own, in order.
        val objects = (0 until (node?.childCount ?: 0))
            .mapNotNull { node?.getChild(it) }
            .filter { it.text.isNullOrEmpty() }
        val known = objects.size == text.count { it == OBJECT }
        var next = text.subSequence(0, start).count { it == OBJECT }
        return buildString {
            for (c in part) {
                when {
                    c != OBJECT -> append(c)
                    known -> append(wordsOf(objects[next++]))
                    else -> append(' ')
                }
            }
        }
    }

    private fun wordsOf(node: AccessibilityNodeInfo): String =
        node.contentDescription?.toString()
            ?: node.text?.toString()?.takeIf { it.isNotEmpty() }
            ?: (0 until node.childCount)
                .mapNotNull { node.getChild(it) }
                .joinToString("", transform = ::wordsOf)

    /** Tapping a browser's address bar selects the whole address. */
    private fun isAddress(text: String): Boolean =
        text.none(Char::isWhitespace) &&
            ("://" in text || Patterns.WEB_URL.matcher(text).matches())

    private fun offer(raw: String, app: String, via: String) {
        val text = raw.replace(spaces, " ").trim()
        if (text.length > MAX_LENGTH || text.none(Char::isLetter) || isAddress(text)) {
            dismiss()
            return
        }
        Log.i(TAG, "$app: ${text.length} characters by $via")
        selected = text
        selectedIn = app
        dismissed = ""
        button?.show()
        main.removeCallbacks(timeout)
        main.postDelayed(timeout, SHOW_MS)
    }

    private fun dismiss() {
        main.removeCallbacks(timeout)
        if (selected.isNotEmpty()) dismissed = selected
        selected = ""
        selectedIn = ""
        button?.hide()
    }

    private fun lookUp() {
        val text = selected
        dismiss()
        if (text.isEmpty()) return
        val intent = Intent(this, PopupLookupActivity::class.java)
            .putExtra(BaseDictBundActivity.EXTRA_LOOKUP_TEXT, text)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(intent)
        } catch (e: RuntimeException) {
            Log.w(TAG, "popup could not be opened", e)
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        dismiss()
    }

    override fun onInterrupt() = dismiss()

    override fun onDestroy() {
        dismiss()
        scanner?.removeCallbacksAndMessages(null)
        scanner = null
        scanThread?.quitSafely()
        scanThread = null
        button = null
        hideAnchor()
        super.onDestroy()
    }

    private companion object {
        const val TAG = "DictBundSelection"
        const val SHOW_MS = 6000L
        const val SCAN_DELAY_MS = 250L
        const val SCAN_LIMIT_MS = 800L
        const val SCAN_LIMIT_NODES = 800
        const val MAX_LENGTH = 1000

        /** Stands for something that is not plain text. */
        const val OBJECT = '\uFFFC'
        val spaces = Regex("\\s+")
    }
}
