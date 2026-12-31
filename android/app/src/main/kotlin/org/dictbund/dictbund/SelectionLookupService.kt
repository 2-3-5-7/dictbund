package org.dictbund.dictbund

import android.accessibilityservice.AccessibilityService
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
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
import android.view.accessibility.AccessibilityWindowInfo
import android.widget.Toast
import java.nio.charset.Charset

/**
 * Notices text being selected in other apps and offers [LookupButton] to look
 * it up in the half-screen popup. Can also look up text as it is copied.
 *
 * The selected text stays in memory until the button goes away. It is never
 * stored or logged; the log only says where and how many characters.
 */
class SelectionLookupService : AccessibilityService() {
    private val main = Handler(Looper.getMainLooper())
    private var workThread: HandlerThread? = null
    private var worker: Handler? = null
    private var button: LookupButton? = null
    private var anchor: View? = null
    private var copies: CopyWatcher? = null
    private val log by lazy { SelectionLog(applicationContext) }

    /** What the button is showing for. */
    private var offered: Offer? = null

    /** The last app whose selection was left alone because it is not chosen. */
    private var ignoredApp = ""

    /** The app that may be about to show its selection menu, and until when. */
    @Volatile
    private var waitingApp = ""
    private var waitUntil = 0L

    /**
     * A selection to look up. Without [text], the app does not tell what is
     * selected. [partial] means that there may be more than [text]. Either
     * way the selection menu has all of it.
     */
    private data class Offer(
        val app: String,
        val text: String?,
        val partial: Boolean = false,
    )

    /** Where [offered] is selected, if an event told: the node and its cursor. */
    private var selected: Pair<AccessibilityNodeInfo, Int>? = null

    private val timeout = Runnable { dismiss("time is up") }
    private val lookForMenu = Runnable { checkMenu() }

    override fun onCreate() {
        super.onCreate()
        stayInForeground()
    }

