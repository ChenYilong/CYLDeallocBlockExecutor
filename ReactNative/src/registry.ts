import { LifecycleCenter } from './center.ts';
import { LifecycleLog } from './log.ts';
import { allTimings } from './types.ts';
import { WeakObjectContainer, cylWeakRef, markAlive, markTornDown } from './weak.ts';
import type { LifecycleCallback, LifecycleEvent, LifecycleInfo, LifecycleTiming } from './types.ts';

interface Entry {
  identifier: number;
  callback: LifecycleCallback<any>;
  event: LifecycleEvent | null; // null: a teardown block or a custom event
  custom: string | undefined; // set: a custom event block
  timing: LifecycleTiming;
  invokeOnce: boolean;
  key: string | undefined;
  fired: boolean;
  cancelled: boolean;
}

type Kind = 'lifecycle' | 'custom' | 'dealloc';
const kindOf = (e: Entry): Kind => {
  if (e.event !== null) return 'lifecycle';
  return e.custom !== undefined ? 'custom' : 'dealloc';
};

/** Options of `addCustomCallback`. A named interface (not an inline type), so ArkTS accepts an object literal for it. */
export interface CustomOptions {
  invokeOnce?: boolean;
  key?: string;
}

/** Options of `addDeallocCallback`. */
export interface DeallocOptions {
  key?: string;
}

export interface AddOptions {
  timing?: LifecycleTiming;
  invokeOnce?: boolean;
  key?: string;
}

const registries = new WeakMap<object, LifecycleRegistry>();

/**
 * One registry per owner: the lifecycle blocks and the teardown blocks.
 *
 * The iOS rules (see `docs/Lifecycle-Callbacks.md`): one identifier counter for
 * every block; blocks run in identifier order from a snapshot, so a block can
 * add or cancel blocks (except that a teardown block can no longer be
 * cancelled once teardown has started); adding with a key replaces the block added before under
 * that key (the new block starts unfired; keys are separate for lifecycle and
 * teardown blocks); keyed blocks belong to their key holder: cancel-all and
 * re-arm by event skip them. No lock: JavaScript runs one thread.
 */
export class LifecycleRegistry {
  /** The registry of `owner`, created on first use. */
  static of(owner: object): LifecycleRegistry {
    let r = registries.get(owner);
    if (!r) {
      r = new LifecycleRegistry(owner);
      registries.set(owner, r);
    }
    return r;
  }

  private readonly owner: { deref(): object | undefined };
  private entries: Entry[] = [];
  private nextIdentifier = 1;
  private readonly manual = new Set<string>();
  private readonly performDepth = new Map<LifecycleEvent, number>();
  private forwards: { target: { deref(): LifecycleRegistry | undefined }; events: Set<LifecycleEvent> | undefined; toHost: boolean }[] = [];

  private readonly weakObjects = new Map<string, WeakObjectContainer<object>>();
  private tornDown = false;
  /** Without WeakRef only: what forwards to this registry hold. Emptied at teardown, so the torn-down owner can be collected. */
  private cell: { value: LifecycleRegistry | undefined; deref(): LifecycleRegistry | undefined } | undefined;

  /** Called when a block is added for `event` (the controller attaches its sources lazily). */
  onRegister: ((event: LifecycleEvent) => void) | undefined;

  /** The controller sets this once its automatic hooks fire `beforeSuper` / `afterSuper`. */
  hookInstalled = false;

  constructor(owner: object) {
    this.owner = cylWeakRef(owner);
  }

  hasBlocksFor(event: LifecycleEvent): boolean {
    return this.entries.some((e) => e.event === event && !e.cancelled);
  }

  get blockCount(): number {
    return this.entries.filter((e) => !e.cancelled).length;
  }

  /** Removes the entries that match and marks them cancelled, so a running snapshot skips them. */
  private drop(match: (e: Entry) => boolean): void {
    for (const e of this.entries) if (match(e)) e.cancelled = true;
    this.entries = this.entries.filter((e) => !e.cancelled);
  }

  private removeKey(key: string | undefined, kind: Kind): void {
    if (key === undefined) return;
    this.drop((e) => e.key === key && kindOf(e) === kind);
  }

  // weak objects

  /** True once the teardown blocks ran (`runDealloc`): a `WeakObjectContainer` of the owner then reports no object. */
  get isTornDown(): boolean {
    return this.tornDown;
  }

