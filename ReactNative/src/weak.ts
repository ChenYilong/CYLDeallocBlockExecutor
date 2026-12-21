/**
 * A `WeakRef`, or without one (a Hermes without microtasks does not define it, which may be the case on RNOH: written,
 * unverified) a holder of a strong reference: the object is then kept as long as the holder.
 */
export function cylWeakRef<T extends object>(object: T): { deref(): T | undefined } {
  return typeof WeakRef === 'function' ? new WeakRef(object) : { deref: () => object };
}

const tornDown = new WeakSet<object>();

// Without WeakRef only: the containers that let go of a torn-down object, so that `markAlive` can give it back. The key is
// weak and no closure holds the object, so the object can be collected.
const released = new WeakMap<object, Set<(object: object) => void>>();

/** For the registry: marks `owner` as torn down. */
export function markTornDown(owner: object): void {
  tornDown.add(owner);
}

/** For the registry: marks `owner` as mounted again, after a teardown. */
export function markAlive(owner: object): void {
  tornDown.delete(owner);
  released.get(owner)?.forEach((restore) => restore(owner));
  released.delete(owner);
}

/**
 * Holds one object weakly inside a box that can be stored strongly: in a field, a map, a closure.
 *
 * `target` is the object, or `undefined` once it is gone. Gone means collected by the garbage collector, or torn down: when
 * the object is an owner whose teardown blocks ran (`LifecycleRegistry.runDealloc`), the box reports `undefined` from then on,
 * without waiting for the garbage collector, as a `weak` reference does on iOS after `dealloc`.
 *
 * The box is a plain holder: it forwards nothing to the object, and its own identity never changes, so it can be a member of
 * a `Set` or a key of a `Map` for its whole life.
 */
export class WeakObjectContainer<T extends object = object> {
  private ref: { deref(): T | undefined } | undefined;
  private readonly holdsStrongly: boolean;

  constructor(object: T) {
    this.holdsStrongly = typeof WeakRef !== 'function';
    this.ref = cylWeakRef(object);
  }

  /** The object, or `undefined` once it was collected or torn down. */
  get target(): T | undefined {
    const o = this.ref?.deref();
    if (o === undefined) return undefined;
    if (!tornDown.has(o)) return o;
    if (this.holdsStrongly) {
      // The holder is a strong reference: drop it, or the box would keep the torn-down object.
      this.ref = undefined;
      const boxes = released.get(o) ?? new Set<(object: object) => void>();
      boxes.add((object) => { this.ref = cylWeakRef(object as T); });
      released.set(o, boxes);
    }
    return undefined;
  }

  /** True while `target` is an object. */
  get isAlive(): boolean {
    return this.target !== undefined;
  }

  /** True when the box holds `object` (by identity); false once the object is gone. */
  refersTo(object: object): boolean {
    return this.target === object;
  }
}