    /**
     * Xiaomi's system freezes background apps when another app starts, which
     * can hit this one before [showAnchor]. A foreground service is spared.
     * The app does not ask to post notifications, so from Android 13 on this
     * one is not shown.
     */
    private fun stayInForeground() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(
                CHANNEL,
                getString(R.string.selection_lookup_label),
                NotificationManager.IMPORTANCE_MIN,
            ),
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_book)
            .setContentTitle(getString(R.string.selection_lookup_label))
            .build()
        try {
            startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } catch (e: RuntimeException) {
            Log.w(TAG, "could not stay in the foreground", e)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        running = this
        button = LookupButton(this, onTap = ::lookUp)
        showAnchor()
        workThread = HandlerThread("dictbund-selection").also {
            it.start()
            worker = Handler(it.looper)
        }
        log.add("connected")
        copies = CopyWatcher(this, ::onCopy)
        watchCopies()
    }

    /** For a log that was refused while DictBund was in the background. */
    fun askForLog() {
        copies?.askAgain()
    }

    /** Follows the switch on the settings page. */
    fun watchCopies() {
        val on = SelectionLookupApps.isCopyOn(this) && CopyWatcher.isAllowed(this)
        if (on) copies?.start() else copies?.stop()
    }

    private fun onCopy() {
        val app = rootInActiveWindow?.packageName?.toString()
        if (app == null || !SelectionLookupApps.has(this, app)) {
            log.add("$app: copied, but not among the chosen apps")
            return
        }
        copies?.read { raw ->
            val text = raw?.let(::tidy)
            val refusal = if (text == null) "nothing new to read" else refusalOf(text)
            if (text == null || refusal != null) {
                log.add("$app: copied, not looked up: $refusal")
                return@read
            }
            log.add("$app: ${text.length} characters copied")
            dismiss("copied")
            stopWaiting()
            openResult(text)
        }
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
                if (offered != null && app != offered?.app && !isStillInFront()) {
                    dismiss("$app opened a window")
                }
        }
    }

    /**
     * Every offer starts here. Only this event tells that something has just
     * been selected: apps can keep an old selection for as long as they run.
     */
    private fun onSelectionEvent(event: AccessibilityEvent, app: String) {
        if (event.isPassword) return
        if (!SelectionLookupApps.has(this, app)) {
            // Told once per app, or scrolling would fill the log.
            if (app != ignoredApp) log.add("$app: not among the chosen apps")
            ignoredApp = app
            return
        }
        ignoredApp = ""
        stopWaiting()
        val start = minOf(event.fromIndex, event.toIndex)
        val end = maxOf(event.fromIndex, event.toIndex)
        if (start >= 0 && start == end) {
            // Only a cursor: nothing is selected any more.
            if (app == offered?.app) dismiss("only a cursor")
            return
        }
        val source = event.source
        if (source != null && isTouchedLink(source)) {
            log.add("$app: a touched link, not offered, ${describe(source)}")
            return
        }
        val text = cut(event.text.firstOrNull(), start, end, source)
            ?: source?.let(::selectionOf)
        if (text == null) {
            log.add("$app: selection event without text, ${describe(source)}")
            // What the button had, if any, is no longer what is selected.
            if (offered?.text != null) dismiss("selection changed")
            waitForMenu(app)
        } else {
            log.add("$app: selection event $start-$end, ${describe(source)}")
            offer(text, app, "event", mayGoOn(event, start, end, source))
            if (offered != null && source != null) selected = source to event.toIndex
        }
    }

    /**
     * Android marks a link in plain text as selected while a finger is on it,
     * even to scroll. Text that cannot be selected has no other selections.
     */
    private fun isTouchedLink(source: AccessibilityNodeInfo): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            source.className?.toString() == PLAIN_TEXT &&
            !source.isEditable && !source.isTextSelectable

    /**
     * Firefox reports only the paragraph, link or bold words in which the
     * selection ends. One that reaches the edge there may go on outside.
     */
    private fun mayGoOn(
        event: AccessibilityEvent,
        start: Int,
        end: Int,
        source: AccessibilityNodeInfo?,
    ): Boolean {
        if (source?.className?.toString() != WEB_TEXT) return false
        val text = event.text.firstOrNull() ?: return false
        if (start < 0 || end > text.length) return false
        return text.substring(0, start).isBlank() || text.substring(end).isBlank()
    }

    private fun isStillInFront(): Boolean =
        rootInActiveWindow?.packageName?.toString() == offered?.app

    /**
     * Since version 159, Chrome tells what is selected only through an
     * interface of Android 16, and so do apps that show web pages with it.
     * Their menu has the text, and shows up once the finger is lifted.
     */
    private fun waitForMenu(app: String) {
        waitingApp = app
        waitUntil = SystemClock.uptimeMillis() + MENU_WAIT_MS
        worker?.postDelayed(lookForMenu, MENU_STEP_MS)
    }

    private fun stopWaiting() {
        waitUntil = 0L
        worker?.removeCallbacks(lookForMenu)
    }

    /** Runs on the work thread: asking other apps for nodes can be slow. */
    private fun checkMenu() {
        val app = waitingApp
        forgetOldNodes()
        val root = rootInActiveWindow
        // The menu of a text field may only offer to paste.
        val open = root?.packageName?.toString() == app &&
            root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)?.isEditable != true &&
            findMenu(app) != null
        main.post {
            if (waitUntil == 0L || waitingApp != app) return@post
            if (open) {
                stopWaiting()
                show(Offer(app, null), "menu")
                return@post
            }
            // It hides while the selection is dragged, and goes away with it.
            if (offered != null) dismiss("menu closed")
            if (SystemClock.uptimeMillis() < waitUntil) {
                worker?.removeCallbacks(lookForMenu)
                worker?.postDelayed(lookForMenu, MENU_STEP_MS)
            } else {
                stopWaiting()
                log.add("$app: no selection menu")
            }
        }
    }

    /** What kind of control a selection is in, without any of its text. */
    private fun describe(node: AccessibilityNodeInfo?): String {
        if (node == null) return "no source"
        val bounds = Rect().also(node::getBoundsInScreen)
        return "${node.className} ${node.viewIdResourceName} " +
            "${node.textSelectionStart}-${node.textSelectionEnd} of ${node.text?.length} " +
            "visible=${node.isVisibleToUser} focused=${node.isFocused} " +
            "editable=${node.isEditable} at ${bounds.toShortString()} #${node.windowId}"
    }

    /**
     * The system keeps a copy of other apps' nodes and updates it from events
     * this service does not ask for, so the copy can be out of date.
     */
    private fun forgetOldNodes() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) clearCache()
    }

    /**
     * The menu that [app] shows beside a selection. Looked up by id, because
     * an app can be in another language than the system. Xiaomi wraps its menu
     * in layouts that the system leaves out here, so its entries count as well.
     */
    private fun findMenu(app: String): AccessibilityWindowInfo? =
        windows.firstOrNull { window ->
            val root = window.takeIf { !it.isActive }?.root
            root?.packageName?.toString() == app &&
                find(root) { it.viewIdResourceName in MENU_IDS } != null
        }

    private fun AccessibilityNodeInfo.says(label: String): Boolean =
        text?.toString() == label || contentDescription?.toString() == label

    private fun find(
        node: AccessibilityNodeInfo,
        test: (AccessibilityNodeInfo) -> Boolean,
    ): AccessibilityNodeInfo? {
        if (test(node)) return node
        for (i in 0 until node.childCount) {
            node.getChild(i)?.let { find(it, test) }?.let { return it }
        }
        return null
    }

    /**
     * Presses DictBund in the selection menu, which hands the text over as if
     * the user had done it. Runs on the work thread.
     */
    private fun pressInMenu(offer: Offer) {
        val deadline = SystemClock.uptimeMillis() + PRESS_LIMIT_MS
        var opened = false
        while (SystemClock.uptimeMillis() < deadline) {
            forgetOldNodes()
            val menu = findMenu(offer.app)?.root ?: break
            if (find(menu) { it.says(MENU_LABEL) }?.let(::press) == true) return
            if (!opened) {
                opened = find(menu) { it.viewIdResourceName == MORE_ID }
                    ?.let(::press) == true
            } else {
                find(menu) { it.isScrollable }
                    ?.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)
            }
            SystemClock.sleep(PRESS_STEP_MS)
        }
        Log.w(TAG, "DictBund not found in the menu, opened: $opened")
        main.post {
            if (offer.text != null) openResult(offer.text)
            else Toast.makeText(this, R.string.lookup_failed, Toast.LENGTH_SHORT).show()
        }
    }

    /** The label itself often takes no taps, but something around it does. */
    private fun press(node: AccessibilityNodeInfo): Boolean =
        generateSequence(node) { it.parent }
            .firstOrNull { it.isClickable }
            ?.performAction(AccessibilityNodeInfo.ACTION_CLICK) == true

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
        val objects = node?.let { objectsIn(text, it) }.orEmpty()
        return buildString {
            for (i in start until end) {
                if (text[i] != OBJECT) append(text[i])
                else append(objects[i]?.let(::wordsOf) ?: " ")
            }
        }
    }

    /**
     * Firefox puts one placeholder in a paragraph for each link, bold word,
     * button and so on. The child nodes are these and the plain text between
     * them, in order. Returns the node for each placeholder's index in [text].
     */
    private fun objectsIn(
        text: CharSequence,
        node: AccessibilityNodeInfo,
    ): Map<Int, AccessibilityNodeInfo> {
        val objects = mutableMapOf<Int, AccessibilityNodeInfo>()
        var at = 0
        for (child in (0 until node.childCount).mapNotNull { node.getChild(it) }) {
            val words = child.text?.toString().orEmpty()
            if (words.isNotEmpty() && words.isBlank()) continue
            while (at < text.length && text[at].isWhitespace()) at++
            val plain = words.trim()
            if (plain.isNotEmpty() && text.startsWith(plain, at)) {
                at += plain.length
            } else {
                at = text.indexOf(OBJECT, at)
                if (at < 0) break
                objects[at++] = child
            }
        }
        return objects
    }

    private fun wordsOf(node: AccessibilityNodeInfo): String {
        // An icon in the text, whose name is not part of the sentence.
        if (node.className?.toString() == BUTTON) return " "
        return node.contentDescription?.toString()?.takeIf { it.isNotEmpty() }
            ?: node.text?.toString()?.takeIf { it.isNotEmpty() }
            ?: (0 until node.childCount)
                .mapNotNull { node.getChild(it) }
                .joinToString("", transform = ::wordsOf)
    }

    /** Tapping a browser's address bar selects the whole address. */
    private fun isAddress(text: String): Boolean =
        text.none(Char::isWhitespace) &&
            ("://" in text || Patterns.WEB_URL.matcher(text).matches())

    /**
     * Mostly Chinese characters, all of them in GB 2312, the national set of
     * simplified ones. Traditional and Japanese forms are not in it, but a
     * word written the same everywhere counts as simplified Chinese.
     */
    private fun isSimplifiedChinese(text: String): Boolean {
        val letters = text.filter(Char::isLetter)
        val han = letters.filter { Character.isIdeographic(it.code) }
        return han.length * 2 > letters.length && han.all(::isInGb2312)
    }

    /**
     * Android's own "GB2312" also accepts characters outside the set. In GBK,
     * which extends it, the original characters keep this range of bytes.
     */
    private fun isInGb2312(char: Char): Boolean {
        val bytes = char.toString().toByteArray(gbk).map { it.toInt() and 0xFF }
        return bytes.size == 2 && bytes[0] in 0xB0..0xF7 && bytes[1] >= 0xA1
    }

    private fun tidy(raw: String): String = raw.replace(spaces, " ").trim()

    /** Why [text] is not worth looking up, or null if it is. */
    private fun refusalOf(text: String): String? = when {
        text.length > MAX_LENGTH -> "too long"
        text.none(Char::isLetter) -> "no letters"
        isAddress(text) -> "an address"
        isSimplifiedChinese(text) -> "simplified Chinese"
        else -> null
    }

    private fun offer(raw: String, app: String, via: String, partial: Boolean = false) {
        val text = tidy(raw)
        val refusal = refusalOf(text)
        if (refusal != null) {
            log.add("$app: ${text.length} characters by $via, not offered: $refusal")
            dismiss("not offered")
            return
        }
        show(Offer(app, text, partial), via)
    }

    private fun show(offer: Offer, via: String) {
        val size = offer.text?.let { "${it.length} characters (${lettersIn(it)})" }
            ?: "unknown characters"
        val state = if (offered == null) "button shown" else "button kept, new timer"
        log.add("${offer.app}: $size by $via, $state")
        offered = offer
        selected = null
        button?.show()
        main.removeCallbacks(timeout)
        main.postDelayed(timeout, SHOW_MS)
    }

    /** Tells why text did not count as simplified Chinese. */
    private fun lettersIn(text: String): String {
        val letters = text.filter(Char::isLetter)
        val han = letters.filter { Character.isIdeographic(it.code) }
        return "${letters.length} letters, ${han.length} Chinese, " +
            "${han.count { !isInGb2312(it) }} not simplified"
    }

    private fun dismiss(reason: String) {
        main.removeCallbacks(timeout)
        offered?.let {
            log.add("${it.app}: button hidden: $reason")
        }
        offered = null
        selected = null
        button?.hide()
    }

    private fun lookUp() {
        val offer = offered
        val place = selected
        dismiss("tapped")
        stopWaiting()
        if (offer == null) return
        worker?.post {
            if (offer.text == null || offer.partial) {
                pressInMenu(offer)
                place?.let(::unselect)
            } else {
                // Acting on an app brings it to the front, so the popup has to
                // come after. The menu opens it within the app's own task,
                // where that does no harm.
                place?.let(::unselect)
                main.post { openResult(offer.text) }
            }
        }
    }

    /**
     * Leaves only a cursor, so that the text is not still marked when the
     * popup is closed. Apps that cannot do this keep their selection.
     */
    private fun unselect(selected: Pair<AccessibilityNodeInfo, Int>) {
        val (node, cursor) = selected
        val place = Bundle().apply {
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, cursor)
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, cursor)
        }
        val done = node.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, place)
        log.add("${node.packageName}: unselected: $done")
    }

    /** In the full app if it is open beside the other one, else the popup. */
    private fun openResult(text: String) {
        val beside = MainActivity.onScreen
        if (beside != null) {
            beside.lookUp(text)
            return
        }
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
        dismiss("configuration changed")
    }

    override fun onInterrupt() = dismiss("interrupted")

    override fun onDestroy() {
        if (running === this) running = null
        copies?.stop()
        copies = null
        dismiss("service stopped")
        log.add("stopped")
        worker?.removeCallbacksAndMessages(null)
        worker = null
        workThread?.quitSafely()
        workThread = null
        button = null
        hideAnchor()
        super.onDestroy()
    }

    companion object {
        /** The connected service, or null while it is off or stopped. */
        var running: SelectionLookupService? = null
            private set

        private const val TAG = "DictBundSelection"
        private const val CHANNEL = "selection_lookup"
        private const val SHOW_MS = 6000L
        private const val MENU_WAIT_MS = 4000L
        private const val MENU_STEP_MS = 250L
        private const val PRESS_LIMIT_MS = 3000L
        private const val PRESS_STEP_MS = 120L
        private const val MAX_LENGTH = 1000
        private const val BUTTON = "android.widget.Button"
        private const val PLAIN_TEXT = "android.widget.TextView"
        private const val WEB_TEXT = "android.view.View"
        private const val MORE_ID = "android:id/overflow"
        private val MENU_IDS = setOf(
            "android:id/floating_popup_container",
            "android:id/floating_toolbar_menu_item_text",
            MORE_ID,
        )

        /** The label of [PopupLookupActivity] in the manifest. */
        private const val MENU_LABEL = "DictBund"

        /** Stands for something that is not plain text. */
        private const val OBJECT = '\uFFFC'
        private val spaces = Regex("\\s+")
        private val gbk = Charset.forName("GBK")
    }
}
