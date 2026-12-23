import { LifecycleRegistry } from './registry';
import type { Insets, LifecycleEvent, LifecycleInfo } from './types';

export interface Rect {
  width: number;
  height: number;
}

/** A touch start: ArkUI's `TouchEvent` carries `timestamp` and `target`. */
export interface TouchStart {
  timestamp?: number;
  target?: unknown;
}

interface LiveController {
  appDidBecomeActive(): void;
  rootTouchStart(event?: TouchStart): void;
}

/** The live controllers: the host's app-level calls reach all of them. */
const live: Set<LiveController> = new Set<LiveController>();

/** How long an activation waits for the page's show handler (the order of app show and page show is not relied on). */
const ACTIVATION_WAIT_MS = 500;

/** Call once each time the app returns to the foreground. */
export function applicationDidBecomeActive(): void {
  for (const controller of Array.from(live)) controller.appDidBecomeActive();
}

/** Call from the touch-start handler of the page's root: every live owner that did not see this touch hears `didTouchOutside`. */
export function dispatchTouchStart(event?: TouchStart): void {
  for (const controller of Array.from(live)) controller.rootTouchStart(event);
}

/**
 * Fires the lifecycle events of an ArkUI page or component from the callbacks
 * ArkUI already calls (push model, like the Android controller): the page's
 * handlers forward to this controller, so no event needs code in the handler
 * itself beyond one call.
 *
 * Mapping (iOS event: ArkUI source):
 * - `willMoveToParent`, `viewDidLoad`, `didMoveToParent`: `aboutToAppear()`;
 * - `viewWillAppear`, `viewIsAppearing`, `viewDidAppear`: `onPageShow()`
 *   (ArkUI has no separate transition end, so the three fire back to back,
 *   `animated` false);
 * - `viewWillDisappear`, `viewDidDisappear`: `onPageHide()`;
 * - `viewDidLayoutSubviews`: `onAreaChange(old, new)` of the root component;
 *   `viewWillTransition`: the same call when the size changed;
 * - `viewSafeAreaInsetsDidChange`: `avoidAreaChanged(insets)` (window avoid
 *   areas, system bars and cutout);
 * - `traitCollectionDidChange`: `colorModeChanged(mode)`;
 * - `didReceiveMemoryWarning`: `memoryLevel(level)` from `UIAbility.onMemoryLevel`;
 * - teardown blocks: `aboutToDisappear()`.
 * - `viewWillLayoutSubviews`, `viewLayoutMarginsDidChange`: no source.
 * - design v5: `windowAttached()` / `windowDetached()` (`onAttach` / `onDetach`) fire the window moves;
 *   `visibleAreaChanged(visible)` (`onVisibleAreaChange`) and `onPageShow` / `onPageHide` fire
 *   `didEnterScreen` / `didLeaveScreen` on transitions; `scrollStarted()` / `scrollStopped()`
 *   (`onScrollStart` / `onScrollStop`) fire the scroll events (ArkUI has no drag-end event, so a stop
 *   is a drag end without deceleration and the end of scrolling).
 */
export class LifecycleController<T extends object> {
  readonly registry: LifecycleRegistry;
  private readonly owner: T;
  private attached = false;
  private detached = false;
  private shown = false;
  private lastSize: Rect | undefined;
  private lastInsets: Insets | undefined;
  private lastColorMode: string | undefined;
  private onScreen = false;
  private covered = false;
  private touchInside: number | undefined;
  private activationTimer: Object | undefined;

  constructor(owner: T) {
    this.owner = owner;
    this.registry = LifecycleRegistry.of(owner);
    this.registry.hookInstalled = true;
    live.add(this);
  }

  /** True once `aboutToDisappear()` ran: the teardown blocks are done and new ones never run. */
  get isDetached(): boolean {
    return this.detached;
  }

  private around(event: LifecycleEvent, info: Partial<LifecycleInfo> = {}): void {
    this.registry.fireAutomatic(event, 'beforeSuper', info);
    this.registry.fireAutomatic(event, 'afterSuper', info);
  }

  /** `onAttach()` of the component: it joined the window. */
  windowAttached(window?: unknown): void {
    this.around('willMoveToWindow', { window: window ?? null });
    this.around('didMoveToWindow', { window: window ?? null });
  }

  /** `onDetach()` of the component: it left the window. */
  windowDetached(): void {
    this.around('willMoveToWindow', { window: null });
    this.around('didMoveToWindow', { window: null });
    this.setScreenVisible(false);
  }

  /** `onVisibleAreaChange`: the component is (not) visible enough on screen. */
  visibleAreaChanged(visible: boolean): void {
    this.setScreenVisible(visible);
  }

