package org.dictbund.dictbund

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

abstract class BaseDictBundActivity : FlutterActivity() {
    protected open val isPopupMode: Boolean = false

    private var bridgeChannel: MethodChannel? = null
    private var initialLookupText: String = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        initialLookupText = extractLookupText(intent)
        super.onCreate(savedInstanceState)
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

                    "hasStoragePermission" -> {
                        result.success(hasAllFilesAccess())
                    }

                    "requestStoragePermission" -> {
                        requestAllFilesAccess()
                        result.success(hasAllFilesAccess())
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
        if (text.isNotEmpty()) {
            bridgeChannel?.invokeMethod("lookup", text)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridgeChannel?.setMethodCallHandler(null)
        bridgeChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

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
