# React Native usage / React Native 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 1.5.0 起包 `cyl-dealloc-block-executor-react-native` 已发布到 npm（发布的是 TypeScript 源码，`main` 指向 `src/index.ts`）：`npm install cyl-dealloc-block-executor-react-native`；Metro 是否直接编译 `node_modules` 里的 TypeScript 未在宿主应用里验证。核心 `registry` 与 `controller` 不依赖 `react-native`，只有 `native.ts` 引入 `react-native` 和 `react`。 | Since 1.5.0 the package `cyl-dealloc-block-executor-react-native` is on npm (it ships the TypeScript source, `main` points to `src/index.ts`): `npm install cyl-dealloc-block-executor-react-native`; that Metro compiles TypeScript inside `node_modules` is not verified in a host app. The core `registry` and `controller` do not depend on `react-native`; only `native.ts` imports `react-native` and `react`. |

| 中文 | English |
|:--|:--|
| 仓库根目录没有 `package.json`，不能用 `github:` 直接安装。请先克隆仓库，再用 `file:` 依赖 `ReactNative/` 目录。npm 会建立软链接，因此 Metro 需要把该目录加入 `watchFolders`（未在宿主应用里验证）。 | The repository root has no `package.json`, so a `github:` dependency cannot install it. Clone the repository and depend on its `ReactNative/` folder with `file:`. npm links the folder, so Metro needs it in `watchFolders` (not tried in a host app). |

```json
{ "dependencies": { "cyl-dealloc-block-executor-react-native": "^1.5.0" } }
```

| 中文 | English |
|:--|:--|
| 上表的 `file:` 方式只在要用仓库里还没发布的改动时才需要。 | The `file:` way of the table above is needed only for changes of the repository that are not published yet. |

## Basic use / 基本用法

| 中文 | English |
|:--|:--|
| `useLifecycle(owner)` 在组件挂载时开始、卸载时清理（兼容 StrictMode 的“挂载-卸载-挂载”）。事件来源：挂载 / 卸载、React Navigation 的 `focus` / `blur` / `transition*`、`onLayout`、`Dimensions`、`Appearance`、`AppState`（`memoryWarning` 仅 iOS；Android 上由宿主把 `onTrimMemory` 转发为设备事件 `cylMemoryWarning`，见 `ReactNative/example`；HarmonyOS（RNOH）监听其自带的 `memoryWarning`，已写、未验证）、安全区（需要注入）。 | `useLifecycle(owner)` starts on mount and cleans up on unmount (it handles StrictMode's mount, unmount, mount). Sources: mount / unmount, React Navigation `focus` / `blur` / `transition*`, `onLayout`, `Dimensions`, `Appearance`, `AppState` (`memoryWarning`: iOS only; on Android the host forwards `onTrimMemory` as the device event `cylMemoryWarning`, see `ReactNative/example`; on HarmonyOS (RNOH) its own `memoryWarning` is used: written, unverified), safe area (inject it). |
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

The lifecycle of the pages of a web view: every page that loads is its own owner object (`WebPage`), the events `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail` and `webPageDidLeave` fire with `info.webPage`, and what you registered on `page.document` (or a named `page.scope(name)`) is released when the page is left. The controller holds no web view type: your web view's callbacks call it. The Android rules of the wiring below come from one recorded run of `react-native-webview` 13 on an emulator (2026-12-23) and are tested against those callback sequences; this wiring was not yet re-run on a real web view. Known limits: on Android a `pushState`, `replaceState` or fragment change made before the page has finished loading still ends the page (tested against the rule, not seen on a web view); Android computes `loading` from the load progress, so a load that is already complete when it is reported (possible for a very fast load or a back navigation from the cache) keeps the page before it unless that page failed. iOS has **not** been run: by the library's source, `pushState` does not call `onLoadStart` there, but a tap on a fragment link may, which would end the page. See [Cross-Platform-API.md](Cross-Platform-API.md), "Web page events".

```tsx
import { useEffect, useRef } from 'react';
import { Platform } from 'react-native';
import { WebPageController, type WebPage } from 'cyl-dealloc-block-executor-react-native';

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

// The app's WebView calls it: no web view library is a dependency.
const android = Platform.OS === 'android';
<WebView
  // Android also calls this for pushState and fragment changes; loading is true there while a page is still loading. A first load, or
  // one after a failed load, counts even without it. iOS calls it before the load starts, so `loading` says nothing there.
  onLoadStart={(e) => {
    const n = e.nativeEvent;
    const page = pages.current?.currentPage;
    if (page === undefined) return;
    const load = !android || n.loading || !page.isStarted || (page.isFailed && n.url !== page.url);
    if (load) pages.current?.pageStarted(n.url);
    else pages.current?.historyUpdated(n.url);
  }}
  onLoadEnd={(e) => {
    const page = pages.current?.currentPage;
    // Also called for a failed load: after onError, and on Android once more before it, with the address about to fail.
    if (page && !page.isFailed && (!android || e.nativeEvent.url === page.url)) pages.current?.pageFinished();
  }}
  onError={(e) => pages.current?.pageFailed(e.nativeEvent.url, e.nativeEvent.code, e.nativeEvent.description)}
  // iOS only: on Android this also runs just before onError, with the address of a load that has not started.
  onNavigationStateChange={(s) => { if (!android) pages.current?.historyUpdated(s.url); }}
/>
```
