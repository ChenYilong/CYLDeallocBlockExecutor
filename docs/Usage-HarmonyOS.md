# HarmonyOS usage / HarmonyOS 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Cross-Platform-API.md](Cross-Platform-API.md) (every row and its test / 每一行及其测试), [Lifecycle-Callbacks.md](Lifecycle-Callbacks.md) (iOS design / iOS 设计).

## Install / 安装

| 中文 | English |
|:--|:--|
| 源码在仓库的 `HarmonyOS/`（普通 TypeScript），HAR 模块脚手架在 `HarmonyOS/cyldeallocblockexecutor`。该模块已用 hvigor 构建（Cross-Platform-API.md 第 13 轮）；ArkTS 严格规则可能不接受 `any`、`in`、对象展开，见 [Cross-Platform-API.md](Cross-Platform-API.md)。 | The source is the repository's `HarmonyOS/` (plain TypeScript); the HAR module scaffolding is `HarmonyOS/cyldeallocblockexecutor`. The module has been built with hvigor (round 13 in Cross-Platform-API.md); ArkTS's strict rules may reject `any`, `in` and object spread, see [Cross-Platform-API.md](Cross-Platform-API.md). |

## Basic use / 基本用法

| 中文 | English |
|:--|:--|
| 页面把自己的回调转交给 `LifecycleController`：`aboutToAppear`、`onPageShow`、`onPageHide`、`aboutToDisappear`、`onAreaChange`、窗口避让区、配置变化、`onMemoryLevel`。`aboutToDisappear` 运行销毁块。 | The page forwards its own callbacks to `LifecycleController`: `aboutToAppear`, `onPageShow`, `onPageHide`, `aboutToDisappear`, `onAreaChange`, window avoid areas, configuration changes, `onMemoryLevel`. `aboutToDisappear` runs the teardown blocks. |
| 限制：ArkUI 没有 `super`，也没有过渡结束回调，所以出现的三个事件连续触发；`viewWillLayoutSubviews`、`viewLayoutMarginsDidChange` 为 N/A。 | Limits: ArkUI has no `super` and no transition end, so the three appear events fire back to back; `viewWillLayoutSubviews` and `viewLayoutMarginsDidChange` are N/A. |
| `viewWillTransition` 只来自根组件的 `onAreaChange`，`info.size` 的单位是 vp。使用 `CYLLifecycleBridge` 时同样要转交 `onAreaChange`：`attachWindow` 不订阅窗口尺寸，不转交就收不到这个事件。 | `viewWillTransition` comes only from the root component's `onAreaChange`, and `info.size` is in vp. With `CYLLifecycleBridge`, forward `onAreaChange` too: `attachWindow` does not subscribe the window size, so without it this event never fires. |

```typescript
@Entry
@Component
struct Page {
  private lifecycle: LifecycleController<Page> = new LifecycleController<Page>(this);

  aboutToAppear(): void {
    this.lifecycle.registry.addLifecycleCallback('viewDidLoad', (owner, id, info) => { /* ... */ });
    this.lifecycle.registry.addDeallocCallback((owner, id, info) => themeCenter.remove(owner), { key: 'theme' });
    this.lifecycle.aboutToAppear();
  }
  onPageShow(): void { this.lifecycle.onPageShow(); }
  onPageHide(): void { this.lifecycle.onPageHide(); }
  aboutToDisappear(): void { this.lifecycle.aboutToDisappear(); }
  build() { Column() {}.onAreaChange((o, n) => this.lifecycle.onAreaChange(o, n)) }
}
```

## Web page events (2026-12-17)

The lifecycle of the pages of a web view: every page that loads is its own owner object (`WebPage`), the events `webPageDidStart`, `webPageDidCommit`, `webPageDidFinish`, `webPageDidFail` and `webPageDidLeave` fire with `info.webPage`, and what you registered on `page.document` (or a named `page.scope(name)`) is released when the page is left. The controller holds no web view type: your web view's callbacks call it. ArkWeb was run on 2026-12-23 on an emulator, not a device: it passed. The table of the run is in [Cross-Platform-API.md](Cross-Platform-API.md#web-page-events-2026-12-12). A cleanup must not throw: the cleanups after it do not run.

```ts
import { WebPageController, LifecycleRegistry, LifecycleEvent } from 'cyl-dealloc-block-executor';

private pages: WebPageController = new WebPageController(this);
// Web({ src: url, controller: this.webController })
//   .onPageBegin((e) => { this.pages.pageStarted(e?.url); })
//   .onPageVisible((e) => { this.pages.pageCommitted(e?.url); })   // the commit signal
//   .onPageEnd(() => { this.pages.pageFinished(); })
//   .onErrorReceive((e) => { this.pages.pageFailed(e?.request.getRequestUrl(), e?.error.getErrorCode(), e?.error.getErrorInfo(), e?.request.isMainFrame()); })
//   .onRefreshAccessedHistory((e) => { this.pages.historyUpdated(e.url, e.isRefreshed); })
aboutToDisappear() { this.pages.destroy(); }
```
