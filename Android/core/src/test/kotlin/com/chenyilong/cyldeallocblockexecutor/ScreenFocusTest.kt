package com.chenyilong.cyldeallocblockexecutor

import kotlin.test.Test
import kotlin.test.assertEquals

// JVM only, no device or emulator run.
class ScreenFocusTest {
    @Test fun appDidBecomeActiveOnScreenFiresOncePerActivation() {
        val c = LifecycleController(Any())
        var n = 0
        c.registry.addLifecycleCallback<Any>(LifecycleEvent.appDidBecomeActiveOnScreen) { _, _, _ -> n++ }
        c.screenVisible(true)
        c.appBecameActive()
        assertEquals(1, n)
        c.screenVisible(false)
        c.appBecameActive()
        assertEquals(1, n)
        c.screenVisible(true)
        assertEquals(2, n)
        c.screenVisible(false)
        c.screenVisible(true)
        assertEquals(2, n)
    }

    @Test fun didTouchOutsideFiresUntilDestroyed() {
        val c = LifecycleController(Any())
        var n = 0
        c.registry.addLifecycleCallback<Any>(LifecycleEvent.didTouchOutside) { _, _, _ -> n++ }
        c.touchedOutside()
        c.destroy()
        c.touchedOutside()
        assertEquals(1, n)
    }
}