  /** For a controller that mounts the same owner again after a teardown: the owner counts as alive again. */
  markMounted(): void {
    this.tornDown = false;
    if (this.cell !== undefined) this.cell.value = this;
    const owner = this.owner.deref();
    if (owner !== undefined) markAlive(owner);
  }

  /**
   * Stores `object` under `key` without keeping it alive (a delegate, a parent, a partner object); `undefined` removes the
   * key. The registry forgets every key when the owner is torn down.
   */
  setWeakObject(key: string, object: object | undefined): void {
    if (object === undefined) this.weakObjects.delete(key);
    else this.weakObjects.set(key, new WeakObjectContainer(object));
  }

  /** The object stored under `key`, or `undefined` when there is none or it is gone (collected or torn down). */
  weakObject<T extends object = object>(key: string): T | undefined {
    const box = this.weakObjects.get(key);
    if (box === undefined) return undefined;
    const object = box.target;
    if (object === undefined) this.weakObjects.delete(key);
    return object as T | undefined;
  }

  // lifecycle blocks

  /** Adds a block for `event`; returns its identifier. */
  addLifecycleCallback<T = any>(
    event: LifecycleEvent,
    callback: LifecycleCallback<T>,
    options: AddOptions = {},
  ): number {
    this.removeKey(options.key, 'lifecycle');
    const identifier = this.nextIdentifier++;
    this.entries.push({
      identifier,
      callback,
      event,
      custom: undefined,
      timing: options.timing ?? 'afterSuper',
      invokeOnce: options.invokeOnce ?? false,
      key: options.key,
      fired: false,
      cancelled: false,
    });
    this.onRegister?.(event);
    return identifier;
  }

  /** Cancels one block by `identifier` or by `key`; true when one was removed. */
  cancelLifecycleCallback(target: { identifier: number } | { key: string }): boolean {
    return this.cancelOne(target, false);
  }

  // custom events

  /** Adds a block for the custom event `name` (a name the app or another library posts); returns its identifier.
   *  Name it `<owner>.<moment>` (for example `test.sample.didHappen`): whoever posts a name owns and documents it; the library only routes names. */
  addCustomCallback<T = any>(name: string, callback: LifecycleCallback<T>, options: CustomOptions = {}): number {
    this.removeKey(options.key, 'custom');
    const identifier = this.nextIdentifier++;
    this.entries.push({
      identifier,
      callback,
      event: null,
      custom: name,
      timing: 'afterSuper',
      invokeOnce: options.invokeOnce ?? false,
      key: options.key,
      fired: false,
      cancelled: false,
    });
    return identifier;
  }

  /** Runs the blocks of the custom event `name` (the owner's, then the global observers'), in identifier order. */
  postLifecycleEvent(name: string, userInfo?: Record<string, unknown>): void {
    this.post(name, userInfo, false);
  }

  /**
   * A forwarded post runs the target's own blocks only: the source already told the global observers once, so an observer
   * never hears the same moment twice (once from the source, once from each target).
   */
  // `path`: the registries this delivery already passed through, so that a cycle of forwards ends.
  private post(name: string, userInfo: Record<string, unknown> | undefined, forwarded: boolean,
    path: readonly LifecycleRegistry[] = []): void {
    const owner = this.owner.deref();
    if (owner === undefined) return;
    const info: LifecycleInfo = { event: null, timing: 'afterSuper', customEvent: name, userInfo };
    const snapshot = this.entries
      .filter((e) => e.custom === name && !(e.invokeOnce && e.fired))
      .sort((a, b) => a.identifier - b.identifier);
    LifecycleLog.log(() => `${LifecycleLog.describe(owner)} posts ${name}: ${snapshot.length} block(s)`);
    for (const e of snapshot) {
      if (e.cancelled || (e.invokeOnce && e.fired)) continue;
      if (e.invokeOnce) e.fired = true;
      e.callback(owner, e.identifier, { ...info });
    }
    const passed = [...path, this];
    for (const f of this.liveForwards(undefined)) if (!passed.includes(f)) f.post(name, userInfo, true, passed);
    if (!forwarded) LifecycleCenter.dispatch(owner, null, name, 'afterSuper', info);
  }

  // forwarding

  /**
   * Forwards the events fired on this owner to `target`'s registry (all events, or the given set), as an object that is
   * not a view gets the events of the view that shows it. The target is held weakly; forwarding to the same target again
   * replaces the earlier forward. Posted custom events are forwarded too. A target that was torn down hears nothing until
   * it is mounted again (`markMounted`).
   */
  forwardLifecycleEvents(target: LifecycleRegistry, events?: readonly LifecycleEvent[]): void {
    this.addForward(target, target.forwardRef(), events, false);
  }

