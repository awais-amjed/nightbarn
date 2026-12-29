package com.codingfries.rift

import android.app.Activity
import android.os.Build
import android.view.View
import android.view.WindowInsets
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView

/**
 * Gives back the room kept for the keyboard once the keyboard is gone.
 *
 * Flutter holds every change of the window's insets while a keyboard animation
 * runs, until Android says it ended (`ImeSyncDeferringInsetsCallback`). Seen on
 * a Samsung with Android 17 (Dec 29 2026): locked with the keyboard open and
 * unlocked by typing a password, the app came back with no keyboard and its
 * page still pushed up by one, through every later change, until the keyboard
 * was next opened. Which half of it goes missing on the way is not known, so
 * nothing here depends on that.
 *
 * Android's own answer is right throughout. This asks for it a little after
 * each change, when an animation is over, and hands it to Flutter past the
 * part that holds it. Told what it already knows, Flutter changes nothing.
 */
@RequiresApi(Build.VERSION_CODES.R)
class KeyboardSpace(private val activity: Activity) {
    private companion object {
        /** Longer than the keyboard takes to slide away. */
        const val SETTLED_MS = 600L
    }

    /** What contains the Flutter view: it hears of each change before it. */
    private val content: View = activity.findViewById(android.R.id.content)

    /** The last change as the Flutter view is handed it, without what the window kept. */
    private var latest: WindowInsets? = null

    private val correct = Runnable {
        val now = content.rootWindowInsets ?: return@Runnable
        val given = latest ?: return@Runnable
        if (now.isVisible(WindowInsets.Type.ime())) return@Runnable
        if (given.isVisible(WindowInsets.Type.ime())) {
            // Never told: asked for, it comes through the listener below.
            content.requestApplyInsets()
            return@Runnable
        }
        activity.findViewById<FlutterView>(FlutterActivity.FLUTTER_VIEW_ID)
            ?.onApplyWindowInsets(given)
    }

    init {
        content.setOnApplyWindowInsetsListener { view, insets ->
            latest = insets
            check()
            view.onApplyWindowInsets(insets)
        }
    }

    /** Look once things have settled; asked again meanwhile, it waits anew. */
    fun check() {
        content.removeCallbacks(correct)
        content.postDelayed(correct, SETTLED_MS)
    }

    fun dispose() {
        content.removeCallbacks(correct)
        content.setOnApplyWindowInsetsListener(null)
    }
}
