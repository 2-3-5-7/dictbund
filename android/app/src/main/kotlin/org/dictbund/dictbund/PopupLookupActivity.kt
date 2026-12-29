package org.dictbund.dictbund

import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.android.FlutterImageView
import io.flutter.embedding.android.FlutterTextureView

class PopupLookupActivity : BaseDictBundActivity() {
    override val isPopupMode: Boolean = true

    /** When Flutter began to draw on another surface, or 0 while it does not. */
    private var movedAt = 0L

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode =
        FlutterActivityLaunchConfigs.BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.decorView.viewTreeObserver.addOnPreDrawListener {
            hideOldFrame()
            true
        }
    }

    /**
     * While a web page is shown, Flutter draws on image views and leaves its
     * last frame on the texture view behind them. In this transparent window
     * that frame would show above the sheet once it is dragged lower.
     */
    private fun hideOldFrame() {
        val flutter = findViewById<ViewGroup>(FLUTTER_VIEW_ID) ?: return
        val layers = (0 until flutter.childCount).map(flutter::getChildAt)
        val old = layers.firstOrNull { it is FlutterTextureView } ?: return
        val now = SystemClock.uptimeMillis()
        if (layers.none { it is FlutterImageView && it.visibility == View.VISIBLE }) {
            movedAt = 0
            old.alpha = 1f
        } else if (movedAt == 0L) {
            // The new surface has nothing to show yet.
            movedAt = now
            flutter.postDelayed({ flutter.invalidate() }, FIRST_FRAME_MS)
        } else if (now - movedAt >= FIRST_FRAME_MS) {
            old.alpha = 0f
        }
    }

    private companion object {
        const val FIRST_FRAME_MS = 300L
    }
}
