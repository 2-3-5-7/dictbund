package org.dictbund.dictbund

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * The switch for the book button in the quick settings panel. When the service
 * is on but not running, a tap starts it again instead of turning it off.
 */
class SelectionLookupTile : TileService() {
    private val main = Handler(Looper.getMainLooper())

    override fun onStartListening() {
        super.onStartListening()
        refresh()
    }

    override fun onClick() {
        super.onClick()
        val running = SelectionLookupService.running
        when {
            running != null -> running.disableSelf()
            !SelectionLookupSwitch.mayTurnOn(this) -> openSettings()
            SelectionLookupSwitch.isOn(this) -> {
                SelectionLookupSwitch.set(this, false)
                main.postDelayed({ SelectionLookupSwitch.set(this, true) }, RESTART_MS)
            }
            else -> SelectionLookupSwitch.set(this, true)
        }
        // The system needs a moment to start or stop the service.
        main.postDelayed(::refresh, 300)
        main.postDelayed(::refresh, 1500)
    }

    private fun refresh() {
        val tile = qsTile ?: return
        val running = SelectionLookupService.running != null
        tile.state = if (running) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = when {
                running -> getString(R.string.tile_on)
                SelectionLookupSwitch.isOn(this) -> getString(R.string.tile_stuck)
                else -> getString(R.string.tile_off)
            }
        }
        tile.updateTile()
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun openSettings() {
        val page = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(
                PendingIntent.getActivity(this, 0, page, PendingIntent.FLAG_IMMUTABLE),
            )
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(page)
        }
    }

    private companion object {
        const val RESTART_MS = 400L
    }
}