  /**
   * @internal The forward of a web page to its host (`WebPageController`). It also reaches a torn-down host: a host that is
   * torn down before the web view is destroyed still hears the last `webPageDidLeave`.
   */
  forwardToHost(host: LifecycleRegistry, events: readonly LifecycleEvent[]): void {
    this.addForward(host, cylWeakRef(host), events, true);
  }

  /** What a forward holds this registry through: a `WeakRef`, or without one the registry's own cell. */
  private forwardRef(): { deref(): LifecycleRegistry | undefined } {
    if (typeof WeakRef === 'function') return new WeakRef<LifecycleRegistry>(this);
    if (this.cell === undefined) {
      // An object with its own deref, not a closure: a closure made where the target is in scope would keep it alive.
      this.cell = { value: this.tornDown ? undefined : this, deref() { return this.value; } };
    }
    return this.cell;
  }

  private addForward(
    target: LifecycleRegistry,
    ref: { deref(): LifecycleRegistry | undefined },
    events: readonly LifecycleEvent[] | undefined,
    toHost: boolean,
  ): void {
    // An emptied cell has no target to compare: it is the same object every time, so compare the holder too.
    this.forwards = this.forwards.filter((f) => f.target !== ref && f.target.deref() !== target);
    this.forwards.push({ target: ref, events: events ? new Set(events) : undefined, toHost });
  }

  private liveForwards(event: LifecycleEvent | undefined): LifecycleRegistry[] {
    const live: LifecycleRegistry[] = [];
    // A collected target is gone for good. An emptied cell (no WeakRef) stays, for a remount of its owner.
    if (typeof WeakRef === 'function') this.forwards = this.forwards.filter((f) => f.target.deref() !== undefined);
    for (const f of this.forwards) {
      const t = f.target.deref();
      if (t === undefined || (t.isTornDown && !f.toHost)) continue;
      if (event === undefined || f.events === undefined || f.events.has(event)) live.push(t);
    }
    return live;
  }

  /** Cancels the blocks of `event` (and `timing` when given) that have no key. */
  cancelAllLifecycleCallbacks(event: LifecycleEvent, timing?: LifecycleTiming): void {
    this.drop((e) => e.event === event && e.key === undefined && (timing === undefined || e.timing === timing));
  }

  /** Lets the invoke-once blocks of `event` without a key run once more. */
  rearmLifecycleCallbacks(event: LifecycleEvent, timing?: LifecycleTiming): void {
    for (const e of this.entries) {
      if (e.event === event && e.key === undefined && (timing === undefined || e.timing === timing)) {
        e.fired = false;
      }
    }
  }

  /** Re-arms the one block added under `key`. */
  rearmLifecycleCallback(key: string): void {
    for (const e of this.entries) {
      if (kindOf(e) !== 'dealloc' && e.key === key) e.fired = false;
    }
  }

  // teardown blocks

  /** Adds a teardown block: it runs once, when the owner is torn down. */
  addDeallocCallback<T = any>(callback: LifecycleCallback<T>, options: DeallocOptions = {}): number {
    this.removeKey(options.key, 'dealloc');
    const identifier = this.nextIdentifier++;
    this.entries.push({
      identifier,
      callback,
      event: null,
      custom: undefined,
      timing: 'end',
      invokeOnce: false,
      key: options.key,
      fired: false,
      cancelled: false,
    });
    return identifier;
  }

  cancelDeallocCallback(target: { identifier: number } | { key: string }): boolean {
    return this.cancelOne(target, true);
  }

  /** Cancels the teardown blocks that have no key. */
  cancelAllDeallocCallbacks(): void {
    this.drop((e) => kindOf(e) === 'dealloc' && e.key === undefined);
  }

  private cancelOne(target: { identifier: number } | { key: string }, dealloc: boolean): boolean {
    const hit = this.entries.find(
      (e) =>
        (kindOf(e) === 'dealloc') === dealloc &&
        ('identifier' in target ? e.identifier === target.identifier : e.key === target.key),
    );
    if (!hit) return false;
    hit.cancelled = true;
    this.entries = this.entries.filter((e) => e !== hit);
    return true;
  }

