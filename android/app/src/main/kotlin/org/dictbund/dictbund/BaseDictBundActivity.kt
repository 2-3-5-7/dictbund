package org.dictbund.dictbund

import android.Manifest
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Insets
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.Settings
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.WindowInsets
import android.view.accessibility.AccessibilityManager
import android.webkit.WebView
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Collections
import java.util.WeakHashMap
import java.util.concurrent.Executors

abstract class BaseDictBundActivity : FlutterActivity() {
    protected open val isPopupMode: Boolean = false

    private var bridgeChannel: MethodChannel? = null
    private var initialLookupText: String = ""
    private var webViewInsetsHook: ViewTreeObserver.OnGlobalLayoutListener? = null
    private val hookedWebViews = Collections.newSetFromMap(WeakHashMap<WebView, Boolean>())

    override fun onCreate(savedInstanceState: Bundle?) {
        initialLookupText = extractLookupText(intent)
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val decor = window.decorView
            val listener = ViewTreeObserver.OnGlobalLayoutListener {
                stripSystemBarInsetsFromWebViews(decor)
            }
            webViewInsetsHook = listener
            decor.viewTreeObserver.addOnGlobalLayoutListener(listener)
        }
    }

    override fun onDestroy() {
        webViewInsetsHook?.let { listener ->
            val vto = window?.decorView?.viewTreeObserver
            if (vto != null && vto.isAlive) {
                vto.removeOnGlobalLayoutListener(listener)
            }
        }
        webViewInsetsHook = null
        super.onDestroy()
    }

    /**
     * On Android 15+ edge-to-edge, embedded WebViews receive the Activity's
     * status/nav bar and cutout insets as CSS `env(safe-area-inset-*)` even
     * though Flutter's Scaffold already renders chrome above/below the WebView,
     * causing a ~40px blank band at the top of sites like DeepSeek and ChatGPT.
     * Strip system-bar/cutout insets on WebViews while preserving IME (keyboard).
     */
    private fun stripSystemBarInsetsFromWebViews(view: View) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        if (view is WebView) {
            if (hookedWebViews.add(view)) {
                view.setOnApplyWindowInsetsListener { v, insets ->
                    val stripped = WindowInsets.Builder(insets)
                        .setInsets(WindowInsets.Type.statusBars(), Insets.NONE)
                        .setInsets(WindowInsets.Type.navigationBars(), Insets.NONE)
                        .setInsets(WindowInsets.Type.displayCutout(), Insets.NONE)
                        .setInsetsIgnoringVisibility(WindowInsets.Type.statusBars(), Insets.NONE)
                        .setInsetsIgnoringVisibility(WindowInsets.Type.navigationBars(), Insets.NONE)
                        .setInsetsIgnoringVisibility(WindowInsets.Type.displayCutout(), Insets.NONE)
                        .build()
                    v.onApplyWindowInsets(stripped)
                }
                view.requestApplyInsets()
            }
            return
        }
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                stripSystemBarInsetsFromWebViews(view.getChildAt(i))
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridgeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialState" -> {
                        val payload = mapOf(
                            "popup" to isPopupMode,
                            "text" to initialLookupText,
                        )
                        initialLookupText = ""
                        result.success(payload)
                    }

                    "closePopup" -> {
                        if (isPopupMode) {
                            finish()
                        }
                        result.success(true)
                    }

                    "openFullApp" -> {
                        val word = (call.arguments as? String)?.trim().orEmpty()
                        val fullIntent = Intent(this, MainActivity::class.java).apply {
                            if (word.isNotEmpty()) {
                                putExtra(EXTRA_LOOKUP_TEXT, word)
                            }
                            addFlags(
                                Intent.FLAG_ACTIVITY_NEW_TASK or
                                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                                    Intent.FLAG_ACTIVITY_CLEAR_TOP,
                            )
                        }
                        startActivity(fullIntent)
                        if (isPopupMode) {
                            finish()
                        }
                        result.success(true)
                    }

                    "isSelectionLookupOn" -> result.success(isSelectionLookupOn())

                    "selectionApps" -> inBackground(result) {
                        SelectionLookupApps.list(applicationContext)
                    }

                    "appIcon" -> inBackground(result) {
                        SelectionLookupApps.icon(applicationContext, call.arguments as String)
                    }

                    "setSelectionApp" -> {
                        SelectionLookupApps.set(
                            this,
                            call.argument<String>("package")!!,
                            call.argument<Boolean>("on")!!,
                        )
                        result.success(null)
                    }

                    "copyLookup" -> result.success(
                        mapOf(
                            "allowed" to CopyWatcher.isAllowed(this),
                            "on" to SelectionLookupApps.isCopyOn(this),
                        ),
                    )

                    "setCopyLookup" -> {
                        SelectionLookupApps.setCopyOn(this, call.arguments as Boolean)
                        SelectionLookupService.running?.watchCopies()
                        result.success(null)
                    }

                    "openAccessibilitySettings" -> result.success(
                        openSettings(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)),
                    )

                    "openAppInfo" -> result.success(
                        openSettings(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ),
                        ),
                    )

                    "installPackage" -> result.success(
                        installPackage(File(call.arguments as String)),
                    )

                    "hasStoragePermission" -> {
                        result.success(hasAllFilesAccess())
                    }

                    "requestStoragePermission" -> {
                        requestAllFilesAccess()
                        result.success(hasAllFilesAccess())
                    }

                    "getDeviceName" -> {
                        val name = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N_MR1) {
                            Settings.Global.getString(
                                contentResolver,
                                Settings.Global.DEVICE_NAME,
                            )
                        } else {
                            null
                        }
                        val resolved = name?.trim().takeUnless { it.isNullOrEmpty() }
                            ?: Build.MODEL?.trim().orEmpty()
                        result.success(resolved)
                    }

                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val text = extractLookupText(intent)
        if (text.isNotEmpty()) lookUp(text)
    }

    /** Looks [text] up here, without bringing this window to the front. */
    fun lookUp(text: String) {
        bridgeChannel?.invokeMethod("lookup", text)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridgeChannel?.setMethodCallHandler(null)
        bridgeChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        background.execute {
            val value = work()
            runOnUiThread { result.success(value) }
        }
    }

    private fun isSelectionLookupOn(): Boolean =
        getSystemService(AccessibilityManager::class.java)
            .getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            .any { it.resolveInfo?.serviceInfo?.packageName == packageName }

    private fun openSettings(page: Intent): Boolean = try {
        startActivity(page)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** Hands [apk] to the system installer, which asks the user. */
    private fun installPackage(apk: File): Boolean = openSettings(
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(
                FileProvider.getUriForFile(this, "$packageName.updates", apk),
                "application/vnd.android.package-archive",
            )
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
    )

    private fun hasAllFilesAccess(): Boolean {
        return when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R ->
                Environment.isExternalStorageManager()

            Build.VERSION.SDK_INT >= Build.VERSION_CODES.M ->
                checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                    PackageManager.PERMISSION_GRANTED

            else -> true
        }
    }

    private fun requestAllFilesAccess() {
        if (hasAllFilesAccess()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val perApp = Intent(
                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:$packageName"),
                )
                startActivity(perApp)
            } catch (_: Exception) {
                try {
                    startActivity(
                        Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION),
                    )
                } catch (_: Exception) {
                    // Vendor ROM blocked storage settings intent.
                }
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            requestPermissions(
                arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE),
                REQ_READ_STORAGE,
            )
        }
    }

    companion object {
        const val CHANNEL_NAME = "org.dictbund/android_bridge"
        const val EXTRA_LOOKUP_TEXT = "dictbund_lookup"
        private const val REQ_READ_STORAGE = 1001
        private val background = Executors.newSingleThreadExecutor()

        fun extractLookupText(intent: Intent?): String {
            if (intent == null) return ""
            val raw = when (intent.action) {
                Intent.ACTION_PROCESS_TEXT ->
                    intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()

                Intent.ACTION_SEND ->
                    intent.getStringExtra(Intent.EXTRA_TEXT)

                else ->
                    intent.getStringExtra(EXTRA_LOOKUP_TEXT)
            } ?: intent.getStringExtra(EXTRA_LOOKUP_TEXT)
            return raw?.trim().orEmpty()
        }
    }
}
