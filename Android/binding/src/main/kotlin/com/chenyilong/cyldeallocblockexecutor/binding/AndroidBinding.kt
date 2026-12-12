package com.chenyilong.cyldeallocblockexecutor.binding

import android.app.Activity
import android.app.Application
import android.content.ComponentCallbacks2
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.view.ViewTreeObserver
import android.view.Window
import androidx.fragment.app.Fragment
import androidx.fragment.app.FragmentActivity
import androidx.fragment.app.FragmentManager
import com.chenyilong.cyldeallocblockexecutor.ConfigSnapshot
import com.chenyilong.cyldeallocblockexecutor.Insets
import com.chenyilong.cyldeallocblockexecutor.LifecycleController
import com.chenyilong.cyldeallocblockexecutor.Size
import java.util.WeakHashMap

/**
 * Feeds the lifecycle controllers from the real Android callbacks: one
 * `Application.ActivityLifecycleCallbacks`, one `FragmentLifecycleCallbacks`
 * per `FragmentActivity` (recursive, so child fragments are covered) and one
 * `ComponentCallbacks2` for configuration and memory.
 *
 * Call [install] once, in `Application.onCreate`. After that every `Activity`
 * and `Fragment` fires its events without code in its overrides; add blocks
 * with `LifecycleRegistry.of(activity)`, or [controllerOf].
 */
object AndroidBinding {
    private val controllers = WeakHashMap<Any, LifecycleController<*>>()
    private val activities = WeakHashMap<Activity, Boolean>()
    private var installed: Application? = null
    private var startedActivities = 0
    private var wasInBackground = false
    private var activating = false
    private val touchWatchers = WeakHashMap<View, MutableList<LifecycleController<Any>>>()
    private val wrappedWindows = WeakHashMap<Window, Boolean>()

    /** The controller of an `Activity` or `Fragment`, created on first use. */
    @Synchronized
    fun controllerOf(owner: Any): LifecycleController<Any> {
        @Suppress("UNCHECKED_CAST")
        return controllers.getOrPut(owner) { LifecycleController(owner) } as LifecycleController<Any>
    }

    @Synchronized
    fun install(application: Application) {
        if (installed === application) return
        installed = application
        application.registerActivityLifecycleCallbacks(activityCallbacks)
        application.registerComponentCallbacks(componentCallbacks)
    }

    // Design v5: window moves, on-screen visibility and scrolling of any view (a row, a button, a page).

