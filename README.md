# CYLDeallocBlockExecutor【你好 block，再见 dealloc】/ Hello block, bye-bye dealloc

Hello block，byebye dealloc！一行代码代替 dealloc 完成“self-manager”。
Hello block, bye-bye dealloc! One line replaces `dealloc` for "self-management".

<p align="center">
<a href=""><img src="https://img.shields.io/badge/pod-v1.4.0-brightgreen.svg"></a> <a href=""><img src="https://img.shields.io/badge/Swift-5.0-orange.svg"></a> <a href=""><img src="https://img.shields.io/badge/platform-iOS%2015.0%2B-ff69b4.svg"></a> <a href="https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/workflows/ci.yml"><img src="https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/workflows/ci.yml/badge.svg"></a>
</a>

> **集成？先看下一节“首选集成方式：用 Skill”。 / Integrating? Start with the next section, the Skill.**

中英文对照：每段先中文，后英文；代码只写一份。更详细的用法见 `docs/`（相对路径链接）。
Chinese first, English second in every pair; code is written once. Details are in `docs/` (relative links).

## 首选集成方式：用 Skill 让 AI 助手帮你集成 / Preferred way to integrate: let your AI assistant do it with the Skill

| 中文 | English |
|:--|:--|
| **推荐先用这个。** Skill 文件 [docs/skills/cyl-dealloc-block-executor-integration/SKILL.md](docs/skills/cyl-dealloc-block-executor-integration/SKILL.md) 写给第三方（应用或库）：依赖哪个地址、一行代码代替 `dealloc`、带 key 的生命周期 block、屏幕事件、六个平台的安装与接入、已知的坑、集成后的自检清单。内容来自 CYLTabBarController、CollectionViewClassifyMenu、CYLTableViewPlaceHolder、CYLSearchViewController 的实际用法。 | **Use this first.** The Skill file [docs/skills/cyl-dealloc-block-executor-integration/SKILL.md](docs/skills/cyl-dealloc-block-executor-integration/SKILL.md) is written for third parties (an app or a library): which URL to depend on, one line instead of `dealloc`, keyed lifecycle blocks, screen events, install and host wiring for six platforms, known pitfalls, and a self-check after integrating. It comes from how CYLTabBarController, CollectionViewClassifyMenu, CYLTableViewPlaceHolder and CYLSearchViewController really use this library. |
| 第 1 步（Claude Code）：在你的项目根目录运行下面两行，把 Skill 装进 `.claude/skills/`。其他 AI 助手：把文件放进它的 skills 或规则目录，或直接把链接发给它。 | Step 1 (Claude Code): run the two lines below in your project root to put the Skill into `.claude/skills/`. Other AI assistants: put the file into their skills or rules folder, or just send them the link. |
| 第 2 步：对助手说“按 cyl-dealloc-block-executor-integration 这个 skill，把 CYLDeallocBlockExecutor 集成到我的项目”。助手会选地址和版本、写依赖、加 block，并按清单自检。 | Step 2: tell the assistant "integrate CYLDeallocBlockExecutor into my project with the cyl-dealloc-block-executor-integration skill". It picks the URL and version, writes the dependency, adds the blocks and runs the checklist. |

```bash
mkdir -p .claude/skills/cyl-dealloc-block-executor-integration
curl -fsSL https://raw.githubusercontent.com/ChenYilong/CYLDeallocBlockExecutor/master/docs/skills/cyl-dealloc-block-executor-integration/SKILL.md \
  -o .claude/skills/cyl-dealloc-block-executor-integration/SKILL.md
```

不用 AI 助手也可以直接读 [docs/skills/cyl-dealloc-block-executor-integration/SKILL.md](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/skills/cyl-dealloc-block-executor-integration/SKILL.md)，或看下面的“各平台基本用法”。
Without an AI assistant, read the [Skill file](https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/skills/cyl-dealloc-block-executor-integration/SKILL.md) yourself, or see "Basic use per platform" below.

## 导航 / Contents

