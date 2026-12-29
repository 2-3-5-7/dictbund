package org.dictbund.dictbund

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.provider.Settings

/**
 * Turns [SelectionLookupService] on and off from inside the app.
 *
 * Turning it on needs WRITE_SECURE_SETTINGS, which only adb can grant:
 * `adb shell pm grant org.dictbund.dictbund android.permission.WRITE_SECURE_SETTINGS`
 */
object SelectionLookupSwitch {
    private const val LIST = Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES

    fun isOn(context: Context): Boolean = component(context) in enabled(context)

    fun mayTurnOn(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) ==
            PackageManager.PERMISSION_GRANTED

    fun set(context: Context, on: Boolean) {
        // Other apps' services share this list and have to stay in it.
        val own = component(context)
        val others = enabled(context).filter { it != own }
        val list = if (on) others + own else others
        val resolver = context.contentResolver
        Settings.Secure.putString(
            resolver,
            LIST,
            list.joinToString(":", transform = ComponentName::flattenToString),
        )
        if (on) Settings.Secure.putInt(resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 1)
    }

    private fun component(context: Context) =
        ComponentName(context, SelectionLookupService::class.java)

    private fun enabled(context: Context): List<ComponentName> =
        Settings.Secure.getString(context.contentResolver, LIST)
            .orEmpty()
            .split(':')
            .mapNotNull(ComponentName::unflattenFromString)
}