    /**
     * Reports the window moves of [view] on [owner]'s controller: `willMoveToWindow` / `didMoveToWindow` when [view] is attached
     * or detached. Replaces an earlier observation of the same [owner] and [view].
     */
    fun observeWindow(owner: Any, view: View) {
        val controller = controllerOf(owner)
        val listener = object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) = controller.windowMoved(true, v.windowToken ?: v)
            override fun onViewDetachedFromWindow(v: View) = controller.windowMoved(false)
        }
        val replaced = replaceObservation(R.id.cyl_window_observations, owner, view) { view.removeOnAttachStateChangeListener(listener) }
        view.addOnAttachStateChangeListener(listener)
        // A replaced observation has already reported that the view is in its window.
        if (!replaced && view.isAttachedToWindow) controller.windowMoved(true, view.windowToken ?: view)
    }

    /**
     * Removes the earlier observation of [owner] on [view], remembers how to remove the new one; true when one was replaced.
     * The removers are a tag of the view, not a static map: they refer to the view, which would then never be collected.
     */
    private fun replaceObservation(tag: Int, owner: Any, view: View, remove: () -> Unit): Boolean {
        @Suppress("UNCHECKED_CAST")
        val observations = view.getTag(tag) as WeakHashMap<Any, () -> Unit>?
            ?: WeakHashMap<Any, () -> Unit>().also { view.setTag(tag, it) }
        val earlier = observations.put(owner, remove)
        earlier?.invoke()
        return earlier != null
    }

    /**
     * Reports `didEnterScreen` / `didLeaveScreen` of [view] on [owner]'s controller, on transitions only: the view is on screen
     * when it is shown (attached, visible, ancestors visible) and part of it is inside the visible window area. Re-checked on
     * attach, layout and scroll changes. Replaces an earlier observation of the same [owner] and [view].
     */
    fun observeVisibility(owner: Any, view: View) {
        val controller = controllerOf(owner)
        val check = { controller.screenVisible(view.isShown && view.getGlobalVisibleRect(android.graphics.Rect())) }
        val scrollListener = ViewTreeObserver.OnScrollChangedListener { check() }
        val layoutListener = ViewTreeObserver.OnGlobalLayoutListener { check() }
        val attachListener = object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) {
                v.viewTreeObserver.addOnScrollChangedListener(scrollListener)
                v.viewTreeObserver.addOnGlobalLayoutListener(layoutListener)
                check()
            }
            override fun onViewDetachedFromWindow(v: View) {
                if (v.viewTreeObserver.isAlive) {
                    v.viewTreeObserver.removeOnScrollChangedListener(scrollListener)
                    v.viewTreeObserver.removeOnGlobalLayoutListener(layoutListener)
                }
                controller.screenVisible(false)
            }
        }
        replaceObservation(R.id.cyl_visibility_observations, owner, view) {
            view.removeOnAttachStateChangeListener(attachListener)
            if (view.viewTreeObserver.isAlive) {
                view.viewTreeObserver.removeOnScrollChangedListener(scrollListener)
                view.viewTreeObserver.removeOnGlobalLayoutListener(layoutListener)
            }
        }
        view.addOnAttachStateChangeListener(attachListener)
        if (view.isAttachedToWindow) {
            view.viewTreeObserver.addOnScrollChangedListener(scrollListener)
            view.viewTreeObserver.addOnGlobalLayoutListener(layoutListener)
            check()
        }
    }

    /**
     * Reports `didTouchOutside` on [owner]'s controller when a touch begins in [window] outside [view] (`dispatchTouchEvent`,
     * `ACTION_DOWN`). The window's callback is wrapped once and every event is passed on unchanged. UNVERIFIED on a device.
     */
    fun observeTouchOutside(owner: Any, view: View, window: Window) {
        val controller = controllerOf(owner)
        val watchers = touchWatchers.getOrPut(view) { mutableListOf() }
        if (controller !in watchers) watchers.add(controller)
        if (wrappedWindows.put(window, true) == true) return
        val original = window.callback ?: return
        window.callback = object : Window.Callback by original {
            override fun dispatchTouchEvent(event: MotionEvent): Boolean {
                if (event.actionMasked == MotionEvent.ACTION_DOWN) touchBegan(window, event.rawX, event.rawY)
                return original.dispatchTouchEvent(event)
            }
        }
    }

    private fun touchBegan(window: Window, x: Float, y: Float) {
        val origin = IntArray(2)
        // A copy: a block may add or remove observations.
        for ((view, watchers) in touchWatchers.entries.toList().map { it.key to it.value.toList() }) {
            if (view.rootView !== window.decorView || !view.isShown) continue
            view.getLocationOnScreen(origin)
            val inside = x >= origin[0] && x < origin[0] + view.width && y >= origin[1] && y < origin[1] + view.height
            if (!inside) watchers.forEach { it.touchedOutside() }
        }
    }

    /** The app came back from the background and [activity] resumed: tell it and its resumed fragments. */
    private fun reportActivation(activity: Activity) {
        controllerOf(activity).appBecameActive()
        if (activity !is FragmentActivity) return
        fun walk(manager: FragmentManager) {
            for (f in manager.fragments) {
                if (!f.isResumed || f.isHidden) continue
                controllerOf(f).appBecameActive()
                walk(f.childFragmentManager)
            }
        }
        walk(activity.supportFragmentManager)
    }

    private fun snapshot(activity: Activity): ConfigSnapshot = snapshot(activity.resources.configuration)

    private fun snapshot(c: Configuration): ConfigSnapshot {
        val size = Size(c.screenWidthDp, c.screenHeightDp)
        val night = when (c.uiMode and Configuration.UI_MODE_NIGHT_MASK) {
            Configuration.UI_MODE_NIGHT_YES -> true
            Configuration.UI_MODE_NIGHT_NO -> false
            else -> null
        }
        return ConfigSnapshot(size, night, c.fontScale)
    }

    /** Reads the root window insets without installing an insets listener, so the app's own listener is never replaced. Replaceable in tests. */
    internal var insetsProvider: (View) -> Insets? = ::systemInsetsOf

    private fun insetsOf(view: View): Insets? = insetsProvider(view)

    private fun systemInsetsOf(view: View): Insets? {
        if (Build.VERSION.SDK_INT < 23) return null
        val i = view.rootWindowInsets ?: return null
        return Insets(i.systemWindowInsetTop, i.systemWindowInsetLeft, i.systemWindowInsetBottom, i.systemWindowInsetRight)
    }

    private val activityCallbacks = object : Application.ActivityLifecycleCallbacks {
        private val layoutListeners = WeakHashMap<Activity, ViewTreeObserver.OnGlobalLayoutListener>()

        override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
            synchronized(AndroidBinding) { activities[activity] = true }
            val controller = controllerOf(activity)
            controller.create(snapshot(activity))
            if (activity is FragmentActivity) {
                activity.supportFragmentManager.registerFragmentLifecycleCallbacks(fragmentCallbacks, true)
            }
        }

        override fun onActivityStarted(activity: Activity) {
            if (startedActivities++ == 0 && wasInBackground) {
                wasInBackground = false
                activating = true
            }
            val controller = controllerOf(activity)
            controller.start()
            val decor = activity.window.decorView
            val listener = ViewTreeObserver.OnGlobalLayoutListener {
                insetsOf(decor)?.let { controller.insetsChanged(it) }
                controller.layout()
            }
            layoutListeners[activity] = listener
            decor.viewTreeObserver.addOnGlobalLayoutListener(listener)
        }

        override fun onActivityResumed(activity: Activity) {
            val controller = controllerOf(activity)
            controller.resume()
            val decor = activity.window.decorView
            if (activating) {
                activating = false
                // Posted: the fragments resume after this callback.
                decor.post { reportActivation(activity) }
            }
            decor.viewTreeObserver.addOnPreDrawListener(object : ViewTreeObserver.OnPreDrawListener {
                override fun onPreDraw(): Boolean {
                    if (decor.viewTreeObserver.isAlive) decor.viewTreeObserver.removeOnPreDrawListener(this)
                    decor.post { controller.resumedAndDrawn() }
                    return true
                }
            })
        }

        override fun onActivityPaused(activity: Activity) = controllerOf(activity).pause()

        override fun onActivityStopped(activity: Activity) {
            layoutListeners.remove(activity)?.let { l ->
                val vto = activity.window.decorView.viewTreeObserver
                if (vto.isAlive) vto.removeOnGlobalLayoutListener(l)
            }
            controllerOf(activity).stop()
            if (startedActivities > 0) startedActivities--
            // A configuration change recreates the activity without leaving the foreground.
            if (startedActivities == 0 && !activity.isChangingConfigurations) wasInBackground = true
        }

        override fun onActivityDestroyed(activity: Activity) {
            controllerOf(activity).destroy()
            synchronized(AndroidBinding) { activities.remove(activity); controllers.remove(activity) }
        }

        override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) { /* no lifecycle event maps to it */ }
    }

    private val fragmentCallbacks = object : FragmentManager.FragmentLifecycleCallbacks() {
        override fun onFragmentAttached(fm: FragmentManager, f: Fragment, context: android.content.Context) =
            controllerOf(f).attach()

        override fun onFragmentViewCreated(fm: FragmentManager, f: Fragment, v: View, savedInstanceState: Bundle?) =
            controllerOf(f).create()

        override fun onFragmentStarted(fm: FragmentManager, f: Fragment) = controllerOf(f).start()

        override fun onFragmentResumed(fm: FragmentManager, f: Fragment) {
            val controller = controllerOf(f)
            controller.resume()
            f.view?.post { controller.resumedAndDrawn() }
        }

        override fun onFragmentPaused(fm: FragmentManager, f: Fragment) = controllerOf(f).pause()
        override fun onFragmentStopped(fm: FragmentManager, f: Fragment) = controllerOf(f).stop()
        override fun onFragmentDestroyed(fm: FragmentManager, f: Fragment) {
            controllerOf(f).destroy()
            synchronized(AndroidBinding) { controllers.remove(f) }
        }
    }

    private val componentCallbacks = object : ComponentCallbacks2 {
        override fun onConfigurationChanged(newConfig: Configuration) {
            val live = synchronized(AndroidBinding) { activities.keys.toList() }
            // The activity's own resources are not updated yet when the application callback runs (found on a device:
            // every change was reported one step late), so read the configuration the callback delivers.
            val snap = snapshot(newConfig)
            for (a in live) controllerOf(a).configurationChanged(snap)
        }

        override fun onTrimMemory(level: Int) {
            // UI_HIDDEN (20) means the app went to the background, not that memory is short.
            if (level < ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL || level == ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) return
            fire(level)
        }

        @Deprecated("Deprecated in Java")
        override fun onLowMemory() = fire(ComponentCallbacks2.TRIM_MEMORY_COMPLETE)

        private fun fire(level: Int) {
            val live = synchronized(AndroidBinding) { activities.keys.toList() }
            for (a in live) controllerOf(a).trimMemory(level)
        }
    }
}
