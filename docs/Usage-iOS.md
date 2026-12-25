# iOS usage / iOS 使用详解

中英文对照：每段先中文，后英文。代码只写一份。
Chinese first, English second, in every pair. Code is written once.

Reference / 参考: [Lifecycle-Callbacks.md](Lifecycle-Callbacks.md) (design / 设计), [Cross-Platform-API.md](Cross-Platform-API.md) (other platforms / 其他平台).

## Install / 安装

| 中文 | English |
|:--|:--|
| Swift Package Manager：`Package.swift` 里添加本仓库。Carthage：见 `Cartfile`。本库是纯 Swift，无需导入头文件。 | Swift Package Manager: add this repository to `Package.swift`. Carthage: see `Cartfile`. The library is pure Swift: no header import. |

```swift
// Swift Package Manager, in Package.swift
.package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor.git", from: "1.6.1")
// and in the target
.product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor")
```

| 中文 | English |
|:--|:--|
| 如果你的依赖图里还有 CYLTabBarController 或 CYLSearchViewController，请改用源码镜像 `https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git`（产品里写 `package: "CYLDeallocBlockExecutor-Swift"`）：它们两个都依赖镜像（2026-12-09 查看 CYLTabBarController 1.101.1 和 CYLSearchViewController `master`）。同一个依赖图只能出现两个 URL 中的一个，两个都写会产生重复的 target。镜像的文件和 tag 与本仓库相同，下载约 120 KB，而不是约 40 MB。 | If your package graph also contains CYLTabBarController or CYLSearchViewController, use the source mirror instead: `.package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git", from: "1.6.1")`, with `package: "CYLDeallocBlockExecutor-Swift"` in the product. Both of them depend on the mirror (CYLTabBarController 1.101.1 and CYLSearchViewController `master`, checked 2026-12-09). One graph must name only one of the two URLs: both URLs together give duplicate targets. The mirror has the same files and tags and downloads about 120 KB instead of about 40 MB. |

| 中文 | English |
|:--|:--|
| 产品名 `CYLDeallocBlockExecutor`，最低 iOS 15。Swift 用 `import CYLDeallocBlockExecutor`，Objective-C 用 `@import CYLDeallocBlockExecutor;`。其他包（例如 CYLTabBarController 的子组件）也可以这样依赖本库。 | Product `CYLDeallocBlockExecutor`, iOS 15 and later. Swift uses `import CYLDeallocBlockExecutor`, Objective-C uses `@import CYLDeallocBlockExecutor;`. Other packages (for example the sub-components of CYLTabBarController) can depend on this library the same way. Assessment and plan: [SPM-Support.md](SPM-Support.md). |

## One line instead of dealloc / 一行代码代替 dealloc

