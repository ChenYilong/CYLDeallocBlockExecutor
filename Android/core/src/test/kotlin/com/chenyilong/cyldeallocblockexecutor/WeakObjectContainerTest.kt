package com.chenyilong.cyldeallocblockexecutor

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

class WeakObjectContainerTest {
    private data class Value(val v: Int)

    @Test fun aContainerGivesItsObjectAndKeepsItsOwnIdentity() {
        val a = Value(1)
        val box = WeakObjectContainer(a)
        assertSame(a, box.target)
        assertTrue(box.isAlive)
        assertTrue(box.refersTo(a))
        assertFalse(box.refersTo(Value(1)), "identity, not equals")
        assertFalse(box.refersTo(null))
        assertFalse(box == WeakObjectContainer(a), "two boxes of one object are two set members")
        assertTrue(box in setOf(box))
    }

    @Test fun aContainerOfATornDownOwnerReportsNoObjectAndStaysInItsSet() {
        val owner = Any()
        val box = WeakObjectContainer(owner)
        val set = hashSetOf(box)
        val r = LifecycleRegistry.of(owner)
        assertFalse(r.isTornDown)
        var seen: Any? = null
        r.addDeallocCallback<Any> { _, _, _ -> seen = box.target }
        r.runDealloc()
        assertSame(owner, seen, "still there while the teardown blocks run")
        assertTrue(r.isTornDown)
        assertNull(box.target)
        assertFalse(box.isAlive)
        assertFalse(box.refersTo(owner))
        assertTrue(box in set)
    }

    @Test fun anObjectWithoutARegistryIsNeverTornDown() {
        val a = Any()
        assertSame(a, WeakObjectContainer(a).target)
    }

    @Test fun weakObjectsByKeySetGetReplaceRemove() {
        val r = LifecycleRegistry.of(Any())
        val a = Value(1)
        val b = Value(2)
        assertNull(r.weakObject<Value>("delegate"))
        r.setWeakObject("delegate", a)
        assertSame(a, r.weakObject<Value>("delegate"))
        r.setWeakObject("delegate", b)
        assertSame(b, r.weakObject<Value>("delegate"))
        r.setWeakObject("delegate", null)
        assertNull(r.weakObject<Value>("delegate"))
    }

    @Test fun aWeakObjectOfAnotherTypeIsNullNotAClassCastException() {
        val r = LifecycleRegistry.of(Any())
        val a = Value(1)
        r.setWeakObject("delegate", a)
        assertNull(r.weakObject<String>("delegate"))
        assertNull(r.weakObject("delegate", String::class.java))
        assertSame(a, r.weakObject("delegate", Value::class.java))
        assertSame<Any?>(a, r.weakObject<Any>("delegate"))
    }

    @Test fun aWeakObjectThatWasTornDownIsGoneForItsHolder() {
        val holder = LifecycleRegistry.of(Any())
        val delegate = Any()
        holder.setWeakObject("delegate", delegate)
        LifecycleRegistry.of(delegate).runDealloc()
        assertNull(holder.weakObject<Any>("delegate"))
    }

    @Test fun theHolderForgetsItsWeakObjectsAtItsOwnTeardownAfterTheBlocks() {
        val r = LifecycleRegistry.of(Any())
        val delegate = Any()
        r.setWeakObject("delegate", delegate)
        var seen: Any? = null
        r.addDeallocCallback<Any> { _, _, _ -> seen = r.weakObject<Any>("delegate") }
        r.runDealloc()
        assertSame(delegate, seen)
        assertNull(r.weakObject<Any>("delegate"))
        assertEquals(0, r.blockCount)
    }
}
