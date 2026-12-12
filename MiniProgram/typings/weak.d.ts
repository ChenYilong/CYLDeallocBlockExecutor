/**
 * Holds one object weakly inside a box that can be stored strongly: in a field, a map, a closure.
 *
 * `target` is the object, or `undefined` once it is gone: collected by the garbage collector, or torn down (the teardown
 * blocks of the object ran, `LifecycleRegistry.runDealloc`). The box forwards nothing to the object.
 */
export declare class WeakObjectContainer<T extends object = object> {
    constructor(object: T);
    /** The object, or `undefined` once it was collected or torn down. */
    get target(): T | undefined;
    /** True while `target` is an object. */
    get isAlive(): boolean;
    /** True when the box holds `object` (by identity); false once the object is gone. */
    refersTo(object: object): boolean;
}
