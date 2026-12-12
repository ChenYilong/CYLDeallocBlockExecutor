# WeChat Mini Program usage / WeChat Mini Program 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 1.5.0 起可从 npm 安装 `cyl-dealloc-block-executor-miniprogram`（CommonJS，无依赖）：`npm install cyl-dealloc-block-executor-miniprogram`，再在微信开发者工具里“工具 → 构建 npm”，然后 `require('cyl-dealloc-block-executor-miniprogram')`。也可以把仓库的 `MiniProgram/` 目录复制到小程序里，用 `require` 引入。npm 包尚未在真机小程序里验证。 | Since 1.5.0 `cyl-dealloc-block-executor-miniprogram` is on npm (CommonJS, no dependencies): `npm install cyl-dealloc-block-executor-miniprogram`, run "Tools > Build npm" in WeChat DevTools, then `require('cyl-dealloc-block-executor-miniprogram')`. Copying the repository's `MiniProgram/` folder into the Mini Program and `require`-ing it still works. The npm package is not verified in a Mini Program on a device. |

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
