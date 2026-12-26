# React Native usage / React Native 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 包名 `cyl-dealloc-block-executor-react-native`（1.5.0、1.5.1 在 npm 上用的是旧名 `cyl-dealloc-block-executor`。发布的是 TypeScript 源码，`main` 指向 `src/index.ts`）：`npm install cyl-dealloc-block-executor-react-native`；Metro 是否直接编译 `node_modules` 里的 TypeScript 未在宿主应用里验证。核心 `registry` 与 `controller` 不依赖 `react-native`，只有 `native.ts` 引入 `react-native` 和 `react`。 | The package name is `cyl-dealloc-block-executor-react-native` (1.5.0 and 1.5.1 are on npm under the old name `cyl-dealloc-block-executor`. It ships the TypeScript source, `main` points to `src/index.ts`): `npm install cyl-dealloc-block-executor-react-native`; that Metro compiles TypeScript inside `node_modules` is not verified in a host app. The core `registry` and `controller` do not depend on `react-native`; only `native.ts` imports `react-native` and `react`. |

| 中文 | English |
|:--|:--|
| 仓库根目录没有 `package.json`，不能用 `github:` 直接安装。请先克隆仓库，再用 `file:` 依赖 `ReactNative/` 目录。npm 会建立软链接，因此 Metro 需要把该目录加入 `watchFolders`（未在宿主应用里验证）。 | The repository root has no `package.json`, so a `github:` dependency cannot install it. Clone the repository and depend on its `ReactNative/` folder with `file:`. npm links the folder, so Metro needs it in `watchFolders` (not tried in a host app). |

```json
{ "dependencies": { "cyl-dealloc-block-executor-react-native": "^1.6.1" } }
```

| 中文 | English |
|:--|:--|
| 上表的 `file:` 方式只在要用仓库里还没发布的改动时才需要。 | The `file:` way of the table above is needed only for changes of the repository that are not published yet. |

## Touch outside / 点击外部

| 中文 | English |
|:--|:--|
| `didTouchOutside` 需要两处接线（`useLifecycle` 来自 `src/native`）：把它返回的 `onTouchStart` 放到 owner 自己的视图上，并在应用根视图的 `onTouchStart` 里调用 `dispatchTouchStart(event)`。只放到根视图上，事件永远不会触发。 | `didTouchOutside` needs two wirings (`useLifecycle` comes from `src/native`): spread the `onTouchStart` it returns on the owner's own view, and call `dispatchTouchStart(event)` from `onTouchStart` of the app's root view. With `onTouchStart` on the root view only, the event never fires. |

## Basic use / 基本用法

