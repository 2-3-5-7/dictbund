package org.dictbund.dictbund

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Does nothing itself. Xiaomi's system can freeze the app in the second
 * between its start and [SelectionLookupService] being connected, and then
 * leaves it frozen. Delivering a broadcast wakes it up so it can finish.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Unit
}
