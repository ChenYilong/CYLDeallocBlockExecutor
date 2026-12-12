const { LifecycleRegistry } = require('./registry');

/** The live controllers: the host's app-level calls reach all of them. */
const live = new Set();

/** How long an activation waits for the page's show handler (the order of app show and page show is not relied on). */
const ACTIVATION_WAIT_MS = 500;

/** Call once each time the app returns to the foreground. */
function applicationDidBecomeActive() {
  for (const controller of Array.from(live)) controller.appDidBecomeActive();
}

/** Call from the touch-start handler of the page's root: every live owner that did not see this touch hears `didTouchOutside`. */
function dispatchTouchStart(event) {
  for (const controller of Array.from(live)) controller.rootTouchStart(event);
}

/**
 * Fires the lifecycle events of a Mini Program Page or Component from the
 * callbacks the framework already calls (push model).
 *
 * Mapping (iOS event: Mini Program source):
 * - willMoveToParent, viewDidLoad, didMoveToParent: onLoad;
 * - viewWillAppear, viewIsAppearing: onShow; viewDidAppear: onReady the first
 *   time, straight after onShow later (onReady fires once per page);
 * - viewWillDisappear, viewDidDisappear: onHide;
 * - viewWillTransition: onResize(size); traitCollectionDidChange:
 *   themeChanged(theme) from wx.onThemeChange;
 * - didReceiveMemoryWarning: memoryWarning() from wx.onMemoryWarning;
 * - teardown blocks: onUnload.
 * - design v5: onLoad / onUnload fire the window moves; onShow / onHide and screenVisible(visible) (observeScreen(selector) wires an
 *   IntersectionObserver) fire didEnterScreen / didLeaveScreen on transitions; onPageScroll(event) fires the scroll events
 *   (no drag-end event exists: the first scroll event begins, a quiet period of scrollEndDelay ms ends);
 * - viewWillLayoutSubviews, viewDidLayoutSubviews, viewSafeAreaInsetsDidChange,
 *   viewLayoutMarginsDidChange: no source (the framework has no layout event
 *   and no insets event; safe area is read once with wx.getWindowInfo).
 */
class LifecycleController {
  constructor(owner) {
    this.owner = owner;
    this.registry = LifecycleRegistry.of(owner);
    this.registry.hookInstalled = true;
    this.shown = false;
    this.ready = false;
    this.detached = false;
    this.lastTheme = undefined;
    this.onScreen = false;
    this.covered = false;
    this.touchInside = undefined;
    this.activationTimer = undefined;
    live.add(this);
    this.scrolling = false;
    this.scrollTimer = undefined;
    /** Milliseconds without a scroll event that end scrolling. */
    this.scrollEndDelay = 150;
  }

  /** True once `onUnload()` ran: the teardown blocks are done and new ones never run. */
  get isDetached() {
    return this.detached;
  }

  around(event, info = {}) {
    this.registry.fireAutomatic(event, 'beforeSuper', info);
    this.registry.fireAutomatic(event, 'afterSuper', info);
  }

  onLoad() {
    if (this.loaded) return;
    this.loaded = true;
    this.around('willMoveToWindow', { window: this.owner });
    this.around('didMoveToWindow', { window: this.owner });
    this.around('willMoveToParent', { parentAttached: true });
    this.around('viewDidLoad');
    this.around('didMoveToParent', { parentAttached: true });
  }

  onShow() {
    if (this.shown || this.detached) return;
    this.shown = true;
    this.covered = false;
    this.around('viewWillAppear', { animated: false });
    this.around('viewIsAppearing');
    if (this.ready) {
      this.around('viewDidAppear', { animated: false });
      this.screenVisible(true);
    }
  }

  onReady() {
    if (this.ready || this.detached) return;
    this.ready = true;
    if (this.shown) {
      this.around('viewDidAppear', { animated: false });
      this.screenVisible(true);
    }
  }

  onHide() {
    if (!this.shown) return;
    this.shown = false;
    this.covered = true;
    this.around('viewWillDisappear', { animated: false });
    this.around('viewDidDisappear', { animated: false });
    this.screenVisible(false);
  }

  onUnload() {
    if (this.detached) return;
    this.onHide();
    this.detached = true;
    live.delete(this);
    this.clearActivation();
    if (this.scrollTimer !== undefined) clearTimeout(this.scrollTimer);
    this.around('willMoveToWindow', { window: null });
    this.around('didMoveToWindow', { window: null });
    this.around('willMoveToParent', { parentAttached: false });
    this.around('didMoveToParent', { parentAttached: false });
    this.registry.runDealloc();
  }

  /** Fires didEnterScreen / didLeaveScreen on transitions only (also from a wx.createIntersectionObserver callback). */
  screenVisible(visible) {
    if (this.onScreen === visible || this.detached) return;
    this.onScreen = visible;
    this.around(visible ? 'didEnterScreen' : 'didLeaveScreen');
    if (visible && this.activationTimer !== undefined) {
      this.clearActivation();
      this.around('appDidBecomeActiveOnScreen');
    }
  }