1. [首选集成方式：用 Skill / Preferred way: the Skill](#首选集成方式用-skill-让-ai-助手帮你集成--preferred-way-to-integrate-let-your-ai-assistant-do-it-with-the-skill)
2. [与其他框架的区别 / Differences](#与其他框架的区别--differences)
3. [平台与文档 / Platforms and documents](#平台与文档--platforms-and-documents)
4. [各平台基本用法 / Basic use per platform](#各平台基本用法--basic-use-per-platform)
5. [应用场景：CYLTabBarController 换肤 / Scenario: skin switching in CYLTabBarController](#应用场景cyltabbarcontroller-换肤--scenario-skin-switching-in-cyltabbarcontroller)
6. [运行 Demo / Run the demo](#运行-demo--run-the-demo)

## 与其他框架的区别 / Differences

| | 中文 | English |
|:--|:--|:--|
| 1 | 轻量、无污染：基于 `NSObject` 扩展，适用于任何对象，只用 dealloc block 时不做任何 hook。 | Light and clean: an `NSObject` extension for any object; with only dealloc blocks nothing is hooked. |
| 2 | 高性能：对象关联随对象销毁而自动执行 block。 | Fast: the associated object runs the block by itself when the owner is destroyed. |
| 3 | 简单：一行代码代替 `dealloc`；自动检测销毁时机。 | Simple: one line replaces `dealloc`; the destruction moment is detected for you. |
| 4 | 把分散的代码集中：`addObserver` 与 `removeObserver` 写在同一处，即使在分类里。 | Keeps code together: `addObserver` and `removeObserver` live in one place, even in a category. |
| 5 | 生命周期 block（1.4.0）：`UIViewController` 的 15 个事件，可选时机、只执行一次、按 key 替换。 | Lifecycle blocks (1.4.0): 15 `UIViewController` events, with timing, run-once and replace-by-key. |
| 6 | 多平台（1.4.0）：同一套设计，Android、Flutter、React Native、HarmonyOS、微信小程序。 | Cross-platform (1.4.0): one design for Android, Flutter, React Native, HarmonyOS and the WeChat Mini Program. |

（学习交流群：523070828 / Discussion group: 523070828）

## 平台与文档 / Platforms and documents

| 平台 / Platform | 位置 / Location | 详细用法 / Details |
|:--|:--|:--|
| iOS (Swift) | `CYLDeallocBlockExecutor/` | [docs/Usage-iOS.md](docs/Usage-iOS.md), [docs/Lifecycle-Callbacks.md](docs/Lifecycle-Callbacks.md) |
| Android (Kotlin) | `Android/` | [docs/Usage-Android.md](docs/Usage-Android.md) |
| Flutter (Dart) | `Flutter/` | [docs/Usage-Flutter.md](docs/Usage-Flutter.md) |
| React Native (TypeScript) | `ReactNative/` | [docs/Usage-ReactNative.md](docs/Usage-ReactNative.md) |
| HarmonyOS (ArkTS) | `HarmonyOS/` | [docs/Usage-HarmonyOS.md](docs/Usage-HarmonyOS.md) |
| WeChat Mini Program | `MiniProgram/` | [docs/Usage-MiniProgram.md](docs/Usage-MiniProgram.md) |

| 中文 | English |
|:--|:--|
| 监听任意时机、自定义行为、调试日志：[docs/Observing-and-Debugging.md](docs/Observing-and-Debugging.md)。每个功能在每个平台上的对应接口和测试证据，以及评分：[docs/Cross-Platform-API.md](docs/Cross-Platform-API.md)。已解决的 GitHub issues：[docs/Issues.md](docs/Issues.md)。 | Observing any moment, inserting your own behavior, the debug log: [docs/Observing-and-Debugging.md](docs/Observing-and-Debugging.md). Every feature's matching API and test evidence on each platform, with the score: [docs/Cross-Platform-API.md](docs/Cross-Platform-API.md). Resolved GitHub issues: [docs/Issues.md](docs/Issues.md). |

## 各平台基本用法 / Basic use per platform

| 中文 | English |
|:--|:--|
| 所有平台的概念相同：给对象添加 block；block 收到 `owner` 和自己的标识；可以添加多个、按标识或 key 取消；key 相同则替换。销毁块在对象销毁时运行（没有确定销毁的平台上，在明确的销毁事件里运行）。 | The idea is the same everywhere: add blocks to an object; a block gets `owner` and its own identifier; add several, cancel by identifier or key; the same key replaces. Teardown blocks run when the object is destroyed (on platforms without deterministic destruction, in the explicit teardown event). |

### iOS (Swift)

Swift Package Manager (the core, `iOS 15+`; also for another package's `Package.swift`, such as the sub-components of CYLTabBarController):

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor.git", from: "1.5.2"),
],
targets: [
    .target(name: "YourTarget", dependencies: [
        .product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor"),
    ]),
]
```

If your package graph also contains CYLTabBarController or CYLSearchViewController, use the source mirror instead: `.package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git", from: "1.5.2")`, with `package: "CYLDeallocBlockExecutor-Swift"` in the product. Both of them depend on the mirror (CYLTabBarController 1.101.1 and CYLSearchViewController `master`, checked 2026-12-09). One graph must name only one of the two URLs: both URLs together give duplicate targets. The mirror has the same files and tags and downloads about 120 KB instead of about 40 MB.

Example app: open `.examples/CYLDeallocBlockExecutor-Example.xcodeproj` (a hidden folder, so that Carthage does not resolve its packages; in Finder press ⇧⌘. or run `open .examples/CYLDeallocBlockExecutor-Example.xcodeproj`) and run the scheme `CYLDeallocBlockExecutor-Example`.

| 中文 | English |
|:--|:--|
| Xcode：File > Add Package Dependencies，填入仓库地址，选择 `CYLDeallocBlockExecutor`。版本用 `from: "1.4.0"`（标签 1.4.0 已发布）。Swift 代码 `import CYLDeallocBlockExecutor`；Objective-C 代码 `@import CYLDeallocBlockExecutor;`（用 1.3.0 的 `cyl_` 选择子）。`Tests/check-spm-consumers.sh` 用一个 Swift 包和一个 Objective-C 包检查这两种用法。 | Xcode: File > Add Package Dependencies, enter the repository URL, pick `CYLDeallocBlockExecutor`. Use `from: "1.4.0"` (the tag 1.4.0 is published). Swift code uses `import CYLDeallocBlockExecutor`; Objective-C code uses `@import CYLDeallocBlockExecutor;` (with the 1.3.0 `cyl_` selectors). `Tests/check-spm-consumers.sh` checks both uses with one Swift package and one Objective-C package. |

Swift Package Manager assessment, score and plan: [docs/SPM-Support.md](docs/SPM-Support.md).

```swift
// Replace dealloc
foo.cylWillDealloc { owner, identifier in
    NotificationCenter.default.removeObserver(owner.takeUnretainedValue())
}
// A lifecycle block
cylAddLifecycleCallback(for: .viewWillAppear) { owner, identifier, info in /* ... */ }
```

[docs/Usage-iOS.md](docs/Usage-iOS.md)

### Android (Kotlin)

```kotlin
AndroidBinding.install(application)            // once, in Application.onCreate
LifecycleRegistry.of(activity).addLifecycleCallback<MainActivity>(LifecycleEvent.viewWillAppear) { owner, id, info -> /* ... */ }
```

[docs/Usage-Android.md](docs/Usage-Android.md)

### Flutter (Dart)

```dart
class _PageState extends State<Page> with CYLLifecycleMixin<Page> {
  // lifecycle.addLifecycleCallback<_PageState>(LifecycleEvent.viewWillAppear, (owner, id, info) { ... });
}
```

[docs/Usage-Flutter.md](docs/Usage-Flutter.md)

### React Native (TypeScript)

```tsx
const { registry, onLayout } = useLifecycle(owner);
registry.addLifecycleCallback('viewWillAppear', (o, id, info) => { /* ... */ });
```

[docs/Usage-ReactNative.md](docs/Usage-ReactNative.md)

### HarmonyOS (ArkTS)

```typescript
private lifecycle = new LifecycleController<Page>(this);   // forward aboutToAppear, onPageShow, ...
this.lifecycle.registry.addDeallocCallback((owner, id, info) => { /* ... */ }, { key: 'theme' });
```

[docs/Usage-HarmonyOS.md](docs/Usage-HarmonyOS.md)

### WeChat Mini Program (JavaScript)

```javascript
Page(withLifecycle({ onLoad() { this.cylController.registry.addDeallocCallback((page) => { /* ... */ }); } }));
```

[docs/Usage-MiniProgram.md](docs/Usage-MiniProgram.md)

## 应用场景：CYLTabBarController 换肤 / Scenario: skin switching in CYLTabBarController

| 中文 | English |
|:--|:--|
| 原来的换肤 Demo：所有操作都在 setter 里，无需 `dealloc`。把它用到 CYLTabBarController（假设它已依赖本库）：监听与移除配对、深色模式变化时重新换肤、换肤后让只执行一次的布局 block 重新执行。六个平台的写法见 [docs/Scenario-Theme-CYLTabBarController.md](docs/Scenario-Theme-CYLTabBarController.md)。 | The original skin demo keeps everything in a setter, with no `dealloc`. Applied to CYLTabBarController (assuming it already depends on this library): pair the observer with its removal, re-apply the skin on dark-mode changes, and let the one-time layout block run once more after a skin change. The shape on all six platforms is in [docs/Scenario-Theme-CYLTabBarController.md](docs/Scenario-Theme-CYLTabBarController.md). |

```swift
var themeMap: [String: Any]? {
    get { objc_getAssociatedObject(self, &themeMapKey) as? [String: Any] }
    set {
        objc_setAssociatedObject(self, &themeMapKey, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC)
        guard let themeMap = newValue else {
            NotificationCenter.default.removeObserver(self, name: kThemeDidChangeNotification, object: nil)
            return
        }
        // the removal is paired with the add, replaced by key: setting the map twice keeps one block
        cylWillDealloc(key: "theme.removeObserver") { owner, _, _ in
            NotificationCenter.default.removeObserver(owner.takeUnretainedValue())
        }
        NotificationCenter.default.removeObserver(self, name: kThemeDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged(_:)), name: kThemeDidChangeNotification, object: nil)
        themeChanged(with: themeMap)
    }
}
```

![CYLDeallocBlockExecutor](assets/16911207374398.jpg)

| 中文 | English |
|:--|:--|
| 时序图从第 8 步开始看：本库从这里起作用。其他场景（KVO、模拟 `weak`、取代 flag、观察者比控制器活得久）见 [docs/Usage-iOS.md](docs/Usage-iOS.md)。 | In the sequence diagram start at step 8: that is where this library acts. The other scenarios (KVO, simulating `weak`, replacing flags, an observer that outlives its controller) are in [docs/Usage-iOS.md](docs/Usage-iOS.md). |

## 运行 Demo / Run the demo

| 中文 | English |
|:--|:--|
| `Example` 演示自动换肤：用 `UIView` 的扩展管理皮肤，用通知触发，所有 `addObserver` 与 `removeObserver` 都在 setter 里。运行后点击屏幕换主题（背景）。 | `Example` shows automatic skin switching: a `UIView` extension manages the skin, a notification triggers it, and every `addObserver` / `removeObserver` is in the setter. Tap the screen to change the theme (background). |

----------
Posted by [微博@iOS程序犭袁](http://weibo.com/luohanchenyilong/)
原创文章，版权声明：自由转载-非商用-非衍生-保持署名 | [Creative Commons BY-NC-ND 3.0](http://creativecommons.org/licenses/by-nc-nd/3.0/deed.zh)
