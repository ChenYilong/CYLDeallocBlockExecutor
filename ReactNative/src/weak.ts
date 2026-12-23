/**
 * A `WeakRef`, or without one (a Hermes without microtasks does not define it, which may be the case on RNOH: written,
 * unverified) a holder of a strong reference: the object is then kept as long as the holder.
 */
export function cylWeakRef<T extends object>(object: T): { deref(): T | undefined } {
  return typeof WeakRef === 'function' ? new WeakRef(object) : { deref: () => object };
}

const tornDown = new WeakSet<object>();

// Without WeakRef only: the one cell that every container of an object reads through. The key is weak and teardown empties
// the cell, so a torn-down object can be collected without anyone reading a container; a remount fills it again.
interface Cell {
  value: object | undefined;
  deref(): object | undefined;
}
const cells = new WeakMap<object, Cell>();

function cellOf(object: object): Cell {
  let cell = cells.get(object);
  if (cell === undefined) {
    cell = { value: tornDown.has(object) ? undefined : object, deref() { return this.value; } };
    cells.set(object, cell);
  }
  return cell;
}

/** For the registry: marks `owner` as torn down. */
export function markTornDown(owner: object): void {
  tornDown.add(owner);
  const cell = cells.get(owner);
  if (cell !== undefined) cell.value = undefined;
}

/** For the registry: marks `owner` as mounted again, after a teardown. */
export function markAlive(owner: object): void {
  tornDown.delete(owner);
  const cell = cells.get(owner);
  if (cell !== undefined) cell.value = owner;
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
  private readonly ref: { deref(): T | undefined };

  constructor(object: T) {
    this.ref = typeof WeakRef === 'function' ? new WeakRef(object) : (cellOf(object) as { deref(): T | undefined });
  }

  /** The object, or `undefined` once it was collected or torn down. */
  get target(): T | undefined {
    const o = this.ref.deref();
    return o === undefined || tornDown.has(o) ? undefined : o;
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