  /**
   * Reports the screen events of the node `selector` (inside the owner, like `createSelectorQuery`) from a `wx.createIntersectionObserver`:
   * `didEnterScreen` when any part of it is inside the viewport, `didLeaveScreen` when none is. `options.thresholds` (default `[0, 0.01]`)
   * and `options.margins` go to the observer. Returns a function that stops observing. `api` is `wx` (injected for tests).
   */
  observeScreen(selector, options = {}, api = typeof wx !== 'undefined' ? wx : undefined) {
    if (!api || typeof api.createIntersectionObserver !== 'function') return () => {}
    const observer = api.createIntersectionObserver(this.owner, { thresholds: options.thresholds || [0, 0.01] });
    observer.relativeToViewport(options.margins || {}).observe(selector, (result) => this.screenVisible(result.intersectionRatio > 0));
    return () => observer.disconnect();
  }

  /** The page or component `onPageScroll(event)`; there is no drag-end event, so a quiet period of `scrollEndDelay` ms ends scrolling. */
  onPageScroll(event) {
    if (this.detached) return;
    if (!this.scrolling) {
      this.scrolling = true;
      this.around('scrollWillBeginDragging', { scrollView: event });
    }
    if (this.scrollTimer !== undefined) clearTimeout(this.scrollTimer);
    this.scrollTimer = setTimeout(() => this.endScrolling(event), this.scrollEndDelay);
  }

  endScrolling(event) {
    if (!this.scrolling) return;
    this.scrolling = false;
    this.around('scrollDidEndDragging', { scrollView: event, willDecelerate: false });
    this.around('scrollDidEndScrolling', { scrollView: event });
  }

  /** The app returned to the foreground: fires `appDidBecomeActiveOnScreen` if the owner is, or is about to be, on screen. */
  appDidBecomeActive() {
    if (this.detached) return;
    this.clearActivation();
    if (this.onScreen) {
      this.around('appDidBecomeActiveOnScreen');
      return;
    }
    this.activationTimer = setTimeout(() => this.clearActivation(), ACTIVATION_WAIT_MS);
  }

  clearActivation() {
    if (this.activationTimer !== undefined) clearTimeout(this.activationTimer);
    this.activationTimer = undefined;
  }

  /** The touch-start handler of the owner's component: this touch is inside the owner. */
  ownerTouchStart(event) {
    this.touchInside = (event && (event.timestamp !== undefined ? event.timestamp : event.timeStamp));
  }

  /** Called by `dispatchTouchStart`. A hidden owner hears nothing. */
  rootTouchStart(event) {
    const inside = this.touchInside !== undefined && this.touchInside === (event && (event.timestamp !== undefined ? event.timestamp : event.timeStamp));
    this.touchInside = undefined;
    if (inside || this.covered || this.detached) return;
    this.around('didTouchOutside', { touchedView: event && event.target }); // NOSONAR: no `?.` here, WeChat DevTools drops a module that uses it (test/syntax.test.js)
  }

  onResize(size) {
    // The system's onResize / pageLifetimes.resize event nests the size: { deviceOrientation, size: { windowWidth, ... } }.
    if (size && size.size && typeof size.size === 'object') size = size.size; // NOSONAR: no `?.` here, WeChat DevTools drops a module that uses it (test/syntax.test.js)
    this.around('viewWillTransition', { size: { width: (size.windowWidth != null ? size.windowWidth : size.width), height: (size.windowHeight != null ? size.windowHeight : size.height) } });
  }

  themeChanged(theme) {
    const previousColorScheme = this.lastTheme;
    if (previousColorScheme === theme) return;
    this.lastTheme = theme;
    if (previousColorScheme !== undefined) this.around('traitCollectionDidChange', { previousColorScheme });
  }

  memoryWarning() {
    this.around('didReceiveMemoryWarning');
  }
}

/**
 * Wraps the options of `Page({...})` (Page only: a Component's `lifetimes` and
 * `pageLifetimes` are not wrapped, forward them to a controller by hand) so the controller sees every handler, then calls the original.
 * Returns the wrapped options; each page instance gets its controller as `this.cylController`.
 */
function withLifecycle(options) {
  const out = { ...options };
  const controllerOf = (page) => {
    if (!page.cylController) page.cylController = new LifecycleController(page);
    return page.cylController;
  };
  const wrap = (name, call) => {
    const original = options[name];
    out[name] = function (...args) {
      const controller = controllerOf(this);
      if (name === 'onLoad') call(controller, args);
      const result = original ? original.apply(this, args) : undefined;
      if (name !== 'onLoad') call(controller, args);
      return result;
    };
  };
  wrap('onLoad', (c) => c.onLoad());
  wrap('onShow', (c) => c.onShow());
  wrap('onReady', (c) => c.onReady());
  wrap('onHide', (c) => c.onHide());
  wrap('onUnload', (c) => c.onUnload());
  wrap('onResize', (c, a) => c.onResize(a[0] != null ? a[0] : {}));
  wrap('onPageScroll', (c, a) => c.onPageScroll(a[0] != null ? a[0] : {}));
  return out;
}

module.exports = { LifecycleController, withLifecycle, applicationDidBecomeActive, dispatchTouchStart };
