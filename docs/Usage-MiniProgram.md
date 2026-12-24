# WeChat Mini Program usage / WeChat Mini Program 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 1.5.0 起可从 npm 安装 `cyl-dealloc-block-executor-miniprogram`（CommonJS，无依赖）：`npm install cyl-dealloc-block-executor-miniprogram@1.6.0`（如果 npm 上还没有 1.6.0，请复制目录，见下），再在微信开发者工具里“工具 → 构建 npm”，然后 `require('cyl-dealloc-block-executor-miniprogram')`。也可以把仓库的 `MiniProgram/` 目录复制到小程序里，用 `require` 引入。npm 包尚未在真机小程序里验证。 | Since 1.5.0 `cyl-dealloc-block-executor-miniprogram` is on npm (CommonJS, no dependencies): `npm install cyl-dealloc-block-executor-miniprogram@1.6.0` (if npm does not list 1.6.0 yet, copy the folder), run "Tools > Build npm" in WeChat DevTools, then `require('cyl-dealloc-block-executor-miniprogram')`. Copying the repository's `MiniProgram/` folder into the Mini Program and `require`-ing it still works. The npm package is not verified in a Mini Program on a device. |

## Basic use / 基本用法

| 中文 | English |
|:--|:--|
| `withLifecycle(options)` 包装 `Page` 的选项：`onLoad`、`onShow`、`onReady`、`onHide`、`onUnload`、`onResize`、`onPageScroll` 自动转交给控制器，页面里不用额外代码。`onUnload` 运行销毁块。Component 的 `lifetimes` 不会被包装，需要手动转交给 `LifecycleController`。 | `withLifecycle(options)` wraps the `Page` options: `onLoad`, `onShow`, `onReady`, `onHide`, `onUnload`, `onResize` and `onPageScroll` reach the controller by themselves. `onUnload` runs the teardown blocks. A Component's `lifetimes` are not wrapped: forward them to a `LifecycleController` by hand. |
| 限制：没有 `super`；没有布局事件和安全区变化事件，对应的四个事件为 N/A；`onLoad` 的事件先于原来的 `onLoad` 触发，所以在 `onLoad` 里添加的块只会收到之后的事件。`WeakRef` 不可用时回退为强引用。 | Limits: no `super`; no layout or safe-area-change events, so four events are N/A; the load events fire before the original `onLoad`, so a block added inside `onLoad` only sees later events. Without `WeakRef` the owner is held strongly. |

```javascript
const { withLifecycle } = require('./MiniProgram');

Page(withLifecycle({
  onLoad() {
    this.cylController.registry.addLifecycleCallback('viewDidAppear', (page, id, info) => { /* ... */ });
    this.cylController.registry.addDeallocCallback((page) => wx.offThemeChange(page.themeListener), { key: 'theme' });
  },
}));
```

## Web page events (2026-12-17)

The lifecycle of the pages of a web view: every page that loads is its own owner object (`WebPage`), the events `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail` and `webPageDidLeave` fire with `info.webPage`, and what you registered on `page.document` (or a named `page.scope(name)`) is released when the page is left. The controller holds no web view type: your web view's callbacks call it. A `<web-view>` was run on 2026-12-23 in WeChat DevTools, not a device: partial, because DevTools gives no error signal for a refused connection, a DNS or an SSL failure. Real background activation was not run. The table of the run is in [Cross-Platform-API.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Cross-Platform-API.md#web-page-events-2026-12-12). A cleanup must not throw: the cleanups after it do not run. `webPageDidCommit` fires only when you call `pageCommitted()` yourself: `<web-view>` has no commit signal.

```js
const { WebPageController, LifecycleRegistry, LifecycleEvent } = require('cyl-dealloc-block-executor-miniprogram');

// onLoad: this.pages = new WebPageController(this); call pages.pageStarted(src) when the page sets or changes the src.
// <web-view src="{{src}}" bindload="onWebLoad" binderror="onWebError" />
// onWebLoad() { this.pages.pageFinished(); }
// onWebError(e) { this.pages.pageFailed(e.detail.src, 0, e.detail.errMsg); }
// onUnload() { this.pages.destroy(); }
LifecycleRegistry.of(this).addLifecycleCallback(LifecycleEvent.webPageDidLeave, (page, id, info) => { /* info.webPage */ });
this.pages.currentPage.document.addCleanup(() => bridge.off()); // runs when the page is left
```