  /** Fires `didEnterScreen` / `didLeaveScreen` on transitions only. */
  setScreenVisible(visible: boolean): void {
    if (this.onScreen === visible || this.detached) return;
    this.onScreen = visible;
    this.around(visible ? 'didEnterScreen' : 'didLeaveScreen');
    if (visible && this.activationTimer !== undefined) {
      this.clearActivation();
      this.around('appDidBecomeActiveOnScreen');
    }
  }

  /** `onScrollStart` of the scrollable component. */
  scrollStarted(scrollView?: unknown): void {
    this.around('scrollWillBeginDragging', { scrollView });
  }

  /** `onScrollStop` of the scrollable component. */
  scrollStopped(scrollView?: unknown): void {
    this.around('scrollDidEndDragging', { scrollView, willDecelerate: false });
    this.around('scrollDidEndScrolling', { scrollView });
  }

  /** `aboutToAppear()` of the page or component. */
  aboutToAppear(): void {
    if (this.attached) return;
    this.attached = true;
    // A second controller for an owner that was torn down: it hears forwarded events again.
    this.registry.markMounted();
    this.around('willMoveToParent', { parentAttached: true });
    this.around('viewDidLoad');
    this.around('didMoveToParent', { parentAttached: true });
  }

  /** `onPageShow()`. Fires only when the page was hidden or never shown. */
  onPageShow(): void {
    if (this.shown || this.detached) return;
    this.shown = true;
    this.covered = false;
    this.around('viewWillAppear', { animated: false });
    this.around('viewIsAppearing');
    this.around('viewDidAppear', { animated: false });
    this.setScreenVisible(true);
  }

  /** `onPageHide()`. */
  onPageHide(): void {
    if (!this.shown) return;
    this.shown = false;
    this.covered = true;
    this.around('viewWillDisappear', { animated: false });
    this.around('viewDidDisappear', { animated: false });
    this.setScreenVisible(false);
  }

  /** `aboutToDisappear()`: move events, then the teardown blocks. */
  aboutToDisappear(): void {
    if (this.detached) return;
    this.onPageHide();
    this.detached = true;
    live.delete(this);
    this.clearActivation();
    this.around('willMoveToParent', { parentAttached: false });
    this.around('didMoveToParent', { parentAttached: false });
    this.registry.runDealloc();
  }

  /** The app returned to the foreground: fires `appDidBecomeActiveOnScreen` if the owner is, or is about to be, on screen. */
  appDidBecomeActive(): void {
    if (this.detached) return;
    this.clearActivation();
    if (this.onScreen) {
      this.around('appDidBecomeActiveOnScreen');
      return;
    }
    this.activationTimer = setTimeout(() => this.clearActivation(), ACTIVATION_WAIT_MS);
  }

  private clearActivation(): void {
    if (this.activationTimer !== undefined) clearTimeout(this.activationTimer as number);
    this.activationTimer = undefined;
  }

  /** The touch-start handler of the owner's component: this touch is inside the owner. */
  ownerTouchStart(event?: TouchStart): void {
    this.touchInside = event?.timestamp;
  }

  /** Called by `dispatchTouchStart`. A hidden owner hears nothing. */
  rootTouchStart(event?: TouchStart): void {
    const inside = this.touchInside !== undefined && this.touchInside === event?.timestamp;
    this.touchInside = undefined;
    if (inside || this.covered || this.detached) return;
    this.around('didTouchOutside', { touchedView: event?.target });
  }

  /** `onAreaChange(oldValue, newValue)` of the root component. */
  onAreaChange(_old: Rect, area: Rect): void {
    const size = { width: area.width, height: area.height };
    const resized = this.lastSize?.width !== size.width || this.lastSize?.height !== size.height;
    this.lastSize = size;
    if (resized) this.around('viewWillTransition', { size });
    this.around('viewDidLayoutSubviews');
  }

  /** The window avoid areas changed (system bars, cutout, keyboard excluded). */
  avoidAreaChanged(insets: Insets): void {
    const p = this.lastInsets;
    if (p?.top === insets.top && p.left === insets.left && p.bottom === insets.bottom && p.right === insets.right) return;
    this.lastInsets = insets;
    this.around('viewSafeAreaInsetsDidChange', { previousInsets: p });
  }

  /** The color mode changed (`light` / `dark`), for example from `onConfigurationUpdate`. */
  colorModeChanged(mode: string): void {
    const previousColorScheme = this.lastColorMode;
    if (previousColorScheme === mode) return;
    this.lastColorMode = mode;
    if (previousColorScheme !== undefined) this.around('traitCollectionDidChange', { previousColorScheme });
  }

  /** `UIAbility.onMemoryLevel(level)`: only the critical level is a memory warning. */
  memoryLevel(level: number, criticalLevel = 2): void {
    if (level >= criticalLevel) this.around('didReceiveMemoryWarning');
  }
}
