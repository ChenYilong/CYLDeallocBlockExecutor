package com.chenyilong.cyldeallocblockexecutor

import java.lang.ref.WeakReference

/**
 * Holds one object weakly inside a box that can be stored strongly: in a field, a map, a lambda.
 *
 * [target] is the object, or null once it is gone. Gone means collected by the garbage collector, or torn down: when the
 * object is an owner whose teardown blocks ran ([LifecycleRegistry.runDealloc]), the box reports null from then on, without
 * waiting for the garbage collector, as a `weak` reference does on iOS after `dealloc`.
 *
 * The box is a plain holder: it forwards nothing to the object, and it keeps the identity `equals` / `hashCode` of `Any`, so
 * it can be a member of a set or a key of a map for its whole life.
 */
class WeakObjectContainer<T : Any>(target: T) {
    private val ref = WeakReference(target)

    /** The object, or null once it was collected or torn down. */
    val target: T?
        get() {
            val o = ref.get() ?: return null
            return if (LifecycleRegistry.isTornDown(o)) null else o
        }

    /** True while [target] is an object. */
    val isAlive: Boolean get() = target != null

    /** True when the box holds [other] (by identity); false once the object is gone. */
    fun refersTo(other: Any?): Boolean = other != null && target === other
}