| 中文 | English |
|:--|:--|
| 用 `cylWillDealloc` 的 block 代替 `dealloc`，block 在对象销毁时自动执行。 | A `cylWillDealloc` block replaces `dealloc`; it runs when the object is destroyed. |
| **限制。** 引用计数由 Core Foundation 或 libdispatch 管理的对象（`CGImage`、`Timer`、`NSURL`、`InputStream`、许多 `NSString` 和 `NSNumber` 对象、`DispatchQueue`）可以设 block、转发和弱引用 key，但它自己的 dealloc block 里不能使用它：`takeUnretainedValue()` 会 retain 这个对象，owner 参数不是 `__unsafe_unretained` 的 Objective-C block 也一样。在 iOS 27.2 和 17.5 模拟器（非真机）的探针里，Debug 和 Release 构建都因此终止进程；只有当 block 实际并未使用该对象（优化器去掉了这次 retain）时 Release 构建才没有终止，一旦真的使用（例如传给 `removeObserver`），同样终止。例外：`CGDataProvider` 销毁时运行时不会移除它的关联对象，所以它的 block 永远不执行，它的 key 会留在该地址上、被之后分配到那里的对象读到；不要往它上面放任何东西。 | **Limit.** An object whose references Core Foundation or libdispatch counts (a `CGImage`, `Timer`, `NSURL`, `InputStream`, many `NSString` and `NSNumber` objects, a `DispatchQueue`) can have blocks, forwards and weak keys, but its own dealloc block must not use it: `takeUnretainedValue()` retains the object, and so does an Objective-C block whose owner parameter is not `__unsafe_unretained`. In probes on iOS 27.2 and 17.5 simulators (not a device) this ended the process in Debug and in Release; a Release build survived only when the block did not really use the owner (the optimizer had removed the retain), and with a real use, such as passing it to `removeObserver`, it ended too. Exception: a `CGDataProvider` goes away without the runtime removing its associated objects, so its blocks never run and its keys stay at the address for a later object; put nothing on one. |
| 不要在 block 里使用 `weak` 的 `self`：`weak` 变量在 dealloc 中已被置为 `nil`。`owner` 是 `Unmanaged<AnyObject>`（对应 Objective-C 的 `__unsafe_unretained id`），只在 block 内临时用 `owner.takeUnretainedValue()`，不要持有它，也不要让它逃出 block。 | Do not use a `weak` `self` in the block: weak variables are already `nil` during dealloc. `owner` is an `Unmanaged<AnyObject>` (Objective-C's `__unsafe_unretained id`); use `owner.takeUnretainedValue()` only inside the block, and never keep it or let it escape. |

```swift
foo.cylWillDealloc { owner, identifier in
    NotificationCenter.default.removeObserver(owner.takeUnretainedValue())
}
```

## Cancel / 取消回调

| 中文 | English |
|:--|:--|
| `cylWillDealloc` 返回任务标识（`UInt`），取消时传入它。真的取消了才返回 `true`。标识从 `1` 开始递增，dealloc 时 block 按标识从小到大执行；`0`（`cylDeallocCallbackIllegalIdentifier`）永远不是有效标识。对象开始销毁后已不能再取消。 | `cylWillDealloc` returns the identifier (`UInt`); pass it to cancel. It returns `true` only when a block was cancelled. Identifiers start at `1` and increase; at dealloc the blocks run in ascending identifier order; `0` (`cylDeallocCallbackIllegalIdentifier`) is never valid. Once destruction has started a block can no longer be cancelled. |
| 带 key 的 block（`cylWillDealloc(key:callback:)`、`cylCancelDeallocCallback(key:)`）是 1.4.0 新增的功能，不需要保存标识。 | Keyed blocks (`cylWillDealloc(key:callback:)`, `cylCancelDeallocCallback(key:)`) are new in 1.4.0; no identifier needs saving. |

```swift
let id = foo.cylWillDealloc { owner, identifier in /* ... */ }
foo.cylCancelDeallocCallback(identifier: id)   // true when cancelled
foo.cylCancelAllDeallocCallbacks()
```

## Weak object container / 弱引用容器

| 中文 | English |
|:--|:--|
| `CYLWeakObjectContainer<T>` 弱引用一个对象，自身可以强引用地存放（属性、数组、字典、block）。`target` 是该对象，对象开始销毁后为 `nil`，与 `weak` 一样。容器只和自身相等，哈希值不变，对象没了以后仍能在 `Set` 和字典里找到它。它不向对象转发消息。 | `CYLWeakObjectContainer<T>` holds one object weakly and can itself be stored strongly (a property, an array, a dictionary, a block). `target` is the object, and `nil` once its deallocation began, as for `weak`. A container is equal only to itself and its hash never changes, so it is still found in a `Set` or dictionary after the object is gone. It forwards nothing to the object. |
| `cylSetWeakObject(_:forKey:)` 在一个对象上按 key 弱引用另一个对象，传 `nil` 删除该 key；`cylWeakObject(forKey:)` 读取。对象销毁时（在它的 dealloc block 之后）忘掉所有 key；离开的网页（`CYLWebPage`、`CYLWebPageScope`）在离开时也忘掉。 | `cylSetWeakObject(_:forKey:)` stores an object under a key on another without keeping it alive, `nil` removes the key; `cylWeakObject(forKey:)` reads it. An object forgets all its keys when it is deallocated (after its dealloc blocks); a web page or page scope that was left (`CYLWebPage`, `CYLWebPageScope`) forgets them when it is left. |
| **限制。** 在对象自身销毁期间执行的 dealloc block 里，指向它的容器和它自己的 key 都读到 `nil`（其他平台在销毁 block 里仍能读到）。例外：离开的网页或网页作用域，其 block 执行时对象还活着，能读到自己的 key；页面未经离开就被释放时读到 `nil`，所以仍应弱引用捕获对方对象。对正在销毁的 `NSObject`，或拒绝弱引用的对象（活着的 `CGColorSpace` 就是），创建容器或把它作为值存进去，运行时会直接终止进程；其他 Swift 类的对象正在销毁时，容器为空，key 读到 `nil`。引用计数由 Core Foundation 或 libdispatch 管理的对象（`CGImage`、`Timer`、`NSURL`、`InputStream`、许多 `NSString` 和 `NSNumber` 对象、`DispatchQueue`）可以设 block、转发和弱引用 key，但它自己的 dealloc block 里不能使用它：`takeUnretainedValue()` 会 retain 这个对象，owner 参数不是 `__unsafe_unretained` 的 Objective-C block 也一样。在 iOS 27.2 和 17.5 模拟器（非真机）的探针里，Debug 和 Release 构建都因此终止进程；只有当 block 实际并未使用该对象（优化器去掉了这次 retain）时 Release 构建才没有终止，一旦真的使用（例如传给 `removeObserver`），同样终止。例外：`CGDataProvider` 销毁时运行时不会移除它的关联对象，所以它的 block 永远不执行，它的 key 会留在该地址上、被之后分配到那里的对象读到；不要往它上面放任何东西。 | **Limits.** Inside the dealloc blocks that run while the object itself is being deallocated, a container of it and its own keys read `nil` (the other platforms still give the object during their teardown blocks). The exception is a web page or page scope that is left: its blocks run while it is alive and do read its keys. If the page is released without being left, they read `nil`. Making a container for an `NSObject` that is being deallocated, or for an object that refuses weak references (a live `CGColorSpace` does), or storing one as a value, makes the runtime end the process; for an object of any other Swift class that is being deallocated the container is empty and the key reads `nil`. An object whose references Core Foundation or libdispatch counts (a `CGImage`, `Timer`, `NSURL`, `InputStream`, many `NSString` and `NSNumber` objects, a `DispatchQueue`) can have blocks, forwards and weak keys, but its own dealloc block must not use it: `takeUnretainedValue()` retains the object, and so does an Objective-C block whose owner parameter is not `__unsafe_unretained`. In probes on iOS 27.2 and 17.5 simulators (not a device) this ended the process in Debug and in Release; a Release build survived only when the block did not really use the owner (the optimizer had removed the retain), and with a real use, such as passing it to `removeObserver`, it ended too. Exception: a `CGDataProvider` goes away without the runtime removing its associated objects, so its blocks never run and its keys stay at the address for a later object; put nothing on one. |

- [EN] In a dealloc block, do not read the owner's keys: capture the partner weakly in the block (`owner.cylWillDealloc { [weak partner] _, _ in … }`). A key can stay at the address in three cases: a block of the deprecated `cyl_executeAtDealloc` sets it on its dying owner, an app's own associated object does so in its `deinit`, or the `deinit` of a stored property does so while the owner has no associated object yet. A later object at that address reads the key, and its own dealloc blocks may never run.
- [CN] 在 dealloc block 里不要读 owner 的 key：让 block 弱引用捕获对方对象（`owner.cylWillDealloc { [weak partner] _, _ in … }`）。有三种情况 key 会留在这个地址上：已废弃的 `cyl_executeAtDealloc` 的块给正在释放的 owner 设 key；应用自己的关联对象在 `deinit` 里这样做；或者 owner 还没有任何关联对象时，它的某个存储属性在 `deinit` 里这样做。之后在这个地址上的对象会读到该 key，而且它自己的 dealloc block 可能永远不执行。

```swift
controller.cylSetWeakObject(delegate, forKey: "delegate")       // not retained
let current = controller.cylWeakObject(forKey: "delegate") as? MyDelegate

var listeners: Set<CYLWeakObjectContainer<UIViewController>> = []
listeners.insert(CYLWeakObjectContainer(controller))
listeners = listeners.filter { $0.isAlive }
```

```objc
CYLWeakObjectContainer *box = [[CYLWeakObjectContainer alloc] initWithTarget:delegate];
[controller cyl_setWeakObject:delegate forKey:@"delegate"];
id current = [controller cyl_weakObjectForKey:@"delegate"];
```

## Observer outlives the observed controller (issue #8) / 观察者比被观察的控制器活得久（issue #8）

| 中文 | English |
|:--|:--|
| iOS 11 之后，`UIViewController` 可能比观察它的 `view` 先销毁（释放顺序问题，不是循环引用）。观察者在被观察的控制器上注册一个 dealloc block，控制器先销毁时由它完成清理；观察者先销毁时在 `deinit` 里移除观察。 | Since iOS 11 a `UIViewController` can be destroyed before the `view` that observes it (a release-order problem, not a retain cycle). The observer registers a dealloc block on the controller to clean up when the controller goes first, and removes the observation in `deinit` when the observer goes first. |

```swift
final class ObserverView: UIView {
    unowned(unsafe) var viewController: UIViewController?

    func observe(_ viewController: UIViewController) {
        self.viewController = viewController
        viewController.addObserver(self, forKeyPath: "view", options: .new, context: nil)
        viewController.cylWillDealloc { [weak self] owner, _ in
            guard let self else { return }
            (owner.takeUnretainedValue() as! NSObject).removeObserver(self, forKeyPath: "view")
            self.viewController = nil
        }
    }

    deinit { viewController?.removeObserver(self, forKeyPath: "view") }
}
```

## Lifecycle blocks / 生命周期 block

| 中文 | English |
|:--|:--|
| 除 dealloc 外，`UIViewController` 的生命周期也能加 block：一行代码，可加多个，按添加顺序执行，按标识或 key 取消。`owner` 的类型就是当前类，不必捕获 `self`。 | Besides dealloc, `UIViewController` lifecycle events take blocks too: one line, several blocks per event, run in the order added, cancelled by identifier or key. `owner` has the class's own type, so `self` need not be captured. |
| `timing`：`.beforeSuper`（顶部，`super` 之前）、`.afterSuper`（默认，顶部，`super` 之后）、`.end`（底部；重写了该方法的类要在重写里调用 `cylPerformLifecycle`）。 | `timing`: `.beforeSuper` (top, before `super`), `.afterSuper` (default, top, after `super`), `.end` (bottom; a class that overrides the method calls `cylPerformLifecycle` in the override). |
| 事件：`viewDidLoad`、`viewWillAppear`、`viewIsAppearing`、`viewDidAppear`、`viewWillLayoutSubviews`、`viewDidLayoutSubviews`、`viewWillDisappear`、`viewDidDisappear`、`viewSafeAreaInsetsDidChange`、`viewLayoutMarginsDidChange`、`traitCollectionDidChange`、`viewWillTransition`、`willMoveToParent`、`didMoveToParent`、`didReceiveMemoryWarning`。 | Events: the same fifteen names. |

```swift
cylAddLifecycleCallback(for: .viewWillAppear) { owner, identifier, info in
    // owner has the type of the current class
}

// Run once; re-arm with cylRearmLifecycleCallbacks(for:)
cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end, invokeOnce: true) { owner, _, _ in
    owner.setUpBadges()
}

// Re-apply the skin on dark mode changes
cylAddLifecycleCallback(for: .traitCollectionDidChange) { owner, _, info in
    guard owner.traitCollection.hasDifferentColorAppearance(comparedTo: info.previousTraitCollection) else { return }
    owner.applyTheme()
}

// Replace by key: the last block added under a key is the only one kept.
// A keyed block belongs to whoever holds the key: cancel-all and re-arm by event skip it.
cylWillDealloc(key: "theme.removeObserver") { owner, _, _ in
    NotificationCenter.default.removeObserver(owner.takeUnretainedValue())
}
```

| 中文 | English |
|:--|:--|
| dealloc 也有同样参数的版本 `cylWillDealloc(callback:)`（owner、identifier、info），与生命周期 block 共用标识序列、锁和取消方式；1.3.0 的 `cylWillDealloc(selfCallback:)` 不变。 | dealloc has the same shape, `cylWillDealloc(callback:)` (owner, identifier, info), sharing the identifier sequence, the lock and the cancel calls with lifecycle blocks; the 1.3.0 `cylWillDealloc(selfCallback:)` is unchanged. |

## Migrating from Objective-C / 从 Objective-C 版本迁移

| Objective-C | Swift |
|:--|:--|
| `cyl_willDeallocWithSelfCallback:` | `cylWillDealloc(selfCallback:)` |
| `cyl_cancelDeallocCallbackWithIdentifier:` | `cylCancelDeallocCallback(identifier:)` |
| `cyl_cancelAllDeallocCallbacks` | `cylCancelAllDeallocCallbacks()` |
| `cyl_executeAtDealloc:` (deprecated) | `cyl_executeAtDealloc(_:)` (deprecated) |
| `CYLDeallocCallbackIllegalIdentifier` | `cylDeallocCallbackIllegalIdentifier` |

- [EN] **Limit of the deprecated `cyl_executeAtDealloc`.** What one of its blocks adds to its dying owner still stays at the address when the owner has only such blocks (and, with `cylWillDealloc` blocks too, in some launches), as does what an app's own associated object adds in its `deinit` after the library's cleanup.
- [CN] **已废弃的 `cyl_executeAtDealloc` 的限制。** 它的块给正在释放的对象添加的内容，在该对象只有这种块时仍会留在这个地址上（同时还有 `cylWillDealloc` 块时，部分启动中也会）；应用自己的关联对象在本库清理之后、在它的 `deinit` 里添加的内容也一样。

| 中文 | English |
|:--|:--|
| 1.4.0 的行为变化：`cylCancelDeallocCallback(identifier:)` 只在真的取消了 block 时返回 `true`。 | Change in 1.4.0: `cylCancelDeallocCallback(identifier:)` returns `true` only when a block was really cancelled. |

## Calling from Objective-C / 在 Objective-C 中调用

| 中文 | English |
|:--|:--|
| 1.3.0 的方法名在 Objective-C 中保持不变：上表左列的四个方法，以及 `-[CYLDeallocExecutor initWithBlock:]`；传 `nil` block 和以前一样被忽略。常量 `CYLDeallocCallbackIllegalIdentifier` 也保留。导入方式改为先 `@import Foundation;`，再 `@import CYLDeallocBlockExecutor;`。 | The 1.3.0 method names are unchanged in Objective-C: the four methods in the left column above and `-[CYLDeallocExecutor initWithBlock:]`; a `nil` block is ignored as before. The constant `CYLDeallocCallbackIllegalIdentifier` is kept too. Import with `@import Foundation;` first, then `@import CYLDeallocBlockExecutor;`. |
| 以下名字没有提供，需要改代码：旧头文件（`#import "NSObject+CYLDeallocBlockExecutor.h"`、`<CYLDeallocBlockExecutor/CYLDeallocBlockExecutor.h>`）、类型名 `CYLDeallocSelfCallback` 和 `CYLDeallocExecutorBlock`（直接写 block 类型）。 | Not provided, so code that uses them must change: the old headers (`#import "NSObject+CYLDeallocBlockExecutor.h"`, `<CYLDeallocBlockExecutor/CYLDeallocBlockExecutor.h>`), and the type names `CYLDeallocSelfCallback` and `CYLDeallocExecutorBlock` (write the block type instead). |
| `cyl_cancelDeallocCallbackWithIdentifier:` 的返回值变了：1.3.0 只要对象上有过 dealloc block，任何非 0 的 identifier 都返回 `YES`，即使没有删掉任何 block；现在只有真的删掉了一个 block 才返回 `YES`（同一个 identifier 第二次取消返回 `NO`）。依赖旧返回值的代码需要检查。 | The return value of `cyl_cancelDeallocCallbackWithIdentifier:` changed. In 1.3.0 it returned `YES` for any non-zero identifier once the object had a dealloc block, even when nothing was removed. Now it returns `YES` only when a block was removed (cancelling the same identifier a second time returns `NO`). Check code that relied on the old value. |

## Scenarios / 应用场景

| 中文 | English |
|:--|:--|
| 管理 KVO 与 `NSNotificationCenter` 的 `removeObserver`：`addObserver` 与 `removeObserver` 写在同一处（比如 setter），即使在分类里也不需要 `dealloc`。换肤场景见 [Scenario-Theme-CYLTabBarController.md](Scenario-Theme-CYLTabBarController.md)。 | Managing `removeObserver` for KVO and `NSNotificationCenter`: `addObserver` and `removeObserver` live together (a setter, even in a category), with no `dealloc`. The skin-switching scenario is in [Scenario-Theme-CYLTabBarController.md](Scenario-Theme-CYLTabBarController.md). |
| 模拟 `weak` 属性：`OBJC_ASSOCIATION_ASSIGN` 保存对象，再在对象上注册 dealloc block 清掉关联引用。 | Simulating a `weak` property: store the object with `OBJC_ASSOCIATION_ASSIGN`, and register a dealloc block on it that clears the association. |
| 取代 flag：CYLTabBarController 用 flag 保证 `viewDidLoad` 没被调用时 `deinit` 不会 `removeObserver`；在添加监听的地方同时添加 dealloc block 就不再需要 flag。 | Replacing flags: CYLTabBarController used a flag so `deinit` would not `removeObserver` when `viewDidLoad` never ran; adding the dealloc block where the observer is added removes the need for the flag. |

```swift
private var objectKey: UInt8 = 0

final class Holder: NSObject {
    var object: NSObject? {
        get { objc_getAssociatedObject(self, &objectKey) as? NSObject }
        set {
            objc_setAssociatedObject(self, &objectKey, newValue, .OBJC_ASSOCIATION_ASSIGN)
            newValue?.cylWillDealloc { [weak self] _, _ in
                guard let self else { return }
                objc_setAssociatedObject(self, &objectKey, nil, .OBJC_ASSOCIATION_ASSIGN)
            }
        }
    }
}

// Where the observer is added (no flag): capture the observed object, never read it through owner.
override func viewDidLoad() {
    super.viewDidLoad()
    let observedTabBar = tabBar
    observedTabBar.addObserver(self, forKeyPath: "swappableImageViewDefaultOffset", options: .new, context: nil)
    cylWillDealloc(key: "kvo.swappableImageViewDefaultOffset") { owner, _, _ in
        observedTabBar.removeObserver(owner.takeUnretainedValue() as! NSObject, forKeyPath: "swappableImageViewDefaultOffset")
    }
}
```

## `__unsafe_unretained` and Swift / `__unsafe_unretained` 与 Swift

| 中文 | English |
|:--|:--|
| Objective-C 的 `__unsafe_unretained` 对应 Swift 的 `unowned(unsafe)`：不改变引用计数，对象释放后也不会置 `nil`，继续访问是未定义行为。销毁阶段 `weak` 已是 `nil`，所以本库用 `Unmanaged<AnyObject>` 拿到“正在销毁”的对象。 | Objective-C's `__unsafe_unretained` is Swift's `unowned(unsafe)`: no retain count change, no `nil` after release, undefined behavior on use. During destruction `weak` is already `nil`, so the library hands the dying object over as `Unmanaged<AnyObject>`. |

### The owner of a global scroll observer / 全局滚动观察者的 owner

- [EN] A `CYLLifecycleCenter` scroll observer gets the `UIScrollView` as `owner`, once per moment, whatever number of views subscribed to it. Details: [Observing-and-Debugging](Observing-and-Debugging.md).
- [CN] `CYLLifecycleCenter` 的滚动观察者收到的 `owner` 是 `UIScrollView`，每个时机一次，与订阅它的视图数量无关。详见 [Observing-and-Debugging](Observing-and-Debugging.md)。

## Web page events (run on a simulator, not on a device) / 网页事件（已在模拟器实测，未在真机验证）

`WKWebView` 的页面生命周期；代理不会被替换，由应用转发回调。 The page lifecycle of a `WKWebView`; your delegate is not replaced, it forwards its callbacks.

```swift
import UIKit
import WebKit
@preconcurrency import CYLDeallocBlockExecutor

// Members of the view controller that shows `webView`.
var pages: CYLWebViewPageBinding?

override func viewDidLoad() {
    super.viewDidLoad()
    webView.navigationDelegate = self
    pages = webView.cylObserveWebPages(owner: self)   // self: the view controller
    webView.cylAddLifecycleCallback(for: .webPageDidStart) { [weak self] _, _, info in
        // Runs once, when this page is left. Never capture self strongly here (see below).
        info.webPage?.document.addCleanup { [weak self] in self?.pageWasLeft() }
    }
}

deinit { pages?.onDestroy() }   // so blocks on the web view hear the last leave

func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { pages?.didStartProvisionalNavigation(navigation) }
func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { pages?.didCommit(navigation) }
func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { pages?.didFinish(navigation) }
func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
    pages?.didFailProvisionalNavigation(navigation, withError: error)
}
func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    pages?.didFail(navigation, withError: error)
}
```

To keep the page's address after `pushState` or a fragment change, observe `url` and forward every change (keep the returned observation):

```swift
urlObservation = webView.observe(\.url) { [weak pages] webView, _ in pages?.historyUpdated(url: webView.url) }
```

- [EN] **Forward every `url` change.** WebKit changes `url` before `didStartProvisionalNavigation`; the binding gives the page being left its own address back, and ignores changes while a page is not committed. Without the observation, `info.webPage?.url` stays at the last committed address, and a reload after `pushState` is reported as a navigation.
- [CN] **`url` 的每次变化都可以转发。** WebKit 在 `didStartProvisionalNavigation` 之前就改了 `url`；binding 会把即将离开的页面地址改回去，页面尚未提交时忽略变化。不观察 `url` 时，`info.webPage?.url` 停在上次提交的地址，`pushState` 后刷新会报成跳转而不是刷新。
- [EN] **After `loadHTMLString`** WebKit keeps the history entry of the page it replaced, at address A. Loading A again is reported as `navigation`: the binding notices that this entry is not the HTML page's own. This holds once the HTML page has finished loading: while it is still loading, loading A is reported as `reload`, because it cannot be told from a `replaceState`. A load of A asked for before the HTML page is committed can also give that page address A and report a reload. Forward `url` inside the observation block, not later: after the load has ended the change can no longer be told from a `replaceState`.
- [CN] **`loadHTMLString` 之后**，WebKit 仍保留被替换页面（地址 A）的历史条目。再次加载 A 会报 `navigation`：binding 能发现这个条目并不属于 HTML 页面。以上结论要等 HTML 页面加载完成才成立：它仍在加载时，再加载 A 会报 `reload`，因为无法与 `replaceState` 区分。HTML 页面尚未提交时发起的 A 加载，也可能让该页面取得地址 A 并报刷新。`url` 要在观察回调里直接转发，不要延后：加载结束后，这个变化就无法与 `replaceState` 区分了。
- [EN] **A redirected `reload()` of an HTML string page.** When `reload()` of an HTML string page without a history entry is redirected, the page keeps the old address, with or without the `url` observation. The next reload is reported as `navigation`, and the page it starts has the new address.
- [CN] **HTML 字符串页面的刷新被重定向。** 没有历史条目的 HTML 字符串页面执行 `reload()` 且被重定向时，页面保留原地址，是否观察 `url` 结果相同。下一次刷新报成 `navigation`，它开始的页面才是新地址。
- [EN] **Calling the web view again before WebKit has answered.** When the app calls the web view again before WebKit has answered the call before (for example `reload()` and then `goBack()` between two fragments), the leave reason, `isReload` and the address of the page being left can be wrong. The leave and its cleanups still run once.
- [CN] **WebKit 尚未应答时又调用 web view。** 上一次调用还没得到 WebKit 应答，应用又调用 web view（例如在两个片段之间先 `reload()` 再 `goBack()`）时，离开原因、`isReload` 和被离开页面的地址可能不对；离开事件及其清理仍只执行一次。
- [EN] **An HTML string page that is still loading does not follow `pushState`**: it keeps the address it had, and a reload then is reported as `navigation`.
- [CN] **仍在加载的 HTML 字符串页面不跟随 `pushState`**：它保留原地址，此时刷新会报成 `navigation`。
- [EN] **While a page is still loading**, an address the history does not show yet (a `goBack()` inside one document) reaches `info.webPage?.url` when the loading ends or the next page starts. At the next start this holds for a fragment step only: after `goBack()` over a `pushState` on a page that is still loading, the page keeps the pushed address if another load or a reload starts first, and that reload is reported as `navigation`.
- [CN] **页面仍在加载时**，历史记录尚未反映的地址（同一文档内的 `goBack()`）要到加载结束或下一页开始时才写入 `info.webPage?.url`。“下一页开始时”只适用于片段（`#`）的前后退：页面仍在加载时做过 `pushState` 再 `goBack()`，若随后先开始另一次加载或刷新，页面保留 push 的地址，该刷新报成 `navigation`。
- [EN] **Owner and binding.** After `onDestroy()`, or once the owner is gone, `cylObserveWebPages` returns a new binding: forward the delegate callbacks to the binding the last call returned. A call with another owner replaces the owner; a call without one keeps it. An owner released off the main thread destroys the binding on the main thread. After you handed a web view to another owner, the earlier one must not call `onDestroy()` on the shared binding. A call without an owner can still return the old binding, which ends when that owner is gone: inside the previous owner's `deinit`, and, for an owner whose deallocation moves to the main thread (a view controller, a view, a class with `isolated deinit`), after it was released off the main thread until the main queue ran. Pass the next owner in those places.
- [CN] **owner 与 binding。** `onDestroy()` 之后，或 owner 已释放，`cylObserveWebPages` 返回新的 binding：代理回调要转发给最后一次调用返回的 binding。传入另一个 owner 会替换原来的；不传 owner 则保留。owner 在后台线程释放时，binding 在主线程销毁。web view 交给另一个 owner 后，原 owner 不要再对共用的 binding 调用 `onDestroy()`。不传 owner 的调用仍可能拿到旧 binding（它随该 owner 的释放而结束）：在上一个 owner 的 `deinit` 里；以及释放过程会转到主线程的 owner（view controller、view、带 `isolated deinit` 的类）在后台线程释放后、主队列尚未执行之前。这些地方请传入下一个 owner。
- [EN] **The same address loaded again during a redirected commit.** When a reload of A is redirected to B and `load(A)` is called while that commit is on its way, the page can keep address A and the next page is reported as a reload.
- [CN] **重定向提交途中再次加载同一地址。** 对 A 的刷新被重定向到 B，而该提交途中又调用了 `load(A)` 时，页面可能保留地址 A，下一页报成刷新。
- [EN] **Never call `cylObserveWebPages` in the web view's own `deinit`.** When the binding was already destroyed, by `onDestroy()` or by the owner's teardown, the call would create a new one for a web view that is being deallocated, and the app aborts ("Cannot form weak reference"). It is not needed there: the web view's teardown destroys the binding. The same abort happens when `cylObserveWebPages` is called in a `cylWillDealloc` block on the web view, even while the binding is alive.
- [CN] **不要在 web view 自己的 `deinit` 里调用 `cylObserveWebPages`。** binding 已被 `onDestroy()` 或 owner 的释放销毁时，该调用会为正在释放的 web view 新建 binding，应用会中止（"Cannot form weak reference"）。那里本来也不需要：web view 释放时会销毁 binding。在 web view 的 `cylWillDealloc` 回调里调用 `cylObserveWebPages` 同样会中止，即使 binding 还存在。
- [EN] **Destroying from a `webPageDidFail` block.** The leave fires inside that call, so observers that run after yours hear `webPageDidLeave` before `webPageDidFail`, with `isLeft` true.
- [CN] **在 `webPageDidFail` 回调里销毁。** 离开事件在该调用内触发，因此排在你之后的观察者会先收到 `webPageDidLeave`，再收到 `webPageDidFail`，且 `isLeft` 为 true。
- [EN] **No strong `self` in a cleanup, or in a block on the web view** (a nested `[weak self]` also makes the outer block capture `self`: give the outer block `[weak self]` too).
- [CN] **挂在 web view 上的块也不要强引用 `self`**（内层的 `[weak self]` 同样会让外层块捕获 `self`：外层也要写 `[weak self]`）。
- [EN] **No strong `self` in a cleanup.** Controller → web view → page → cleanup → controller is a cycle that closing the screen does not break. Use `[weak self]`, or capture the object to release (`[bridge]`). In `deinit` a weak `self` is already nil, so work that must run at close needs the object itself.
- [CN] **清理块里不要强引用 `self`。** 控制器 → web view → 页面 → 清理块 → 控制器会成环，关闭页面也不会打破。用 `[weak self]`，或只捕获要释放的对象（`[bridge]`）。`deinit` 期间弱引用的 `self` 已是 nil，关闭时必须做的事要捕获对象本身。
- [EN] **A load that is blocked while a page still loads is not reported.** WebKit can fail a load without ever starting it (an app-bound domain). While the current page is committed and still loading, `didFailProvisionalNavigation` leaves that page alone and returns `false`. After the page has finished, such a load is a page of its own that fails. A second case is not reported either: a load of the same address that is blocked again while the page that failed for it is still the current one (the same blocked link tapped twice).
- [CN] **页面仍在加载时被拦截的加载不会上报。** WebKit 可能让一个从未开始的加载直接失败（例如 app-bound 域名限制）。当前页面已提交且仍在加载时，`didFailProvisionalNavigation` 不改动该页面并返回 `false`。页面加载完成之后，这样的加载会作为一个独立的失败页面上报。还有一种情况也不上报：因某地址失败的页面仍是当前页面时，同一地址再次被拦截（例如再点一次同一个被拦截的链接）。
- [EN] **A connection lost after the commit, while the page's own response still arrives,** reaches `didFail` (-1005; on the iOS 17.5 simulator also -1017 for some chunked responses) and the page fails once; forward it as above. WebKit does not always see that the content was cut; it then calls `didFinish`, and the page finishes with part of its content: a response with neither `Content-Length` nor chunked encoding after an orderly close (iOS 17.5 and 27.2 simulators) or a reset (17.5 only), and on 17.5 a chunked response closed in order exactly between two chunks.
- [CN] **页面自身的响应还在接收时，提交后连接中断**，会进入 `didFail`（-1005；在 iOS 17.5 模拟器上，部分分块响应是 -1017），页面失败一次；按上面的方式转发即可。WebKit 并不总能发现内容被截断，这时会调用 `didFinish`，页面带着部分内容完成加载：既没有 `Content-Length` 也不是分块编码的响应，在连接正常关闭后（iOS 17.5 和 27.2 模拟器）或被重置后（仅 17.5）；以及 17.5 上恰好在两个分块之间正常关闭的分块响应。
- [EN] **A cancelled load still leaves the old page.** After stop, a download (`-999`, WebKit 102) or a failed provisional load, `WKWebView` may keep showing the old document, but its page was already left and its cleanups ran: a JavaScript bridge registered there is gone until the next load or a reload.
- [CN] **取消的加载也会离开旧页面。** 停止、下载（`-999`、WebKit 102）或临时导航失败后，`WKWebView` 可能仍显示旧文档，但它的页面已经离开、清理块已经执行：注册在上面的 JavaScript bridge 要到下次加载或刷新才恢复。
- [EN] **Last leave.** Call `pages.onDestroy()` in the `deinit` of the object that owns the web view; with `owner:` alone, blocks on the web view can miss the last `webPageDidLeave`.
- [CN] **最后一次离开。** 在持有 web view 的对象的 `deinit` 里调用 `pages.onDestroy()`；只传 `owner:` 时，挂在 web view 上的块可能收不到最后一次 `webPageDidLeave`。

