// WeakRef is not guaranteed on every Mini Program JS engine: without it the object is held strongly until it is torn down.
const cylWeakRef = (o) => (typeof WeakRef === 'function' ? new WeakRef(o) : { deref: () => o });

const tornDown = new WeakSet();

/** For the registry: marks `owner` as torn down. */
function markTornDown(owner) {
  tornDown.add(owner);
}

/**
 * Holds one object weakly inside a box that can be stored strongly: in a field, a map, a closure.
 *
 * `target` is the object, or `undefined` once it is gone. Gone means collected by the garbage collector, or torn down: when
 * the object is an owner whose teardown blocks ran (`LifecycleRegistry.runDealloc`, from `onUnload`), the box reports
 * `undefined` from then on, without waiting for the garbage collector, as a `weak` reference does on iOS after `dealloc`.
 * On an engine without `WeakRef` the box lets go of a torn-down object at the next read.
 *
 * The box is a plain holder: it forwards nothing to the object, and its own identity never changes, so it can be a member of
 * a `Set` or a key of a `Map` for its whole life.
 */
class WeakObjectContainer {
  constructor(object) {
    this.ref = cylWeakRef(object);
    this.gone = false;
  }

  /** The object, or `undefined` once it was collected or torn down. */
  get target() {
    if (this.gone) return undefined;
    const o = this.ref.deref();
    if (o === undefined) return undefined;
    if (tornDown.has(o)) {
      // A page is torn down once (onUnload): drop the reference, which is a strong one on an engine without WeakRef.
      this.gone = true;
      this.ref = undefined;
      return undefined;
    }
    return o;
  }

  /** True while `target` is an object. */
  get isAlive() {
    return this.target !== undefined;
  }

  /** True when the box holds `object` (by identity); false once the object is gone. */
  refersTo(object) {
    return this.target === object;
  }
}

module.exports = { WeakObjectContainer, cylWeakRef, markTornDown };