  /** Runs the teardown blocks in identifier order, once. The owner calls this when it is torn down. */
  runDealloc(): void {
    const owner = this.owner.deref();
    if (owner === undefined) return;
    LifecycleCenter.endScrollingAtTeardown(owner);
    const snapshot = this.entries.filter((e) => kindOf(e) === 'dealloc').sort((a, b) => a.identifier - b.identifier);
    this.entries = this.entries.filter((e) => kindOf(e) !== 'dealloc');
    LifecycleLog.log(() => `teardown ${LifecycleLog.describe(owner)}: ${snapshot.length} block(s)`);
    for (const e of snapshot) {
      if (e.cancelled) continue;
      e.callback(owner, e.identifier, { event: null, timing: 'end', isDealloc: true });
    }
    this.weakObjects.clear();
    this.tornDown = true;
    if (this.cell !== undefined) this.cell.value = undefined;
    markTornDown(owner);
    LifecycleCenter.dispatchDealloc(LifecycleLog.describe(owner));
  }

  // dispatch

  /** Declares that the owner dispatches `events` itself, for `timings` (all by default). */
  setManualLifecycleDispatch(
    manual: boolean,
    events: readonly LifecycleEvent[],
    timings: readonly LifecycleTiming[] = allTimings,
  ): void {
    for (const e of events) {
      for (const t of timings) {
        if (manual) this.manual.add(`${e}/${t}`);
        else this.manual.delete(`${e}/${t}`);
      }
    }
  }

  isManual(event: LifecycleEvent, timing: LifecycleTiming): boolean {
    return this.manual.has(`${event}/${timing}`);
  }

  /** True when the controller's automatic hook fires this (event, timing). */
  isAutomatic(event: LifecycleEvent, timing: LifecycleTiming): boolean {
    return this.hookInstalled && timing !== 'end' && !this.isManual(event, timing);
  }

  /** Fires the blocks of one (event, timing) for the automatic hooks; skips a timing declared manual. */
  fireAutomatic(event: LifecycleEvent, timing: LifecycleTiming, info: Partial<LifecycleInfo> = {}): void {
    if (this.isManual(event, timing)) return;
    this.fire(event, timing, info);
  }

  /** Fires the blocks of one (event, timing) by hand. The event must be declared manual first. */
  invokeLifecycleCallbacks(event: LifecycleEvent, timing: LifecycleTiming, info: Partial<LifecycleInfo> = {}): void {
    if (!this.isManual(event, timing)) {
      throw new Error(`declare ${event} / ${timing} manual with setManualLifecycleDispatch first`);
    }
    this.fire(event, timing, info);
  }

  /**
   * Runs `callSuper`, then `body`, with the timings around them. With the
   * controller's hook the automatic timings come from the hook; this method
   * adds `end` after `body`, at the outermost level only and not when `end` is
   * declared manual. For an owner without a hook all three timings fire from
   * the outermost call.
   */
  performLifecycle(
    event: LifecycleEvent,
    parts: { callSuper: () => void; body: () => void; info?: Partial<LifecycleInfo> },
  ): void {
    const depth = this.performDepth.get(event) ?? 0;
    const outermost = depth === 0;
    this.performDepth.set(event, depth + 1);
    try {
      if (!this.hookInstalled && outermost) this.fireAutomatic(event, 'beforeSuper', parts.info);
      parts.callSuper();
      if (!this.hookInstalled && outermost) this.fireAutomatic(event, 'afterSuper', parts.info);
      parts.body();
      if (outermost) this.fireAutomatic(event, 'end', parts.info);
    } finally {
      this.performDepth.set(event, depth);
    }
  }

  private fire(event: LifecycleEvent, timing: LifecycleTiming, info: Partial<LifecycleInfo>, forwarded = false,
    path: readonly LifecycleRegistry[] = []): void {
    const owner = this.owner.deref();
    if (owner === undefined) return;
    const snapshot = this.entries
      .filter((e) => e.event === event && e.timing === timing && !(e.invokeOnce && e.fired))
      .sort((a, b) => a.identifier - b.identifier);
    LifecycleLog.log(() => `${LifecycleLog.describe(owner)} ${event}/${timing}: ${snapshot.length} block(s)`);
    for (const e of snapshot) {
      if (e.cancelled || (e.invokeOnce && e.fired)) continue;
      if (e.invokeOnce) e.fired = true;
      e.callback(owner, e.identifier, { ...info, event, timing });
    }
    const full: LifecycleInfo = { ...info, event, timing };
    const passed = [...path, this];
    for (const t of this.liveForwards(event)) if (!passed.includes(t)) t.fire(event, timing, info, true, passed);
    if (!forwarded) LifecycleCenter.dispatch(owner, event, undefined, timing, full);
  }
}
