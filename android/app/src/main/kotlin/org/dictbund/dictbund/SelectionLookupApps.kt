package org.dictbund.dictbund

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import java.io.ByteArrayOutputStream

/** What [SelectionLookupService] does, and in which apps. */
object SelectionLookupApps {
    private const val KEY = "apps"
    private const val COPY_KEY = "copy"
    private const val ICON_SIZE = 96
    private val defaults = setOf(
        "org.mozilla.firefox",
        "com.android.chrome",
        "com.ichi2.anki",
    )

    private fun prefs(context: Context) =
        context.getSharedPreferences("selection_lookup", Context.MODE_PRIVATE)

    private fun chosen(context: Context): Set<String> =
        prefs(context).getStringSet(KEY, null) ?: defaults

    fun has(context: Context, app: String): Boolean = app in chosen(context)

    fun set(context: Context, app: String, on: Boolean) {
        val apps = chosen(context)
        prefs(context).edit().putStringSet(KEY, if (on) apps + app else apps - app).apply()
    }

    /** Whether text copied in the chosen apps is looked up at once. */
    fun isCopyOn(context: Context): Boolean =
        prefs(context).getBoolean(COPY_KEY, false)

    fun setCopyOn(context: Context, on: Boolean) =
        prefs(context).edit().putBoolean(COPY_KEY, on).apply()

    /** Every app with an icon on the home screen. Slow with many apps. */
    fun list(context: Context): List<Map<String, Any>> {
        val packages = context.packageManager
        val chosen = chosen(context)
        val launchable = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packages.queryIntentActivities(launchable, 0)
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != context.packageName }
            .map {
                mapOf(
                    "package" to it.packageName,
                    "name" to it.loadLabel(packages).toString(),
                    "on" to (it.packageName in chosen),
                )
            }
    }

    /** The app's icon as a PNG, or null if the app is gone. */
    fun icon(context: Context, app: String): ByteArray? = try {
        val drawable = context.packageManager.getApplicationIcon(app)
        val bitmap = Bitmap.createBitmap(ICON_SIZE, ICON_SIZE, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, ICON_SIZE, ICON_SIZE)
        drawable.draw(Canvas(bitmap))
        ByteArrayOutputStream().also {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }.toByteArray()
    } catch (_: Exception) {
        null
    }
}
