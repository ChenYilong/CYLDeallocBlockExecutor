package com.chenyilong.cyldeallocblockexecutor.binding

import java.lang.ref.ReferenceQueue
import java.lang.ref.WeakReference

/**
 * A map from an owner, held weakly, to a value. Owners are compared by identity, not `equals` / `hashCode`, as
 * `LifecycleRegistry` does: two equal data-class owners are two owners. An entry goes away on a later call once its owner is
 * collected. Not thread safe.
 */
internal class WeakIdentityMap<V> {
    private class Key(owner: Any, queue: ReferenceQueue<Any>?) : WeakReference<Any>(owner, queue) {
        private val hash = System.identityHashCode(owner)
        override fun hashCode() = hash
        override fun equals(other: Any?) = this === other || (other is Key && get() != null && get() === other.get())
    }

    private val queue = ReferenceQueue<Any>()
    private val map = HashMap<Key, V>()

    fun getOrPut(owner: Any, create: () -> V): V {
        expunge()
        return map[Key(owner, null)] ?: create().also { map[Key(owner, queue)] = it }
    }

    /** Stores [value] for [owner] and returns the value it replaces. */
    fun put(owner: Any, value: V): V? {
        expunge()
        val earlier = map.remove(Key(owner, null))
        map[Key(owner, queue)] = value
        return earlier
    }

    fun remove(owner: Any): V? {
        expunge()
        return map.remove(Key(owner, null))
    }

    private fun expunge() {
        while (true) map.remove(queue.poll() ?: return)
    }
}