| 中文 | English |
|:--|:--|
| `useLifecycle(owner)` 在组件挂载时开始、卸载时清理（兼容 StrictMode 的“挂载-卸载-挂载”）。事件来源：挂载 / 卸载、React Navigation 的 `focus` / `blur` / `transition*`、`onLayout`、`Dimensions`、`Appearance`、`AppState`（`memoryWarning` 仅 iOS；Android 上由宿主把 `onTrimMemory` 转发为设备事件 `cylMemoryWarning`，见 `ReactNative/example`；HarmonyOS（RNOH）监听其自带的 `memoryWarning`，已写、未验证）、安全区（需要注入）。 | `useLifecycle(owner)` starts on mount and cleans up on unmount (it handles StrictMode's mount, unmount, mount). Sources: mount / unmount, React Navigation `focus` / `blur` / `transition*`, `onLayout`, `Dimensions`, `Appearance`, `AppState` (`memoryWarning`: iOS only; on Android the host forwards `onTrimMemory` as the device event `cylMemoryWarning`, see `ReactNative/example`; on HarmonyOS (RNOH) its own `memoryWarning` is used: written, unverified), safe area (inject it). |
| 2026-12-25 在 iOS 27.2 模拟器上运行过内存警告：`didReceiveMemoryWarning` 触发（未在真机验证）。 | The memory warning was run on an iOS 27.2 simulator on 2026-12-25: `didReceiveMemoryWarning` fired (not on a device). |
| 限制：React 没有 `super`，`beforeSuper` 与 `afterSuper` 连续触发；`viewWillLayoutSubviews`、`viewLayoutMarginsDidChange` 为 N/A；Tab 导航不带动画时用 `navigationMode: 'immediate'`。 | Limits: React has no `super`, so `beforeSuper` and `afterSuper` fire back to back; `viewWillLayoutSubviews` and `viewLayoutMarginsDidChange` are N/A; use `navigationMode: 'immediate'` under tab navigators without animation. |

| 中文 | English |
|:--|:--|
| **`navigation` 与 `safeAreaInsets` 按引用比较**：每次渲染都要传同一个对象（React Navigation 传入的 `navigation` 是稳定的；自己构造的安全区来源请用 `useMemo`）。传入新对象会卸载并重新挂载控制器，在组件仍然挂载时就运行销毁块。 | **`navigation` and `safeAreaInsets` are compared by identity**: pass the same object on every render (React Navigation's `navigation` prop is stable; wrap a safe-area source you build in `useMemo`). A new object detaches and reattaches the controller, which runs the teardown blocks while the component is still mounted. |
| **添加时机**：挂载之后才添加的块会错过 `viewDidLoad` 与 `didMoveToParent`。请像下面这样在 `useLifecycle` 之前声明的 effect 里添加，并带上 key，避免 StrictMode 的二次挂载重复添加。 | **When to add blocks**: a block added after the mount misses `viewDidLoad` and `didMoveToParent`. Add them in an effect declared before `useLifecycle`, as below, with keys so StrictMode's second mount does not add them twice. |

```tsx
import { LifecycleRegistry } from 'cyl-dealloc-block-executor-react-native';
import { useLifecycle } from 'cyl-dealloc-block-executor-react-native/src/native';

function Screen({ navigation }) {
  const owner = useRef({}).current;
  // Declared BEFORE useLifecycle: effects run in order, so these blocks exist when the screen mounts.
  useEffect(() => {
    const registry = LifecycleRegistry.of(owner);
    registry.addLifecycleCallback('viewWillAppear', (o, id, info) => { /* ... */ }, { key: 'appear' });
    registry.addLifecycleCallback('traitCollectionDidChange', (o, id, info) => applyTheme(info.previousColorScheme), { key: 'theme' });
    registry.addDeallocCallback((o) => themeCenter.remove(o), { key: 'theme' });
  }, [owner]);

  const { onLayout } = useLifecycle(owner, { navigation });

  return <View onLayout={onLayout} />;
}
```

## Web page events (2026-12-17)

The lifecycle of the pages of a web view: every page that loads is its own owner object (`WebPage`), the events `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail` and `webPageDidLeave` fire with `info.webPage`, and what you registered on `page.document` (or a named `page.scope(name)`) is released when the page is left. The controller holds no web view type: your web view's callbacks call it. `webViewCallbacks` gives the four callbacks of `react-native-webview`'s `<WebView>`; use all four. At `e447699` it was tested on an Android emulator (not a device) on 2026-12-23 with `react-native-webview` 13, with two exceptions, both with SSL failures: the same address failing again was not reported (fixed, and passed a re-run on `0259c61`: 12 of 12 failures, 8 of 8 successful loads after them), and a page that navigates itself is not reported (below). The `0259c61` runs showed three more misses: an empty HTTP 500 (3 of 5), a failed load of another address while a slow page was loading (5 of 5) and a reload after a lost body (1 of 5). They were fixed from the recorded orders. At `4fc035f` (2026-12-24, same emulator) every reload after a lost connection was reported (10 of 10, 3 of them in the order missed on `0259c61`), as were a refused link clicked by script during a slow page (3 of 3), fast loads (10 of 10), and a repeated SSL failure with the good load after it. What the empty HTTP 500 still does is listed below. On iOS it was run on an iOS 27.2 simulator (not a device) on 2026-12-25 with `react-native-webview` 13.17.0 and React Native 0.88.0: loads, a redirect, a refused connection three times, `reload()`, a connection lost in the body, `pushState`, fragments and `history.back()`; results under "On iOS". The Android runs are recorded in [Test-Handoff.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Test-Handoff.md#round-20-hand-over-2026-12-18-master-0f6eb56), "Results"; the iOS run in [Lifecycle-Callbacks.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Lifecycle-Callbacks.md#item-3-2026-12-25-react-native-on-ios), "Item 3 (2026-12-25): React Native on iOS". A cleanup must not throw: the cleanups after it do not run. `webPageDidCommit` does not fire with `webViewCallbacks`: `react-native-webview` has no commit signal. It fires only when you call `pageCommitted()` yourself.

On Android:

- A fast load is reported at its end: `webPageDidStart` comes together with `webPageDidFinish`. Until then `currentPage` is the page before, already with the new address.
- A `pushState` or `replaceState` during a load can split the page in two. When a fast load changes its own address inline, the page left may report the first address of that load.
- A fragment change right after a `pushState`, a repeated identical fragment, and going back from a fragment to the address without it, may count as a load.
- A failed load of the address a `pushState` had set gives one page too many.
- A form or a redirect that loads the page's own address with another `#fragment` is taken for a fragment change and is not reported.
- After a cancelled or stopped load, a `pushState` to that address counts as a load, and a fast real load of it is reported as finished at its start.
- A load that fails after its document started (a reload of a slow page that fails, a connection lost in the body: 10 of 10 runs on `4fc035f`, 4 of 5 before) gives two pages, the first with a false `webPageDidFinish`. After such a failure of a reload, the next failure of that address gives one page too many as well (derived from the recorded orders, not measured).
- An empty HTTP 500 reported with `loading` true starts a page without a finish (2 of 15 first loads on `4fc035f`, 2 of 5 before); if the same address is then loaded again with `loading` false, its `onLoadEnd` can finish that first page late (1 run). The same empty 500 loaded again with `loading` false gives no new page (9 of 9). A reload of a good page that answers with an empty 500 with `loading` false is expected to give no event too (an assumed order, not measured).
- After an SSL failure reached through `location.href`, a later good load of that address with `loading` false is reported as finished at its start.
- A page that navigates itself (`location.href`) to an address with an SSL error gives no `onError`, only `onLoadEnd` at best, so the library reports nothing. An address that had not failed before behaves the same (3 of 3 on the emulator).

On iOS:

- A server redirect gives two pages: one for the address asked for, left at once with `navigation` and never finished, then one for the final address.
- A refused connection is reported (`webPageDidStart`, then `webPageDidFail` with -1004), and the same address failing again is a new page each time, left with `reload`. `onError` carries the address of the document before; the library still uses the failed one.
- `reload()` after such a failure loads the document that is still shown, so it is reported as a `navigation` to that address.
- **A load that fails after its document arrived in part is not reported at all.** `react-native-webview` has no `didFailNavigation` on iOS, so there is no `onError` and no `onLoadEnd`: the page gets neither `webPageDidFinish` nor `webPageDidFail`, and is left when the next load starts.
- When the address changed after the page loaded (a `#fragment`, `pushState` or `replaceState`), the app's `reload()` and pull-to-refresh are not reported, and going back to such an address from another page may not be reported (when WebKit restores the page from its back/forward cache): `react-native-webview` gives no `onLoadStart` for them. `location.reload()` run in the page is reported. Run on the simulator: `reload()` after `pushState`, `location.reload()` and going back; pull-to-refresh was not run.
- A GET form that is sent to the page's own address with a `#fragment` (the same query sent again, with the fragment in the form's `action` or, for a form without `action`, already in the page's address) counts as a load, although the document stays. Without a `#fragment` the document is loaded anew, and that is reported (macOS WKWebView probe, not run on iOS).
- `location.href` set to the page's own `#fragment` address again counts as a reload (run on the simulator).

See [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md), "Web page events".

```tsx
import { useEffect, useRef } from 'react';
import { Platform } from 'react-native';
import { WebPageController, webViewCallbacks, type WebPage } from 'cyl-dealloc-block-executor-react-native';

// One controller per web view, made and destroyed in the same effect: destroy() is final, and React StrictMode runs the
// cleanup once right after the mount. Register blocks there, with keys, so a second mount does not add them twice.
const pages = useRef<WebPageController | null>(null);
useEffect(() => {
  const controller = new WebPageController(owner);
  controller.registry.addLifecycleCallback('webPageDidLeave', (o, id, info) => { /* info.webPage.url, leaveReason */ }, { key: 'web.leave' });
  controller.registry.addLifecycleCallback('webPageDidStart', (o, id, info) => {
    (info.webPage as WebPage).document.addCleanup(() => bridge.unregister()); // runs when the page is left
  }, { key: 'web.bridge' });
  pages.current = controller;
  return () => { controller.destroy(); pages.current = null; };
}, [owner]);

// The app's WebView calls the callbacks: no web view library is a dependency.
<WebView {...webViewCallbacks(() => pages.current, Platform.OS)} />
```
