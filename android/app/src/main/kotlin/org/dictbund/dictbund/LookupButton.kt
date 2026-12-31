package org.dictbund.dictbund

import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Point
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.os.Build
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.ImageView
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * The book button at the side of the screen. It can be dragged up,
 * down and to the other side, and comes back where it was left.
 */
class LookupButton(
    private val service: AccessibilityService,
    private val onTap: () -> Unit,
) {
    private val windows = service.getSystemService(WindowManager::class.java)
    private val prefs = service.getSharedPreferences("lookup_button", Context.MODE_PRIVATE)
    private val size = dp(56)
    private val gap = dp(10)
    private val book by lazy(::drawBook)
    private var view: View? = null

    /** The system's number for the window that shows the button, for the log. */
    val windowId: Int?
        get() = view?.createAccessibilityNodeInfo()?.windowId

    private val params = WindowManager.LayoutParams(
        size,
        size,
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        // Taking no focus keeps the selection in the app underneath.
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
        PixelFormat.TRANSLUCENT,
    ).apply {
        gravity = Gravity.TOP or Gravity.LEFT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) fitInsetsTypes = 0
    }

    fun show() {
        if (view != null) return
        place(
            left = prefs.getBoolean(KEY_LEFT, false),
            height = prefs.getFloat(KEY_HEIGHT, DEFAULT_HEIGHT),
        )
        val created = createView()
        try {
            windows.addView(created, params)
            view = created
        } catch (e: RuntimeException) {
            Log.w("DictBundSelection", "button could not be shown", e)
        }
    }

    fun hide() {
        val shown = view ?: return
        view = null
        try {
            windows.removeViewImmediate(shown)
        } catch (_: IllegalArgumentException) {
            // The system already took it away with the service.
        }
    }

    /** [height] is a share of the room there is, so it fits any rotation. */
    private fun place(left: Boolean, height: Float) {
        val screen = screenSize()
        params.x = if (left) gap else screen.x - size - gap
        params.y = ((screen.y - size) * height.coerceIn(0.08f, 0.9f)).roundToInt()
    }

    private fun createView(): View = ImageView(service).apply {
        setImageBitmap(book)
        contentDescription = service.getString(R.string.lookup_button)
        setOnClickListener { onTap() }
        setOnTouchListener(Drag())
    }

    /**
     * Just the books from the launcher picture, with a thin light edge that
     * keeps the dark cover visible on dark pages.
     */
    private fun drawBook(): Bitmap {
        val picture = BitmapFactory.decodeResource(
            service.resources,
            R.drawable.ic_launcher_foreground,
        )
        // The books take up the middle 58% of the picture.
        val scale = (size - 2 * dp(3)) / (picture.width * 0.58f)
        val middle = Matrix().apply {
            postTranslate(-picture.width / 2f, -picture.height / 2f)
            postScale(scale, scale)
            postTranslate(size / 2f, size / 2f)
        }
        val smooth = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val edge = Paint(smooth).apply {
            colorFilter = PorterDuffColorFilter(
                service.getColor(R.color.launch_background),
                PorterDuff.Mode.SRC_IN,
            )
        }
        val result = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        val width = 1.5f * service.resources.displayMetrics.density
        for (step in 0 until 16) {
            val angle = 2 * PI * step / 16
            canvas.save()
            canvas.translate((cos(angle) * width).toFloat(), (sin(angle) * width).toFloat())
            canvas.drawBitmap(picture, middle, edge)
            canvas.restore()
        }
        canvas.drawBitmap(picture, middle, smooth)
        return result
    }
    private inner class Drag : View.OnTouchListener {
        private val slop = ViewConfiguration.get(service).scaledTouchSlop
        private var downX = 0f
        private var downY = 0f
        private var startX = 0
        private var startY = 0
        private var dragging = false

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouch(v: View, event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    startX = params.x
                    startY = params.y
                    dragging = false
                }

                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    if (!dragging && hypot(dx, dy) > slop) dragging = true
                    if (dragging) {
                        params.x = startX + dx.roundToInt()
                        params.y = startY + dy.roundToInt()
                        update(v)
                    }
                }

                MotionEvent.ACTION_UP ->
                    if (dragging) settle(v) else v.performClick()

                MotionEvent.ACTION_CANCEL -> if (dragging) settle(v)
            }
            return true
        }

        /** Goes to the nearer side and remembers the place. */
        private fun settle(v: View) {
            val screen = screenSize()
            val left = params.x + size / 2 < screen.x / 2
            place(left, params.y.toFloat() / (screen.y - size))
            update(v)
            prefs.edit()
                .putBoolean(KEY_LEFT, left)
                .putFloat(KEY_HEIGHT, params.y.toFloat() / (screen.y - size))
                .apply()
        }

        private fun update(v: View) {
            if (v.isAttachedToWindow) windows.updateViewLayout(v, params)
        }
    }

    @Suppress("DEPRECATION")
    private fun screenSize() = Point().also { windows.defaultDisplay.getRealSize(it) }

    private fun dp(value: Int): Int =
        (value * service.resources.displayMetrics.density).roundToInt()

    private companion object {
        const val KEY_LEFT = "left"
        const val KEY_HEIGHT = "height"
        const val DEFAULT_HEIGHT = 0.6f
    }
}
