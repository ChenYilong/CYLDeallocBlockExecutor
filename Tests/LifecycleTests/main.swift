//
//  main.swift
//  LifecycleTests: runs on a simulator (Tests/run-lifecycle-tests.sh), prints one line per check and a RESULT line.
//
//  Copyright © 2026 https://github.com/ChenYilong . All rights reserved.
//

import UIKit
import ObjectiveC
import WebKit
import Network

var failures: [String] = []
var passes = 0

func check(_ condition: @autoclosure () -> Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    if condition() {
        passes += 1
        print("PASS \(name)")
    } else {
        failures.append(name)
        print("FAIL \(name) \(detail())")
    }
}

var log: [String] = []

final class PlainViewController: UIViewController {}

final class OverridingViewController: UIViewController {
    override func viewDidLoad() {
        log.append("app-before-super")
        super.viewDidLoad()
        log.append("app-after-super")
    }
}

final class PerformingViewController: UIViewController {
    override func viewDidLoad() {
        cylPerformLifecycle(.viewDidLoad, callSuper: { super.viewDidLoad() }) {
            log.append("body")
        }
    }
}

final class RawViewController: UIViewController {
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        log.append("body")
        cylInvokeLifecycleCallbacks(for: .viewDidLayoutSubviews, timing: .end)
    }
}

class PerformBaseViewController: UIViewController {
    override func viewDidLoad() {
        cylPerformLifecycle(.viewDidLoad, callSuper: { super.viewDidLoad() }) { log.append("baseBody") }
    }
}

final class PerformSubViewController: PerformBaseViewController {
    override func viewDidLoad() {
        cylPerformLifecycle(.viewDidLoad, callSuper: { super.viewDidLoad() }) { log.append("subBody") }
    }
}

/// Like a host library's layout: super, core body, raw .end invoke.
class CoreLayoutViewController: UIViewController {
    override init(nibName: String?, bundle: Bundle?) {
        super.init(nibName: nibName, bundle: bundle)
        cylSetManualLifecycleDispatch(true, for: [.viewDidLayoutSubviews], timings: [.end])
        cylAddLifecycleCallback(for: .viewDidLayoutSubviews, key: "core.after") { _, _, _ in log.append("core-after") }
    }
    required init?(coder _: NSCoder) { fatalError() }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        log.append("core-body")
        cylInvokeLifecycleCallbacks(for: .viewDidLayoutSubviews, timing: .end)
    }
}

final class AppPerformLayoutViewController: CoreLayoutViewController {
    override func viewDidLayoutSubviews() {
        cylPerformLifecycle(.viewDidLayoutSubviews, callSuper: { super.viewDidLayoutSubviews() }) { log.append("app-body") }
    }
}

/// Like a host library's base class: no override, registers in init; an app subclass overrides.
class CoreLikeViewController: UIViewController {
    override init(nibName: String?, bundle: Bundle?) {
        super.init(nibName: nibName, bundle: bundle)
        cylAddLifecycleCallback(for: .viewWillAppear, key: "core.viewWillAppear") { _, _, _ in log.append("core") }
    }
    required init?(coder _: NSCoder) { fatalError() }
}

final class AppSubclassViewController: CoreLikeViewController {
    override func viewWillAppear(_ animated: Bool) {
        log.append("app-before")
        super.viewWillAppear(animated)
        log.append("app-after")
    }
}

/// An exchange-style swizzle that another library may install.
var exchangeCalls = 0
extension UIViewController {
    @objc dynamic func cylTestExchangedViewDidAppear(_ animated: Bool) {
        cylTestExchangedViewDidAppear(animated)
        exchangeCalls += 1
    }
    static func cylTestInstallExchange() {
        if let a = class_getInstanceMethod(UIViewController.self, #selector(UIViewController.viewDidAppear(_:))),
           let b = class_getInstanceMethod(UIViewController.self, #selector(UIViewController.cylTestExchangedViewDidAppear(_:))) {
            method_exchangeImplementations(a, b)
        }
    }
}

final class KVOTarget: NSObject {
    @objc dynamic var value = 0
}

final class KVOObserverViewController: UIViewController {
    let target: KVOTarget
    init(target: KVOTarget) {
        self.target = target
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder _: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        // README scenario: add in viewDidLoad, remove at dealloc, no flag.
        let observed = target
        observed.addObserver(self, forKeyPath: "value", options: .new, context: nil)
        cylWillDealloc(key: "kvo.value") { owner, _, _ in
            // swiftlint:disable:next force_cast -- the owner of this test is always an NSObject; a wrong one must crash the test
            observed.removeObserver(owner.takeUnretainedValue() as! NSObject, forKeyPath: "value")
        }
    }
    override func observeValue(forKeyPath _: String?, of _: Any?, change _: [NSKeyValueChangeKey: Any]?, context _: UnsafeMutableRawPointer?) {
        // The test checks that the observer is removed before dealloc; the notifications are not used.
    }
}

var executeRuns: [String] = []

/// The 1.2.0 API is deprecated on purpose: the test calls it from a deprecated context, reached by selector, so the build has no warning.
final class DeprecatedAPICaller: NSObject {
    @available(*, deprecated)
    @objc func addThreeBlocks(_ object: NSObject) {
        object.cyl_executeAtDealloc { executeRuns.append("a") }
        object.cyl_executeAtDealloc { executeRuns.append("b") }
        object.cyl_executeAtDealloc { executeRuns.append("c") }
    }
}

/// Issue #8: a view-like observer that outlives its view controller.
final class ViewObserver: NSObject {
    unowned(unsafe) var viewController: UIViewController?
    let onDeinit: () -> Void
    init(onDeinit: @escaping () -> Void) {
        self.onDeinit = onDeinit
        super.init()
    }
    deinit { onDeinit() }
    override func observeValue(forKeyPath _: String?, of _: Any?, change _: [NSKeyValueChangeKey: Any]?, context _: UnsafeMutableRawPointer?) {
        // The test checks that the observer is removed before dealloc; the notifications are not used.
    }
}

func appear(_ vc: UIViewController, in window: UIWindow) {
    window.rootViewController = vc
    window.makeKeyAndVisible()
    vc.view.layoutIfNeeded()
}

func runTests(window: UIWindow) {
    // 1. Three timings on a class that does not override.
    log = []
    let plain = PlainViewController()
    for timing in CYLLifecycleTiming.allCases {
        plain.cylAddLifecycleCallback(for: .viewDidLoad, timing: timing) { _, _, info in log.append("\(info.timing)") }
    }
    plain.loadViewIfNeeded()
    check(log == ["beforeSuper", "afterSuper", "end"], "automatic timings, no override", "\(log)")

    // 2. Overriding class: before/after around UIKit inside super, no automatic end.
    log = []
    let overriding = OverridingViewController()
    for timing in CYLLifecycleTiming.allCases {
        overriding.cylAddLifecycleCallback(for: .viewDidLoad, timing: timing) { _, _, info in log.append("\(info.timing)") }
    }
    overriding.loadViewIfNeeded()
    check(log == ["app-before-super", "beforeSuper", "afterSuper", "app-after-super"], "automatic timings, override", "\(log)")

    // 3. cylPerformLifecycle: all timings, no double firing.
    log = []
    let performing = PerformingViewController()
    for timing in CYLLifecycleTiming.allCases {
        performing.cylAddLifecycleCallback(for: .viewDidLoad, timing: timing) { _, _, info in log.append("\(info.timing)") }
    }
    performing.loadViewIfNeeded()
    check(log == ["beforeSuper", "afterSuper", "body", "end"], "cylPerformLifecycle order, no double fire", "\(log)")

    // 4. Raw manual .end with automatic .afterSuper on the same event (a host library's layout block).
    log = []
    let raw = RawViewController()
    raw.cylSetManualLifecycleDispatch(true, for: [.viewDidLayoutSubviews], timings: [.end])
    raw.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .afterSuper) { _, _, _ in log.append("afterSuper") }
    raw.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end, invokeOnce: true, key: "layoutBlock") { _, _, _ in log.append("end1") }
    raw.loadViewIfNeeded()
    raw.view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    raw.view.setNeedsLayout(); raw.view.layoutIfNeeded()
    raw.view.setNeedsLayout(); raw.view.layoutIfNeeded()
    check(log.filter { $0 == "end1" }.count == 1, "invoke once (manual end)", "\(log)")
    check(log.filter { $0 == "afterSuper" }.count == 2 && log.filter { $0 == "body" }.count == 2, "automatic afterSuper beside manual end", "\(log)")
    check(log.prefix(3) == ["afterSuper", "body", "end1"], "manual end after the override body", "\(log)")
    log = []
    raw.cylRearmLifecycleCallback(key: "layoutBlock")
    raw.view.setNeedsLayout(); raw.view.layoutIfNeeded()
    check(log.contains("end1"), "re-arm runs an invoke-once block again", "\(log)")
    log = []
    raw.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end, invokeOnce: true, key: "layoutBlock") { _, _, _ in log.append("end2") }
    raw.view.setNeedsLayout(); raw.view.layoutIfNeeded()
    check(log.contains("end2") && !log.contains("end1"), "replace by key (and replacement re-arms)", "\(log)")

    // 5. Several blocks, order, identifiers, typed owner, cancel one, cancel all.
    log = []
    let order = PlainViewController()
    var ids: [UInt] = []
    var ownerTyped = false
    for index in 0..<3 {
        ids.append(order.cylAddLifecycleCallback(for: .viewWillLayoutSubviews) { owner, identifier, _ in
            ownerTyped = owner === order
            log.append("\(index):\(identifier)")
        })
    }
    order.cylCancelLifecycleCallback(identifier: ids[1])
    order.loadViewIfNeeded()
    order.view.setNeedsLayout(); order.view.layoutIfNeeded()
    check(log.first == "0:\(ids[0])" && log.dropFirst().first == "2:\(ids[2])" && !log.contains("1:\(ids[1])"),
          "order by identifier, cancel one", "\(log) \(ids)")
    check(ownerTyped, "typed owner")
    log = []
    order.cylCancelAllLifecycleCallbacks(for: .viewWillLayoutSubviews)
    order.view.setNeedsLayout(); order.view.layoutIfNeeded()
    check(log.isEmpty, "cancel all", "\(log)")

    // 6. A block that cancels a later one, and a block that adds a block.
    log = []
    let mutating = PlainViewController()
    var laterID: UInt = 0
    mutating.cylAddLifecycleCallback(for: .viewDidLoad) { owner, _, _ in
        log.append("first")
        owner.cylCancelLifecycleCallback(identifier: laterID)
        owner.cylAddLifecycleCallback(for: .viewWillLayoutSubviews) { _, _, _ in log.append("added") }
    }
    laterID = mutating.cylAddLifecycleCallback(for: .viewDidLoad) { _, _, _ in log.append("later") }
    mutating.loadViewIfNeeded()
    mutating.view.setNeedsLayout(); mutating.view.layoutIfNeeded()
    check(log.first == "first" && !log.contains("later") && log.contains("added"), "add/cancel from inside a block", "\(log)")

    // 7. Core-like class registering in init, app subclass overriding.
    log = []
    let app = AppSubclassViewController(nibName: nil, bundle: nil)
    app.loadViewIfNeeded()
    app.beginAppearanceTransition(true, animated: false); app.endAppearanceTransition()
    check(log == ["app-before", "core", "app-after"], "core block inside an app subclass's super call", "\(log)")

    // 8. Appearance events with info, window-hosted; exchange-style swizzle installed after the hooks.
    let exchangeFirst = CommandLine.arguments.contains("-exchangeFirst")
    if !exchangeFirst { UIViewController.cylTestInstallExchange() }
    print("INFO exchange swizzle installed \(exchangeFirst ? "before" : "after") the lifecycle hooks")
    log = []
    exchangeCalls = 0
    let appearing = PlainViewController()
    var animatedFlags: [Bool?] = []
    for event in [CYLLifecycleEvent.viewWillAppear, .viewIsAppearing, .viewDidAppear] {
        appearing.cylAddLifecycleCallback(for: event) { _, _, info in log.append("\(event)"); animatedFlags.append(info.animated) }
    }
    appearing.loadViewIfNeeded()
    appearing.beginAppearanceTransition(true, animated: true); appearing.endAppearanceTransition()
    check(log.contains("viewWillAppear") && log.contains("viewDidAppear"), "appearance events fire", "\(log)")
    check(log.filter { $0 == "viewDidAppear" }.count == 1 && exchangeCalls >= 1, "exchange swizzle after hooks: one fire, exchange runs", "\(log) exchange=\(exchangeCalls)")
    check(animatedFlags.allSatisfy { $0 != nil }, "info.animated set")
    print("INFO viewIsAppearing fired: \(log.contains("viewIsAppearing"))")

    // 9. Disappearance.
    log = []
    let next = PlainViewController()
    appearing.cylAddLifecycleCallback(for: .viewWillDisappear) { _, _, _ in log.append("willDisappear") }
    appearing.cylAddLifecycleCallback(for: .viewDidDisappear) { _, _, _ in log.append("didDisappear") }
    appearing.beginAppearanceTransition(false, animated: false); appearing.endAppearanceTransition()
    check(log == ["willDisappear", "didDisappear"], "disappearance events", "\(log)")
    _ = next

    // 10. Trait change (dark mode skin hook), safe area, layout margins.
    log = []
    var previous: UITraitCollection?
    appear(appearing, in: window)
    let traitIdentifier = appearing.cylAddLifecycleCallback(for: .traitCollectionDidChange) { owner, _, info in
        previous = info.previousTraitCollection
        log.append("trait:\(owner.traitCollection.userInterfaceStyle.rawValue)")
    }
    let safeAreaIdentifier = appearing.cylAddLifecycleCallback(for: .viewSafeAreaInsetsDidChange) { _, _, _ in log.append("safeArea") }
    let marginsIdentifier = appearing.cylAddLifecycleCallback(for: .viewLayoutMarginsDidChange) { _, _, _ in log.append("margins") }
    window.overrideUserInterfaceStyle = .dark
    window.layoutIfNeeded(); appearing.view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    check(log.contains("trait:2") && previous != nil, "traitCollectionDidChange with previous traits", "\(log)")
    appearing.additionalSafeAreaInsets = UIEdgeInsets(top: 10, left: 0, bottom: 0, right: 0)
    appearing.view.layoutIfNeeded()
    check(log.contains("safeArea"), "viewSafeAreaInsetsDidChange", "\(log)")
    appearing.view.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 3, leading: 33, bottom: 3, trailing: 33)
    appearing.view.layoutIfNeeded()
    check(log.contains("margins"), "viewLayoutMarginsDidChange", "\(log)")
    // Cancel the three: left registered, a late layout pass of the scene (the rotation of step 13) writes into the log of a later test.
    for identifier in [traitIdentifier, safeAreaIdentifier, marginsIdentifier] { appearing.cylCancelLifecycleCallback(identifier: identifier) }

    // 11. Parent moves.
    log = []
    let child = PlainViewController()
    var parents: [UIViewController?] = []
    child.cylAddLifecycleCallback(for: .willMoveToParent) { _, _, info in log.append("will"); parents.append(info.parent) }
    child.cylAddLifecycleCallback(for: .didMoveToParent) { _, _, info in log.append("did"); parents.append(info.parent) }
    appearing.addChild(child); child.didMove(toParent: appearing)
    check(log == ["will", "did"] && parents.allSatisfy { $0 === appearing }, "willMove/didMove with parent", "\(log)")

    // 12. Memory warning.
    log = []
    appearing.cylAddLifecycleCallback(for: .didReceiveMemoryWarning) { _, _, _ in log.append("memory") }
    UIApplication.shared.perform(NSSelectorFromString("_performMemoryWarning"))
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    if !log.contains("memory") { appearing.didReceiveMemoryWarning() }
    check(log.contains("memory"), "didReceiveMemoryWarning", "\(log)")


    // 14. Dealloc aligned: shared identifiers, order, info, keyed replacement, 1.3.0 API.
    log = []
    autoreleasepool {
        let object = PlainViewController()
        let a = object.cylWillDealloc { _, identifier in log.append("old:\(identifier)") }
        let b = object.cylAddLifecycleCallback(for: .viewDidLoad) { _, _, _ in /* only the registration is tested */ }
        let c = object.cylWillDealloc(callback: { _, identifier, info in log.append("new:\(identifier):\(info.isDealloc):\(info.timing)") })
        object.cylWillDealloc(key: "k") { _, _, _ in log.append("key1") }
        object.cylWillDealloc(key: "k") { _, _, _ in log.append("key2") }
        check(a < b && b < c, "one identifier sequence for dealloc and lifecycle", "\(a) \(b) \(c)")
    }
    check(log.count == 3 && log[0].hasPrefix("old:") && log[1] == "new:3:true:end" && log[2] == "key2", "dealloc order, info, keyed replacement", "\(log)")

    // 15. README KVO scenario: viewDidLoad never runs, dealloc does; and the normal path.
    let kvoTarget = KVOTarget()
    autoreleasepool { _ = KVOObserverViewController(target: kvoTarget) }
    check(kvoTarget.observationInfo == nil, "KVO: no viewDidLoad, nothing to remove")
    var observedWhileAlive = false
    autoreleasepool {
        let observer = KVOObserverViewController(target: kvoTarget)
        observer.loadViewIfNeeded()
        observedWhileAlive = kvoTarget.observationInfo != nil
    }
    kvoTarget.value = 1
    check(observedWhileAlive && kvoTarget.observationInfo == nil, "KVO: observer removed by the dealloc block (README, no flag)")

    // 16. Nested cylPerformLifecycle (base and subclass).
    log = []
    let nested = PerformSubViewController()
    for timing in CYLLifecycleTiming.allCases {
        nested.cylAddLifecycleCallback(for: .viewDidLoad, timing: timing) { _, _, info in log.append("\(info.timing)") }
    }
    nested.loadViewIfNeeded()
    check(log == ["beforeSuper", "afterSuper", "baseBody", "subBody", "end"], "nested cylPerformLifecycle fires each timing once", "\(log)")

    // 17. Core override with raw .end, app subclass with cylPerformLifecycle.
    log = []
    let coreApp = AppPerformLayoutViewController(nibName: nil, bundle: nil)
    coreApp.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end) { _, _, _ in log.append("end-block") }
    coreApp.loadViewIfNeeded()
    log = []
    coreApp.view.setNeedsLayout(); coreApp.view.layoutIfNeeded()
    check(log == ["core-after", "core-body", "end-block", "app-body"], "core raw .end inside an app's cylPerformLifecycle", "\(log)")

    // 18. UIKit subclasses.
    for (name, controller) in [("UITableViewController", UITableViewController(style: .insetGrouped) as UIViewController),
                               ("UINavigationController", UINavigationController(rootViewController: UIViewController()))] {
        log = []
        controller.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .afterSuper) { _, _, _ in log.append("after") }
        controller.cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end) { _, _, _ in log.append("end") }
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 300, height: 500)
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        print("INFO \(name): viewDidLayoutSubviews .afterSuper fired: \(log.contains("after")), .end fired: \(log.contains("end"))")
        log = []
        controller.cylAddLifecycleCallback(for: .viewWillAppear) { _, _, _ in log.append("willAppear") }
        controller.beginAppearanceTransition(true, animated: false); controller.endAppearanceTransition()
        check(log.contains("willAppear"), "\(name): viewWillAppear .afterSuper fires", "\(log)")
    }

    // 19. Core / app isolation: the app cancels all on a core-like subclass; keyed core blocks survive.
    log = []
    let isolationTarget = KVOTarget()
    autoreleasepool {
        let isolated = PlainViewController()
        let observed = isolationTarget
        isolated.cylAddLifecycleCallback(for: .viewWillLayoutSubviews, key: "test.sample.willLayout") { _, _, _ in log.append("core") }
        isolated.cylAddLifecycleCallback(for: .viewWillLayoutSubviews) { _, _, _ in log.append("app") }
        observed.addObserver(isolated, forKeyPath: "value", options: .new, context: nil)
        isolated.cylWillDealloc(key: "test.sample.kvo") { owner, _, _ in
            // swiftlint:disable:next force_cast -- the owner of this test is always an NSObject; a wrong one must crash the test
            observed.removeObserver(owner.takeUnretainedValue() as! NSObject, forKeyPath: "value")
        }
        // The app's broad calls.
        isolated.cylCancelAllLifecycleCallbacks(for: .viewWillLayoutSubviews)
        isolated.cylCancelAllDeallocCallbacks()
        isolated.loadViewIfNeeded()
        isolated.view.setNeedsLayout(); isolated.view.layoutIfNeeded()
        check(log.contains("core") && !log.contains("app"), "isolation: app cancel-all keeps the core's keyed blocks", "\(log)")
    }
    check(isolationTarget.observationInfo == nil, "isolation: app cancel-all keeps the core's keyed dealloc block")

    // 20. The core re-arms its block by key; the app's run-once block does not run again.
    log = []
    let rearmed = PlainViewController()
    rearmed.cylAddLifecycleCallback(for: .viewWillLayoutSubviews, invokeOnce: true, key: "test.sample.layoutBlock") { _, _, _ in log.append("core") }
    rearmed.cylAddLifecycleCallback(for: .viewWillLayoutSubviews, invokeOnce: true) { _, _, _ in log.append("app") }
    rearmed.loadViewIfNeeded()
    rearmed.view.setNeedsLayout(); rearmed.view.layoutIfNeeded()
    log = []
    rearmed.cylRearmLifecycleCallback(key: "test.sample.layoutBlock")
    rearmed.view.setNeedsLayout(); rearmed.view.layoutIfNeeded()
    check(log == ["core"], "isolation: core re-arms by key, app's run-once block stays fired", "\(log)")
    log = []
    rearmed.cylRearmLifecycleCallbacks(for: .viewWillLayoutSubviews)
    rearmed.view.setNeedsLayout(); rearmed.view.layoutIfNeeded()
    check(log == ["app"], "isolation: re-arm by event skips keyed blocks", "\(log)")
    log = []
    check(rearmed.cylCancelLifecycleCallback(key: "test.sample.layoutBlock"), "cancel by key returns true")
    rearmed.cylRearmLifecycleCallbacks(for: .viewWillLayoutSubviews)
    rearmed.view.setNeedsLayout(); rearmed.view.layoutIfNeeded()
    check(log == ["app"], "cancel by key removes only that block", "\(log)")
    let deallocKeyed = NSObject()
    deallocKeyed.cylWillDealloc(key: "k") { _, _, _ in log.append("never") }
    check(deallocKeyed.cylCancelDeallocCallback(key: "k") && !deallocKeyed.cylCancelDeallocCallback(key: "k"), "cancel dealloc block by key")

    // 21. Issue #3: cyl_executeAtDealloc several times on one object: nothing runs early, each block runs once at dealloc.
    executeRuns = []
    autoreleasepool {
        let multi = NSObject()
        _ = DeprecatedAPICaller().perform(NSSelectorFromString("addThreeBlocks:"), with: multi)
        check(executeRuns.isEmpty, "issue #3: cyl_executeAtDealloc x3, no block runs when a later one is added", "\(executeRuns)")
    }
    check(executeRuns.sorted() == ["a", "b", "c"], "issue #3: cyl_executeAtDealloc x3, every block runs exactly once at dealloc", "\(executeRuns)")
    var willDeallocRuns: [String] = []
    autoreleasepool {
        let multi = NSObject()
        for name in ["a", "b", "c"] {
            multi.cylWillDealloc { _, _ in willDeallocRuns.append(name) }
            check(willDeallocRuns.isEmpty, "issue #3: cylWillDealloc(selfCallback:) adding \(name) runs no block")
        }
    }
    check(willDeallocRuns == ["a", "b", "c"], "issue #3: cylWillDealloc(selfCallback:) x3 runs every block exactly once, in order", "\(willDeallocRuns)")

    // 22. Issue #5: identifiers ascend from 1, 0 is never returned, cancel returns true once and then false.
    let identified = NSObject()
    let identifiers = (0..<3).map { _ in identified.cylWillDealloc { _, _ in log.append("identified") } }
    check(identifiers == [1, 2, 3] && !identifiers.contains(cylDeallocCallbackIllegalIdentifier), "issue #5: identifiers ascend from 1, never 0", "\(identifiers)")
    check(identified.cylCancelDeallocCallback(identifier: identifiers[1]) && !identified.cylCancelDeallocCallback(identifier: identifiers[1]),
          "issue #5: cancel(identifier:) returns true once, then false")
    check(!identified.cylCancelDeallocCallback(identifier: cylDeallocCallbackIllegalIdentifier), "issue #5: cancel(identifier: 0) returns false")
    // Cancel the later tasks by comparing identifiers: only the earlier block runs.
    var cancelLater: [String] = []
    autoreleasepool {
        let object = NSObject()
        var taskIDs: [UInt] = []
        for name in ["first", "second", "third"] {
            taskIDs.append(object.cylWillDealloc { _, _ in cancelLater.append(name) })
        }
        let threshold = taskIDs[0]
        let cancelled = taskIDs.filter { $0 > threshold }.map { object.cylCancelDeallocCallback(identifier: $0) }
        check(cancelled == [true, true], "issue #5: cancelling every identifier above the first returns true", "\(cancelled)")
    }
    check(cancelLater == ["first"], "issue #5: cancelled later tasks do not run, the earlier one does", "\(cancelLater)")

    // 23. Issue #8: an observer outlives the view controller that it observes with KVO.
    for viewLoaded in [true, false] {
        let label = viewLoaded ? "view loaded" : "view not loaded"
        var blockRan = false
        var observerDeallocated = false
        var observer: ViewObserver? = ViewObserver { observerDeallocated = true }
        autoreleasepool {
            let viewController = PlainViewController()
            if viewLoaded { viewController.loadViewIfNeeded() }
            observer?.viewController = viewController
            viewController.addObserver(observer!, forKeyPath: "view", options: .new, context: nil)
            viewController.cylWillDealloc { [weak observer] owner, _ in
                blockRan = true
                guard let observer = observer else { return }
                // swiftlint:disable:next force_cast -- the owner of this test is always an NSObject; a wrong one must crash the test
                (owner.takeUnretainedValue() as! NSObject).removeObserver(observer, forKeyPath: "view")
                observer.viewController = nil
            }
        }
        check(blockRan, "issue #8 (\(label)): the view controller's dealloc block ran")
        check(observer?.viewController == nil, "issue #8 (\(label)): the observer's view controller reference is nil")
        check(observer != nil && !observerDeallocated, "issue #8 (\(label)): the observer outlives the view controller without a crash")
        observer = nil
        check(observerDeallocated, "issue #8 (\(label)): the observer deallocates afterwards")
    }

    // 13. Size transition: rotate the scene (asynchronous), then finish.
    var sizes: [CGSize] = []
    appearing.cylAddLifecycleCallback(for: .viewWillTransition, timing: .beforeSuper) { _, _, info in
        if let size = info.size { sizes.append(size) }
    }
    let rotationRequestedAt = Date()
    let orientationBefore = window.windowScene?.interfaceOrientation
    print("INFO scene orientation before the rotation request: \(orientationBefore?.rawValue ?? -1)")
    if #available(iOS 16.0, *) {
        // A request for the orientation the scene already has makes no transition: ask for portrait then.
        let target: UIInterfaceOrientationMask = orientationBefore == .landscapeRight ? .portrait : .landscapeRight
        window.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { error in
            print("INFO geometry update error: \(error)")
        }
    }
    // The rotation is asynchronous and slow on a loaded runner (CI once showed it later than 2 s): wait for it, at most 20 s,
    // then let the rest of its layout pass land here, so none of it falls into a later test.
    func waitForRotation(_ then: @escaping () -> Void) {
        let waited = Date().timeIntervalSince(rotationRequestedAt)
        if sizes.isEmpty && waited < 20 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { waitForRotation(then) }
            return
        }
        print("INFO scene rotation seen: \(!sizes.isEmpty), after \(String(format: "%.1f", waited)) s, orientation now \(window.windowScene?.interfaceOrientation.rawValue ?? -1)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { then() }
    }
    waitForRotation {
        check(!sizes.isEmpty, "viewWillTransition with size (scene rotation)", "\(sizes)")
        runObservableTests(window: window)
        runCallbackModelTests()
        runWebPageTests()
        for (name, passed) in CYLRunObjCCompatChecks().sorted(by: { $0.key < $1.key }) {
            check(passed.boolValue, name)
        }
        Task { @MainActor in
            await runWebPageConnectionLossTests()
            await runWebPageAsyncTests()
            print("RESULT: \(failures.isEmpty ? "PASS" : "FAIL") \(passes) passed, \(failures.count) failed \(failures)")
            fflush(stdout)
            exit(failures.isEmpty ? 0 : 1)
        }
    }
}

/// Runs its block when it is released: the block of a callback that holds it is being dropped.
final class OnDeinit {
    private let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    deinit { run() }
}

/// Owners of a check that hung: releasing one on the main thread would hang the whole run.
var stuckOwners: [NSObject] = []

/// Drops a callback whose captured object calls back into the same owner when it is released. `drop` runs on another thread:
/// on the lock of the model the call would never return.
func checkDropDoesNotHang(_ name: String, add: (NSObject, OnDeinit) -> UInt, drop: @escaping (NSObject, UInt) -> Void) {
    let owner = NSObject()
    unowned(unsafe) let unretained = owner
    var released = false
    var identifier: UInt = 0
    autoreleasepool {
        let token = OnDeinit {
            _ = unretained.cylCancelDeallocCallback(key: "cyl.test.hang")
            _ = unretained.cylCancelLifecycleCallback(key: "cyl.test.hang")
            released = true
        }
        identifier = add(owner, token)
    }
    let done = DispatchSemaphore(value: 0)
    let added = identifier
    DispatchQueue.global().async {
        drop(owner, added)
        done.signal()
    }
    let returned = done.wait(timeout: .now() + 20) == .success
    if !returned { stuckOwners.append(owner) }
    check(returned && released, name, returned ? "the callback was not released" : "hung")
}

/// A dealloc block adds a block to the owner that is going away. Nothing of it may stay at the owner's address: an object
/// allocated there later must run its own blocks. `add` is what the dying owner does, `prepare` what it gets before. The
/// allocator promises no reuse, so a round without a reused address is repeated.
func checkAddingToADyingOwner(_ name: String, prepare: ((NSObject) -> Void)? = nil, add: @escaping (NSObject) -> Void) {
    let rounds = 200
    var reused = 0
    var ran = 0
    var firstIdentifiers: Set<UInt> = []
    var attempts = 0
    repeat {
        attempts += 1
        ran = 0
        firstIdentifiers = []
        var dying: Set<ObjectIdentifier> = []
        for _ in 0..<rounds {
            autoreleasepool {
                let owner = NSObject()
                dying.insert(ObjectIdentifier(owner))
                prepare?(owner)
                owner.cylWillDealloc(callback: { unowned, _, _ in
                    guard let owner = unowned.takeUnretainedValue() as? NSObject else { return }
                    add(owner)
                })
            }
        }
        var later: [NSObject] = (0..<rounds).map { _ in NSObject() }
        for owner in later {
            if dying.contains(ObjectIdentifier(owner)) { reused += 1 }
            firstIdentifiers.insert(owner.cylWillDealloc(callback: { _, _, _ in ran += 1 }))
        }
        later.removeAll()
    } while reused == 0 && attempts < 20
    check(reused > 0 && ran == rounds && firstIdentifiers == [1], name,
          "reused addresses \(reused), blocks run \(ran) of \(rounds), first identifiers \(firstIdentifiers.sorted())")
}

/// Holds something that runs `onRelease` on `owner`, which may be in its teardown: no weak reference is possible then.
func dyingOwnerToken(_ owner: NSObject, onRelease: @escaping (NSObject) -> Void) -> OnDeinit {
    unowned(unsafe) let unretained = owner
    return OnDeinit { onRelease(unretained) }
}

var lateBlockRuns = 0

func runDyingOwnerTests() {
    checkAddingToADyingOwner("a dealloc block adding a block leaves nothing at the address") { owner in
        owner.cylWillDealloc(callback: { _, _, _ in lateBlockRuns += 1 })
    }
    check(lateBlockRuns == 0, "a block added during a teardown does not run, as before", "\(lateBlockRuns)")
    // The blocks added before the teardown all run, also next to an executor and when one of them adds another.
    var early: [String] = []
    autoreleasepool {
        let owner = NSObject()
        owner.cyl_executeAtDealloc { early.append("executor") }
        owner.cylWillDealloc(callback: { unowned, _, _ in
            early.append("first")
            (unowned.takeUnretainedValue() as? NSObject)?.cyl_executeAtDealloc { early.append("late") }
        })
        owner.cylWillDealloc(callback: { _, _, _ in early.append("second") })
    }
    check(early.sorted() == ["executor", "first", "second"], "blocks added before the teardown all run", "\(early)")
    checkAddingToADyingOwner("a dealloc block adding a keyed block leaves nothing at the address") { owner in
        owner.cylWillDealloc(key: "cyl.test.late") { _, _, _ in }
    }
    checkAddingToADyingOwner("a dealloc block adding a lifecycle block leaves nothing at the address") { owner in
        owner.cylAddLifecycleCallback(for: .didReceiveMemoryWarning) { _, _, _ in }
    }
    checkAddingToADyingOwner("a dealloc block adding an executor block leaves nothing at the address") { owner in
        owner.cyl_executeAtDealloc { }
    }
    func again(_ owner: NSObject) {
        owner.cylWillDealloc(callback: { unowned, _, _ in
            if let owner = unowned.takeUnretainedValue() as? NSObject { again(owner) }
        })
    }
    checkAddingToADyingOwner("a dealloc block that always adds itself again ends", add: again)
    checkAddingToADyingOwner("what the release of a late block adds is dropped too") { owner in
        let token = dyingOwnerToken(owner) { $0.cylWillDealloc(callback: { _, _, _ in }) }
        owner.cylWillDealloc(callback: { _, _, _ in _ = token })
    }
    var executorRuns = 0
    checkAddingToADyingOwner("executors added by the release of a late executor are dropped") { owner in
        let token = dyingOwnerToken(owner) { object in
            for _ in 0..<40 { object.cyl_executeAtDealloc { executorRuns += 1 } }
        }
        owner.cyl_executeAtDealloc { _ = token }
    }
    check(executorRuns == 0, "none of those executors runs", "\(executorRuns)")
    checkAddingToADyingOwner("what the release of a lifecycle block adds does not stay at the address", prepare: { owner in
        let token = dyingOwnerToken(owner) { $0.cylWillDealloc(callback: { _, _, _ in }) }
        owner.cylAddLifecycleCallback(for: .didReceiveMemoryWarning) { _, _, _ in _ = token }
    }, add: { _ in })
}

/// Drops a global callback that holds the last reference to an object with a block of this library: that object's teardown
/// takes the lock of `CYLLifecycleCenter`. `drop` runs on another thread, so a hang is seen; the lock stays held then, and the
/// run ends here.
func checkCenterDropDoesNotHang(_ name: String, add: (NSObject) -> UInt, drop: @escaping (UInt) -> Void) {
    var released = false
    var identifier: UInt = 0
    autoreleasepool {
        let captured = NSObject()
        captured.cylWillDealloc(callback: { _, _, _ in released = true })
        identifier = add(captured)
    }
    let done = DispatchSemaphore(value: 0)
    let added = identifier
    DispatchQueue.global().async {
        drop(added)
        done.signal()
    }
    if done.wait(timeout: .now() + 20) != .success {
        check(false, name, "hung")
        print("RESULT: FAIL \(passes) passed, \(failures.count) failed \(failures)")
        fflush(stdout)
        exit(1)
    }
    check(released, name, "the captured object was not released")
    CYLLifecycleCenter.reset()
}

func runCenterDropTests() {
    CYLLifecycleCenter.reset()
    let key = "cyl.test.center"
    checkCenterDropDoesNotHang("a second whileUserScrolls does not hang", add: { captured in
        CYLLifecycleCenter.whileUserScrolls(key: key, pause: { _ = captured }, resume: {})
        return 0
    }, drop: { _ in CYLLifecycleCenter.whileUserScrolls(key: key, pause: {}, resume: {}) })
    let keyed: (NSObject) -> UInt = { captured in
        CYLLifecycleCenter.addCallback(for: .didReceiveMemoryWarning, key: key) { _, _, _ in _ = captured }
    }
    let unkeyed: (NSObject) -> UInt = { captured in
        CYLLifecycleCenter.addCallback(for: .didReceiveMemoryWarning) { _, _, _ in _ = captured }
    }
    checkCenterDropDoesNotHang("cancelling a global callback by key does not hang", add: keyed) { _ in
        CYLLifecycleCenter.cancelCallback(key: key)
    }
    checkCenterDropDoesNotHang("cancelling a global callback by identifier does not hang", add: unkeyed) { identifier in
        CYLLifecycleCenter.cancelCallback(identifier: identifier)
    }
    let observer: (NSObject) -> UInt = { captured in CYLLifecycleCenter.addDeallocObserver(key: key) { _, _ in _ = captured } }
    checkCenterDropDoesNotHang("replacing a dealloc observer does not hang", add: observer) { _ in
        CYLLifecycleCenter.addDeallocObserver(key: key) { _, _ in }
    }
    checkCenterDropDoesNotHang("cancelling a dealloc observer does not hang", add: observer) { identifier in
        CYLLifecycleCenter.cancelDeallocObserver(identifier: identifier)
    }
    checkCenterDropDoesNotHang("resetting the global callbacks does not hang", add: unkeyed) { _ in CYLLifecycleCenter.reset() }
}

/// A target of the weak object checks.
final class WeakTarget: NSObject {
    let name = "target"
}
/// A target that is no `NSObject`, so that Swift's own weak reference holds it.
final class PlainSwiftTarget {
    let name = "plain"
}

/// A view that the library keeps something for, without a lifecycle block or forward, is not tracked: no KVO, and a
/// screen block added later behaves as on a plain view.
func runViewWithoutLifecycleInterestChecks(_ window: UIWindow) {
    CYLLifecycleCenter.reset()
    let partner = NSObject()
    let storage: [(String, (UIView) -> Void)] = [
        ("a weak key", { $0.cylSetWeakObject(partner, forKey: "delegate") }),
        ("a dealloc block", { $0.cylWillDealloc(callback: { _, _, _ in /* never read */ }) }),
    ]
    for (name, prepare) in storage {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        prepare(view)
        window.addSubview(view)
        check(!NSStringFromClass(object_getClass(view)!).hasPrefix("NSKVONotifying_"), "\(name) alone: the view gets no KVO")
        var entered = 0
        view.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in entered += 1 }
        check(entered == 1, "\(name) alone: a didEnterScreen block added on screen runs once", "\(entered)")
        view.removeFromSuperview()
    }

    // A view that was tracked stays tracked after its last lifecycle block is cancelled.
    let left = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    let first = left.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in /* cancelled below */ }
    window.addSubview(left)
    _ = left.cylCancelLifecycleCallback(identifier: first)
    left.removeFromSuperview()
    var leaves = 0
    left.cylAddLifecycleCallback(for: .didLeaveScreen) { _, _, _ in leaves += 1 }
    check(leaves == 0, "cancelled, removed, then a didLeaveScreen block off screen: it does not run", "\(leaves)")

    let back = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    let cancelled = back.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in /* cancelled below */ }
    window.addSubview(back)
    _ = back.cylCancelLifecycleCallback(identifier: cancelled)
    back.removeFromSuperview()
    var heard = 0
    CYLLifecycleCenter.addCallback(for: .didEnterScreen) { owner, _, _ in if owner === back { heard += 1 } }
    window.addSubview(back)
    check(heard == 1, "cancelled, removed, then a global observer: it hears the view come back", "\(heard)")
    CYLLifecycleCenter.reset()
    back.removeFromSuperview()

    // The dealloc observer's text, made without the object, is that of `describe`, also while KVO follows the view.
    var described: [String] = []
    var expected = ""
    CYLLifecycleCenter.addDeallocObserver { description, _ in described.append(description) }
    autoreleasepool {
        let followed = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        followed.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in /* makes the view followed */ }
        window.addSubview(followed)
        check(NSStringFromClass(object_getClass(followed)!).hasPrefix("NSKVONotifying_"), "the followed view has KVO")
        expected = CYLLifecycleLog.describe(followed)
        followed.removeFromSuperview()
    }
    check(described.contains(expected) && expected.hasPrefix("UIView@"), "a KVO view is described as before",
          "\(expected) in \(described)")
    CYLLifecycleCenter.reset()

    // Each of the three reasons to follow a view, on its own.
    let moved = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    var moves = 0
    moved.cylAddLifecycleCallback(for: .didMoveToWindow) { _, _, _ in moves += 1 }
    window.addSubview(moved)
    moved.removeFromSuperview()
    check(moves == 2, "a view with only a didMoveToWindow block hears both moves", "\(moves)")

    let source = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    let target = NSObject()
    var forwarded = 0
    target.cylAddLifecycleCallback(for: .didMoveToWindow) { _, _, _ in forwarded += 1 }
    source.cylForwardLifecycleEvents([.didMoveToWindow], to: target)
    window.addSubview(source)
    source.removeFromSuperview()
    check(forwarded == 2, "a view with only a forward of didMoveToWindow delivers both moves", "\(forwarded)")

    let unblocked = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    var seen: [String] = []
    CYLLifecycleCenter.addCallback(for: .didEnterScreen) { owner, _, _ in if owner === unblocked { seen.append("enter") } }
    CYLLifecycleCenter.addCallback(for: .didLeaveScreen) { owner, _, _ in if owner === unblocked { seen.append("leave") } }
    window.addSubview(unblocked)
    unblocked.removeFromSuperview()
    check(seen == ["enter", "leave"], "global screen observers hear a view without blocks", "\(seen)")
    CYLLifecycleCenter.reset()

    let refreshed = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    refreshed.cylWillDealloc(callback: { _, _, _ in /* never read */ })
    window.addSubview(refreshed)
    refreshed.cylRefreshScreenState()
    check(!NSStringFromClass(object_getClass(refreshed)!).hasPrefix("NSKVONotifying_"),
          "cylRefreshScreenState does not follow a view with only a dealloc block")
    var entered = 0
    refreshed.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in entered += 1 }
    check(entered == 1, "after that refresh a didEnterScreen block added on screen runs once", "\(entered)")
    refreshed.removeFromSuperview()
}

/// A view hears the scroll view it is in, not one it has left; what the app subscribed itself stays.
func runLeftScrollViewChecks(_ window: UIWindow) {
    let first = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    let second = UIScrollView(frame: CGRect(x: 0, y: 100, width: 100, height: 100))
    window.addSubview(first)
    window.addSubview(second)
    var heard: [String] = []
    func view() -> UIView {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        first.addSubview(view)
        view.cylAddLifecycleCallback(for: .scrollWillBeginDragging) { _, _, _ in heard.append("begin") }
        view.cylAddLifecycleCallback(for: .scrollDidEndScrolling) { _, _, _ in heard.append("end") }
        return view
    }
    func scroll(_ scrollView: UIScrollView, during: () -> Void = { /* nothing happens during the drag */ }) -> [String] {
        heard = []
        let observer = CYLLifecycleSources.existingScrollObserver(of: scrollView)
        observer?.dragBegan()
        during()
        observer?.interrupted()
        return heard
    }

    let gone = view()
    check(scroll(first) == ["begin", "end"], "a view in a scroll view hears its scroll", "\(heard)")
    gone.removeFromSuperview()
    check(scroll(first) == [], "a view that left the window no longer hears the scroll view", "\(heard)")
    first.addSubview(gone)
    check(scroll(first) == ["begin", "end"], "...and hears it once when it is back, as a reused cell", "\(heard)")
    gone.removeFromSuperview()

    let moved = view()
    second.addSubview(moved)
    check(scroll(first) == [], "a view moved to another scroll view within the window no longer hears the first", "\(heard)")
    first.addSubview(moved)
    check(scroll(first) == ["begin", "end"], "...and hears it again when it is moved back", "\(heard)")
    moved.removeFromSuperview()

    let midway = view()
    check(scroll(first) { midway.removeFromSuperview() } == ["begin", "end"],
          "a view that leaves in the middle of a scroll still hears its end", "\(heard)")
    check(scroll(first) == [], "...and nothing of the next", "\(heard)")

    let reused = view()
    check(scroll(first) { reused.removeFromSuperview(); first.addSubview(reused) } == ["begin", "end"],
          "a view that leaves and comes back within one scroll hears one end", "\(heard)")
    reused.removeFromSuperview()

    // Two views; whichever runs first removes the other, which then hears nothing: no begin after it left, and no end.
    let pair = [view(), view()]
    for (index, each) in pair.enumerated() {
        each.cylAddLifecycleCallback(for: .scrollWillBeginDragging) { _, _, _ in pair[1 - index].removeFromSuperview() }
    }
    check(scroll(first) == ["begin", "end"], "a view removed by another view's scroll block hears neither begin nor end", "\(heard)")
    pair.forEach { $0.removeFromSuperview() }

    let both = view()
    second.addSubview(both)
    both.cylObserveScrolling(of: second)
    CYLLifecycleSources.observeEnclosingScrollView(of: both)
    check(scroll(second) == ["begin", "end"], "the app's subscription and the library's make one delivery", "\(heard)")
    both.removeFromSuperview()

    let subscribed = view()
    subscribed.cylObserveScrolling(of: first)
    window.addSubview(subscribed)
    check(scroll(first) == ["begin", "end"], "what the app subscribed itself stays after the view left", "\(heard)")
    subscribed.removeFromSuperview()

    first.removeFromSuperview()
    second.removeFromSuperview()
}

/// A cycle of forwards ends: every object on it runs its blocks once per delivery. Without the guard the process dies.
func runForwardCycleChecks() {
    let first = NSObject()
    let second = NSObject()
    let itself = NSObject()
    var heard: [String] = []
    for (object, name) in [(first, "first"), (second, "second"), (itself, "itself")] {
        object.cylAddLifecycleCallback(for: .didMoveToWindow) { _, _, _ in heard.append(name) }
        object.cylAddLifecycleCallback(forCustomEvent: "test.cycle.didPost") { _, _, _ in heard.append(name) }
    }
    first.cylForwardLifecycleEvents(to: second)
    second.cylForwardLifecycleEvents(to: first)
    itself.cylForwardLifecycleEvents(to: itself)
    first.cylInvokeLifecycleCallbacks(for: .didMoveToWindow, timing: .afterSuper)
    check(heard == ["first", "second"], "a cycle of forwards delivers an event once to each object", "\(heard)")
    heard = []
    second.cylPostLifecycleEvent("test.cycle.didPost")
    check(heard == ["second", "first"], "a cycle of forwards delivers a custom event once to each object", "\(heard)")
    heard = []
    itself.cylInvokeLifecycleCallbacks(for: .didMoveToWindow, timing: .afterSuper)
    itself.cylPostLifecycleEvent("test.cycle.didPost")
    check(heard == ["itself", "itself"], "an object that forwards to itself hears each delivery once", "\(heard)")
}

/// A forward of a view controller delivers once, whatever else the controller has, and manual dispatch switches it off.
func runForwardingControllerChecks() {
    var heard: [String] = []
    func pair() -> (PlainViewController, NSObject) {
        let controller = PlainViewController()
        let target = NSObject()
        for timing in CYLLifecycleTiming.allCases {
            target.cylAddLifecycleCallback(for: .viewDidAppear, timing: timing) { _, _, _ in heard.append("\(timing)") }
        }
        controller.cylForwardLifecycleEvents([.viewDidAppear], to: target)
        heard = []
        return (controller, target)
    }
    let only = pair()
    appearAndDisappear(only.0)
    check(heard == ["\(CYLLifecycleTiming.afterSuper)"], "a forward-only controller delivers once, after super", "\(heard)")

    for timing in CYLLifecycleTiming.allCases {
        let blocked = pair()
        blocked.0.cylAddLifecycleCallback(for: .viewDidAppear, timing: timing) { _, _, _ in /* never read */ }
        appearAndDisappear(blocked.0)
        let expected = CYLLifecycleTiming.allCases.filter { $0 == timing || $0 == .afterSuper }.map { "\($0)" }
        check(heard == expected, "a controller with a block and a forward runs each block of the target once", "\(timing) \(heard)")
    }

    let manual = pair()
    manual.0.cylSetManualLifecycleDispatch(true, for: [.viewDidAppear])
    appearAndDisappear(manual.0)
    check(heard == [], "manual dispatch switches a forward off", "\(heard)")

    let someManual = pair()
    someManual.0.cylSetManualLifecycleDispatch(true, for: [.viewDidAppear], timings: [.beforeSuper])
    appearAndDisappear(someManual.0)
    check(heard == ["\(CYLLifecycleTiming.afterSuper)"], "...another timing made manual leaves it on", "\(heard)")

    let afterManual = pair()
    afterManual.0.cylSetManualLifecycleDispatch(true, for: [.viewDidAppear], timings: [.afterSuper])
    appearAndDisappear(afterManual.0)
    check(heard == [], "...and making its own timing manual switches it off", "\(heard)")

    // A target with one block, at the default timing, as an app writes it.
    func oneBlock() -> (PlainViewController, NSObject) {
        let controller = PlainViewController()
        let target = NSObject()
        target.cylAddLifecycleCallback(for: .viewDidAppear) { _, _, _ in heard.append("appear") }
        controller.cylForwardLifecycleEvents([.viewDidAppear], to: target)
        heard = []
        return (controller, target)
    }
    for timing in CYLLifecycleTiming.allCases {
        let blocked = oneBlock()
        blocked.0.cylAddLifecycleCallback(for: .viewDidAppear, timing: timing) { _, _, _ in /* never read */ }
        appearAndDisappear(blocked.0)
        check(heard == ["appear"], "a controller with a block at another timing still delivers to its forward, once", "\(timing) \(heard)")
    }
    let overriding = oneBlock()
    overriding.0.cylPerformLifecycle(.viewDidAppear, callSuper: { overriding.0.viewDidAppear(false) })
    check(heard == ["appear"], "a forward hears a controller whose override uses cylPerformLifecycle, once", "\(heard)")

    let performed = pair()
    performed.0.cylPerformLifecycle(.viewDidAppear, callSuper: { performed.0.viewDidAppear(false) })
    check(heard == ["\(CYLLifecycleTiming.afterSuper)", "\(CYLLifecycleTiming.end)"],
          "a forward-only controller in cylPerformLifecycle runs each block of the target once", "\(heard)")
}

/// A view whose hash and equality follow something that changes.
final class MutableHashView: UIView {
    var value = 0
    override var hash: Int { value }
    override func isEqual(_ object: Any?) -> Bool { (object as? MutableHashView)?.value == value }
}

/// Scroll subscribers are told apart by identity, and the lift reaches a view that left during the drag.
func runChangingSubscriberChecks(_ window: UIWindow) {
    let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    window.addSubview(scrollView)
    var heard: [String] = []
    func view(_ name: String) -> MutableHashView {
        let view = MutableHashView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        scrollView.addSubview(view)
        view.cylAddLifecycleCallback(for: .scrollWillBeginDragging) { _, _, _ in heard.append("begin \(name)") }
        view.cylAddLifecycleCallback(for: .scrollDidEndDragging) { _, _, _ in heard.append("lift \(name)") }
        view.cylAddLifecycleCallback(for: .scrollDidEndScrolling) { _, _, _ in heard.append("end \(name)") }
        return view
    }
    func drag(during: () -> Void = { /* nothing happens during the drag */ }) -> [String] {
        heard = []
        let observer = CYLLifecycleSources.existingScrollObserver(of: scrollView)
        observer?.dragBegan()
        during()
        observer?.dragEnded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        return heard
    }
    let all = { (name: String) in ["begin \(name)", "lift \(name)", "end \(name)"] }

    let leaving = view("a")
    check(drag { leaving.removeFromSuperview() } == all("a"), "a view that leaves mid-drag hears the lift and the end", "\(heard)")

    let changing = view("a")
    changing.value = 1
    check(drag() == all("a"), "a view whose hash changed still hears its scroll view", "\(heard)")
    changing.removeFromSuperview()
    changing.cylObserveScrolling(of: scrollView)
    changing.value = 2
    check(drag() == all("a"), "...also as the app's own subscriber", "\(heard)")
    changing.value = 3

    let twin = view("b")
    twin.value = 3
    check(drag().sorted() == (all("a") + all("b")).sorted(), "two equal views are two subscribers", "\(heard)")
    twin.removeFromSuperview()
    scrollView.removeFromSuperview()
}

/// An owner moved to a runtime-made class whose `-class` reads an association, which is gone when the owner is torn down.
final class ReclassedOwner: NSObject {
    override var description: String { "ReclassedOwner" }
}

private var reclassedKey: UInt8 = 0

func runReclassedOwnerCheck() {
    let reclassed: AnyClass = objc_allocateClassPair(ReclassedOwner.self, "CYLTestReclassedOwner", 0)!
    let message: @convention(block) (AnyObject) -> AnyClass? = { objc_getAssociatedObject($0, &reclassedKey) as? AnyClass }
    class_addMethod(reclassed, NSSelectorFromString("class"), imp_implementationWithBlock(message), "#@:")
    objc_registerClassPair(reclassed)
    var ran = false
    var observed: [String] = []
    let token = CYLLifecycleCenter.addDeallocObserver { description, _ in observed.append(description) }
    autoreleasepool {
        let owner = ReclassedOwner()
        object_setClass(owner, reclassed)
        objc_setAssociatedObject(owner, &reclassedKey, ReclassedOwner.self, .OBJC_ASSOCIATION_ASSIGN)
        owner.cylWillDealloc { _, _ in ran = true }
    }
    CYLLifecycleCenter.cancelDeallocObserver(identifier: token)
    // Without a `-class` answer the runtime class is named; iOS 17.5 prints it with its Swift superclass's name.
    check(ran && observed.contains { $0.contains("ReclassedOwner@") },
          "an owner whose -class answers nil during the teardown is released without a crash", "\(observed)")
}

/// The teardown names the owner without running its `-class`: an override can read what is already destroyed (a weak instance
/// variable), which ends the process. A recorded call stands for that read.
func runDyingClassMessageCheck() {
    // A subclass of NSObject, so that every iOS version prints the runtime class's own name.
    let asked: AnyClass = objc_allocateClassPair(NSObject.self, "CYLTestAskedOwner", 0)!
    var dying = false
    var calledWhileDying = false
    let message: @convention(block) (AnyObject) -> AnyClass = { _ in
        if dying { calledWhileDying = true }
        return NSObject.self
    }
    class_addMethod(asked, NSSelectorFromString("class"), imp_implementationWithBlock(message), "#@:")
    objc_registerClassPair(asked)
    var observed: [String] = []
    let token = CYLLifecycleCenter.addDeallocObserver { description, _ in observed.append(description) }
    autoreleasepool {
        let owner = NSObject()
        object_setClass(owner, asked)
        owner.cylWillDealloc { _, _ in /* the block makes the teardown */ }
        dying = true
    }
    CYLLifecycleCenter.cancelDeallocObserver(identifier: token)
    check(!calledWhileDying && observed.contains { $0.hasPrefix("CYLTestAskedOwner@") },
          "the teardown does not run the owner's -class", "\(calledWhileDying) \(observed)")
}

func runWeakObjectTests() {
    var target: WeakTarget? = WeakTarget()
    let box = CYLWeakObjectContainer(target!)
    let other = CYLWeakObjectContainer(target!)
    let set: Set<CYLWeakObjectContainer<WeakTarget>> = [box]
    withExtendedLifetime(target) {
        check(box.target === target && box.isAlive && box.refersTo(target), "weak container: gives its object")
        check(!box.refersTo(WeakTarget()) && !box.refersTo(nil), "weak container: another object and nil are not the target")
        let sameBox = box
        check(box == sameBox && box != other, "weak container: two containers of one object are two set members")
    }
    target = nil
    check(box.target == nil && !box.isAlive && !box.refersTo(nil), "weak container: nothing after the object is released")
    check(set.contains(box) && !set.contains(other), "weak container: stays in its set after the object is gone")
    var plain: PlainSwiftTarget? = PlainSwiftTarget()
    let plainBox = CYLWeakObjectContainer(plain!)
    withExtendedLifetime(plain) { check(plainBox.target === plain, "weak container: a Swift object that is no NSObject") }
    plain = nil
    check(plainBox.target == nil, "weak container: the Swift object is not kept alive")

    // An Objective-C API can hand its box to Swift code, which must be able to read it (deprecated there, not obsoleted).
    var shared: WeakTarget? = WeakTarget()
    let objcBox = CYLObjCWeakObjectContainer(target: shared!)
    withExtendedLifetime(shared) {
        check(objcBox.target === shared && objcBox.isAlive && objcBox.refersTo(shared), "weak container: Swift reads the Objective-C box")
    }
    shared = nil

    let holder = NSObject()
    var released = false
    autoreleasepool {
        let first = WeakTarget()
        let second = WeakTarget()
        first.cylWillDealloc(callback: { _, _, _ in released = true })
        check(holder.cylWeakObject(forKey: "delegate") == nil, "weak object: a key never set gives nothing")
        holder.cylSetWeakObject(first, forKey: "delegate")
        check(holder.cylWeakObject(forKey: "delegate") === first, "weak object: set and get")
        holder.cylSetWeakObject(second, forKey: "delegate")
        check(holder.cylWeakObject(forKey: "delegate") === second, "weak object: replaced")
        holder.cylSetWeakObject(nil, forKey: "delegate")
        check(holder.cylWeakObject(forKey: "delegate") == nil, "weak object: nil removes the key")
        holder.cylSetWeakObject(first, forKey: "delegate")
        holder.cylSetWeakObject(second, forKey: "partner")
        withExtendedLifetime(second) {
            check(holder.cylWeakObject(forKey: "delegate") === first && holder.cylWeakObject(forKey: "partner") === second,
                  "weak object: keys are separate")
        }
    }
    check(released && holder.cylWeakObject(forKey: "delegate") == nil, "weak object: the holder does not keep it alive")

    weak var weakA: NSObject?
    weak var weakB: NSObject?
    autoreleasepool {
        let a = NSObject()
        let b = NSObject()
        a.cylSetWeakObject(b, forKey: "peer")
        b.cylSetWeakObject(a, forKey: "peer")
        weakA = a
        weakB = b
        withExtendedLifetime((a, b)) {
            check(a.cylWeakObject(forKey: "peer") === b && b.cylWeakObject(forKey: "peer") === a, "weak object: two owners store each other")
        }
    }
    check(weakA == nil && weakB == nil, "weak object: no retain cycle")

    let fresh = NSObject()
    var observed = 0
    autoreleasepool {
        let untouched = NSObject()
        CYLLifecycleCenter.addDeallocObserver(key: "cyl.test.weak") { _, _ in observed += 1 }
        _ = untouched.cylWeakObject(forKey: "delegate")
        untouched.cylSetWeakObject(nil, forKey: "delegate")
    }
    check(observed == 0, "weak object: a get or a nil set makes no callback model", "\(observed)")
    autoreleasepool {
        let stored = NSObject()
        stored.cylSetWeakObject(stored, forKey: "delegate")
    }
    check(observed == 1, "weak object: a set makes one (the control of the check above)", "\(observed)")
    CYLLifecycleCenter.reset()
    fresh.cylSetWeakObject(fresh, forKey: "self")
    withExtendedLifetime(fresh) { check(fresh.cylWeakObject(forKey: "self") === fresh, "weak object: the owner itself") }
    check(fresh.cylWillDealloc(callback: { _, _, _ in /* only the identifier is checked */ }) == 1,
          "weak object: identifiers still start at 1")

    // Inside the owner's own dealloc block a weak reference reads nothing, and so does the key.
    var inBlock: (AnyObject?, AnyObject?)? = nil
    let partner = NSObject()
    autoreleasepool {
        let owner = NSObject()
        let ownBox = CYLWeakObjectContainer(owner)
        owner.cylSetWeakObject(partner, forKey: "partner")
        owner.cylWillDealloc(callback: { unowned, _, _ in
            let dying = unowned.takeUnretainedValue() as? NSObject
            inBlock = (ownBox.target, dying?.cylWeakObject(forKey: "partner"))
        })
    }
    check(inBlock != nil && inBlock?.0 == nil && inBlock?.1 == nil, "weak object: nothing inside the owner's own dealloc block",
          "\(String(describing: inBlock))")

    checkAddingToADyingOwner("a dealloc block setting a weak object leaves nothing at the address") { owner in
        owner.cylSetWeakObject(partner, forKey: "late")
    }
    checkAddingToADyingOwner("what the release of a late block sets weakly does not stay at the address") { owner in
        let token = dyingOwnerToken(owner) { $0.cylSetWeakObject(partner, forKey: "late") }
        owner.cylWillDealloc(callback: { _, _, _ in _ = token })
    }
    // A later object at a reused address must not see the keys of the owner before it, whether they were set in the
    // owner's life or while it was being deallocated.
    checkNoKeysAtAReusedAddress("weak object: a later owner has no keys") { $0.cylSetWeakObject(partner, forKey: "kept") }
    checkNoKeysAtAReusedAddress("weak object: a key set by a dealloc block does not reach a later owner") { owner in
        owner.cylWillDealloc(callback: { unowned, _, _ in
            (unowned.takeUnretainedValue() as? NSObject)?.cylSetWeakObject(partner, forKey: "kept")
        })
    }
}

/// `prepare` is what each owner gets before it goes away. Objects made afterwards must not read the key "kept". The
/// allocator promises no reuse, so a round without a reused address is repeated.
func checkNoKeysAtAReusedAddress(_ name: String, prepare: (NSObject) -> Void) {
    let rounds = 200
    var reused = 0
    var stale = 0
    var attempts = 0
    repeat {
        attempts += 1
        var dying: Set<ObjectIdentifier> = []
        for _ in 0..<rounds {
            autoreleasepool {
                let owner = NSObject()
                dying.insert(ObjectIdentifier(owner))
                prepare(owner)
            }
        }
        autoreleasepool {
            let later = (0..<rounds).map { _ in NSObject() }
            for owner in later {
                if dying.contains(ObjectIdentifier(owner)) { reused += 1 }
                if owner.cylWeakObject(forKey: "kept") != nil { stale += 1 }
            }
        }
    } while reused == 0 && attempts < 20
    check(reused > 0 && stale == 0, name, "reused addresses \(reused), stale keys \(stale)")
}

func runCallbackModelTests() {
    runWeakObjectTests()
    runDyingOwnerTests()
    runCenterDropTests()
    let key = "cyl.test.hang"
    let dealloc: (NSObject, OnDeinit) -> UInt = { owner, token in owner.cylWillDealloc(key: key) { _, _, _ in _ = token } }
    let plain: (NSObject, OnDeinit) -> UInt = { owner, token in owner.cylWillDealloc(callback: { _, _, _ in _ = token }) }
    checkDropDoesNotHang("replacing a keyed dealloc callback", add: dealloc) { owner, _ in _ = owner.cylWillDealloc(key: key) { _, _, _ in } }
    checkDropDoesNotHang("cancelling a dealloc callback by key", add: dealloc) { owner, _ in _ = owner.cylCancelDeallocCallback(key: key) }
    checkDropDoesNotHang("cancelling a dealloc callback by identifier", add: plain) { owner, id in _ = owner.cylCancelDeallocCallback(identifier: id) }
    checkDropDoesNotHang("cancelling all dealloc callbacks", add: plain) { owner, _ in owner.cylCancelAllDeallocCallbacks() }
    let lifecycle: (NSObject, OnDeinit) -> UInt = { owner, token in
        owner.cylAddLifecycleCallback(for: .didReceiveMemoryWarning, key: key) { _, _, _ in _ = token }
    }
    let unkeyed: (NSObject, OnDeinit) -> UInt = { owner, token in
        owner.cylAddLifecycleCallback(for: .didReceiveMemoryWarning) { _, _, _ in _ = token }
    }
    checkDropDoesNotHang("replacing a keyed lifecycle callback", add: lifecycle) { owner, _ in
        _ = owner.cylAddLifecycleCallback(for: .didReceiveMemoryWarning, key: key) { _, _, _ in }
    }
    let custom: (NSObject, OnDeinit) -> UInt = { owner, token in
        owner.cylAddLifecycleCallback(forCustomEvent: "cyl.test", key: key) { _, _, _ in _ = token }
    }
    checkDropDoesNotHang("replacing a keyed custom event callback", add: custom) { owner, _ in
        _ = owner.cylAddLifecycleCallback(forCustomEvent: "cyl.test", key: key) { _, _, _ in }
    }
    checkDropDoesNotHang("cancelling a lifecycle callback by identifier", add: unkeyed) { owner, id in
        _ = owner.cylCancelLifecycleCallback(identifier: id)
    }
    checkDropDoesNotHang("cancelling all lifecycle callbacks", add: unkeyed) { owner, _ in
        owner.cylCancelAllLifecycleCallbacks(for: .didReceiveMemoryWarning)
    }
}

/// A web view for the tests. They load HTML strings, local files and a loopback server, nothing from outside this machine.
/// The app-bound limit has no effect here: the test app's Info.plist has no `WKAppBoundDomains`.
func appBoundWebView() -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.limitsNavigationsToAppBoundDomains = true
    return WKWebView(frame: .zero, configuration: configuration)
}

/// A screen that owns a web view: its cleanup captures it weakly, and its `deinit` ends the binding.
final class WebScreen: NSObject {
    let webView = appBoundWebView()
    lazy var pages = webView.cylObserveWebPages(owner: self)
    func pageWasLeft() { /* nothing to do: the test is about what the cleanup captures */ }
    func open(_ url: URL) {
        pages.didStartProvisionalNavigation(nil, url: url)
        pages.currentPage.document.addCleanup { [weak self] in self?.pageWasLeft() }
    }
    deinit { pages.onDestroy() }
}

func webPageURL(_ path: String) -> URL {
    var components = URLComponents()
    components.scheme = "https"
    components.host = "example.com"
    components.path = "/" + path
    return components.url!
}

/// Web page events: the controller, the scopes and the WKWebView binding, without loading a page.
func runWebPageTests() {
    CYLLifecycleCenter.reset()
    let first = webPageURL("a")
    let second = webPageURL("b")
    let events: [CYLLifecycleEvent] = [.webPageDidStart, .webPageDidCommit, .webPageDidFinish, .webPageDidFail, .webPageDidLeave]

    // Order: start, commit, finish on the host; leave once, then the scopes, then the page's teardown.
    log = []
    let host = NSObject()
    let controller = CYLWebPageController(host: host)
    for event in events {
        host.cylAddLifecycleCallback(for: event) { _, _, info in log.append("\(event) \(info.webPage?.index ?? -1)") }
    }
    let page = controller.pageStarted(url: first)!
    page.cylWillDealloc(callback: { _, _, _ in log.append("page teardown") })
    page.document.addCleanup { log.append("document") }
    page.scope("part").addCleanup { log.append("part") }
    // A page that was left forgets its weak objects, after its teardown blocks, although the page object lives on.
    let pagePartner = NSObject()
    var seenInPageTeardown: AnyObject?
    page.cylSetWeakObject(pagePartner, forKey: "partner")
    page.cylWillDealloc(callback: { _, _, _ in seenInPageTeardown = page.cylWeakObject(forKey: "partner") })
    controller.pageCommitted()
    controller.pageCommitted()
    controller.pageFinished()
    controller.pageFinished()
    controller.pageStarted(url: first)
    check(log == ["webPageDidStart 1", "webPageDidCommit 1", "webPageDidFinish 1", "webPageDidLeave 1", "part", "document",
                  "page teardown", "webPageDidStart 2"], "web page order, leave and release once", "\(log)")
    check(page.leaveReason == .reload && controller.currentPage.isReload, "web page reload of the same address")
    check(seenInPageTeardown === pagePartner, "web page: a teardown block of the page still sees its weak objects")
    check(page.cylWeakObject(forKey: "partner") == nil, "web page: a left page forgets its weak objects")

    // Failure: once, never followed by finish; a late cleanup on the left page runs at once.
    log = []
    check(controller.pageFailed(url: first, errorCode: -1009), "web page main document failure")
    check(!controller.pageFailed(url: first, errorCode: -1009) && !controller.pageFinished(), "web page fails once, no finish")
    check(log == ["webPageDidFail 2"], "web page fail event", "\(log)")
    log = []
    page.scope("late").addCleanup { log.append("late") }
    check(log == ["late"], "cleanup on a left page runs at once", "\(log)")

    // A failure with no open load starts a page; the start that follows it keeps that page.
    controller.pageStarted(url: first)
    controller.pageFinished()
    log = []
    controller.pageFailed(url: second, errorCode: -1003)
    let inferred = controller.currentPage
    check(controller.pageStarted(url: second) === inferred, "start after an inferred failure keeps the page")

    log = []
    controller.destroy()
    controller.destroy()
    check(log == ["webPageDidLeave \(inferred.index)"] && inferred.leaveReason == .destroyed, "web page destroy leaves once", "\(log)")
    check(controller.pageStarted(url: first) == nil, "web page calls ignored after destroy")

    // Cleanups: key replacement, cancel, count.
    log = []
    let other = CYLWebPageController()
    let scope = other.pageStarted(url: first)!.document
    scope.addCleanup(key: "k") { log.append("old") }
    scope.addCleanup(key: "k") { log.append("new") }
    let cancelled = scope.addCleanup { log.append("cancelled") }
    check(scope.cancelCleanup(identifier: cancelled) && scope.cleanupCount == 1, "web page cleanup replace and cancel",
          "\(scope.cleanupCount)")
    other.destroy()
    check(log == ["new"] && scope.isEnded, "web page keyed cleanup runs once", "\(log)")

    // The binding: one per web view, cancelled loads are ignored, an owner's teardown leaves the page.
    log = []
    let webView = appBoundWebView()
    var owner: NSObject? = NSObject()
    let binding = webView.cylObserveWebPages(owner: owner)
    check(webView.cylObserveWebPages() === binding, "one binding per web view")
    webView.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, _ in log.append("left") }
    let oldNavigation = webView.loadHTMLString("a", baseURL: nil)
    let newNavigation = webView.loadHTMLString("b", baseURL: nil)
    binding.didStartProvisionalNavigation(oldNavigation, url: first)
    binding.didStartProvisionalNavigation(newNavigation, url: second)
    binding.didFinish(oldNavigation)
    binding.didCommit(oldNavigation, url: first)
    let stale = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
    check(!binding.didFailProvisionalNavigation(oldNavigation, withError: stale) && !binding.currentPage.isCommitted,
          "a late commit or provisional failure of a replaced navigation is ignored")
    check(!binding.didFail(oldNavigation, withError: stale) && !binding.currentPage.isFinished && !binding.currentPage.isFailed,
          "late callbacks of a replaced navigation are ignored")
    log = []
    check(!binding.didFailProvisionalNavigation(newNavigation, withError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)),
          "a cancelled load does not fail the page")
    owner = nil
    check(log == ["left"] && binding.isDestroyed, "owner teardown destroys the binding", "\(log)")

    runWebPageURLObservationTests(first: first, second: second)
    runWebPageMoreTests(first: first, second: second)
}

/// The orders WebKit was seen to use: `url` changes before `didStartProvisionalNavigation`, and goes back before a failure.
func runWebPageURLObservationTests(first: URL, second: URL) {
    let pushed = webPageURL("pushed")
    let webView = appBoundWebView()
    let binding = webView.cylObserveWebPages()
    var item = first
    let entry = NSObject()
    var loading = true
    binding.historyEntry = { (item: entry, url: item) }
    binding.isWebViewLoading = { loading }
    var left: [String] = []
    webView.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, info in
        left.append("\(info.webPage?.url?.lastPathComponent ?? "-") \(info.webPage?.leaveReason == .reload ? "reload" : "navigation")")
    }
    func load(_ url: URL) {
        binding.historyUpdated(url: url)
        binding.didStartProvisionalNavigation(nil, url: url)
        item = url
        binding.didCommit(nil, url: url)
    }
    load(first)
    load(second)
    check(left == ["a navigation"] && !binding.currentPage.isReload, "url seen before the start is not a reload", "\(left)")

    item = pushed
    binding.historyUpdated(url: pushed)
    left = []
    binding.didStartProvisionalNavigation(nil, url: pushed)
    check(left == ["pushed reload"] && binding.currentPage.isReload, "reload after pushState", "\(left)")

    // A provisional failure: WebKit goes back to the old document's address first.
    binding.didCommit(nil, url: pushed)
    binding.historyUpdated(url: first)
    binding.didStartProvisionalNavigation(nil, url: first)
    binding.historyUpdated(url: pushed)
    check(binding.currentPage.url == first, "a page that is not committed keeps its address", "\(String(describing: binding.currentPage.url))")

    // goBack() inside one document: the history entry follows only when the loading ends; a reload is still a reload.
    binding.didCommit(nil, url: first)
    item = first
    binding.historyUpdated(url: second)
    item = second
    loading = false
    binding.loadingEnded()
    left = []
    binding.didStartProvisionalNavigation(nil, url: second)
    check(left == ["b reload"], "reload after going back inside a document", "\(left)")
    binding.onDestroy()

    // An HTML string makes no history entry: the next load's address is announced while there is none.
    let htmlView = appBoundWebView()
    let htmlBinding = htmlView.cylObserveWebPages()
    htmlBinding.historyEntry = { nil }
    htmlBinding.isWebViewLoading = { true }
    htmlBinding.didStartProvisionalNavigation(nil, url: first)
    htmlBinding.didCommit(nil, url: first)
    htmlBinding.historyUpdated(url: second)
    htmlBinding.didStartProvisionalNavigation(nil, url: second)
    check(!htmlBinding.currentPage.isReload, "url seen before the start with no history entry is not a reload")
    htmlBinding.onDestroy()

    runWebPageStaleEntryTests(first: first, second: second)
    runWebPageURLOrderTests(first: first, second: second)
    runWebPageReviewTests(first: first, second: second)
    runWebPageSecondReviewTests(first: first, second: second)
    runWebPageThirdReviewTests(first: first, second: second)
    runWebPageGuardTests(first: first, second: second)
}

/// The guard for a failure of another load while the current page is committed and still loading.
func runWebPageGuardTests(first: URL, second: URL) {
    let third = webPageURL("c")
    let fragment = URL(string: first.absoluteString + "#s")!
    let blocked = NSError(domain: "WKErrorDomain", code: 13, userInfo: [NSURLErrorFailingURLErrorKey: third])
    let cancelled = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
    let lost = NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)

    func committedAndLoading() -> WebPageScript {
        let script = WebPageScript()
        script.loading = true
        script.binding.didStartProvisionalNavigation(nil, url: first)
        script.entry = (item: NSObject(), url: first)
        script.binding.didCommit(nil, url: first)
        return script
    }

    // stopLoading(), or the web content process ended: the page stays committed and unfinished, but nothing loads.
    for stopped in [true, false] {
        let script = committedAndLoading()
        script.end()
        if stopped { _ = script.binding.didFail(nil, withError: cancelled) }
        check(script.binding.didFailProvisionalNavigation(nil, withError: blocked),
              "a blocked load is reported after the load \(stopped ? "was stopped" : "ended without a callback")")
    }

    var script = committedAndLoading()
    check(script.binding.didFail(nil, withError: lost) && script.binding.currentPage.isFailed,
          "a failure after the commit fails the page that still loads")
    check(script.binding.didFailProvisionalNavigation(nil, withError: blocked) && script.binding.currentPage.index == 2,
          "a blocked load after that is page 2", "\(script.binding.currentPage.index)")

    // The same when the app reports the failure to the controller, so the binding still takes the page as loading.
    script = committedAndLoading()
    _ = script.binding.pages.pageFailed(url: first)
    check(script.binding.didFailProvisionalNavigation(nil, withError: blocked) && script.binding.currentPage.index == 2,
          "a blocked load after a failure reported to the controller is page 2", "\(script.binding.currentPage.index)")

    script = committedAndLoading()
    script.binding.pages.pageFinished()
    check(script.binding.didFailProvisionalNavigation(nil, withError: blocked) && script.binding.currentPage.index == 2,
          "a blocked load after a finish reported to the controller is page 2", "\(script.binding.currentPage.index)")

    script = committedAndLoading()
    script.binding.historyUpdated(url: third)
    _ = script.binding.didFailProvisionalNavigation(nil, withError: blocked)
    script.end()
    script.binding.didFinish(nil)
    check(script.binding.currentPage.url == first, "the page does not take the address of the blocked load",
          "\(String(describing: script.binding.currentPage.url))")

    script = committedAndLoading()
    _ = script.binding.didFailProvisionalNavigation(nil, withError: blocked)
    script.entry = (item: NSObject(), url: second)
    script.binding.historyUpdated(url: second)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: second)
    check(script.left == ["b reload"], "after a blocked load a new entry of the page is still its address", "\(script.left)")

    // goBack() inside the loading page, not yet in the history, when a load of another address is blocked.
    script = committedAndLoading()
    let firstItem = script.entry!.item
    script.entry = (item: NSObject(), url: fragment)
    script.binding.historyUpdated(url: fragment)
    script.binding.historyUpdated(url: first)
    _ = script.binding.didFailProvisionalNavigation(nil, withError: blocked)
    script.entry = (item: firstItem, url: first)
    script.binding.didFinish(nil)
    check(script.binding.currentPage.url == first, "a pending goBack() step survives a blocked load of another address",
          "\(String(describing: script.binding.currentPage.url))")
}

/// A binding with a scripted history entry and loading state, and what each left page reported.
final class WebPageScript {
    let webView = appBoundWebView()
    let binding: CYLWebViewPageBinding
    var entry: (item: AnyObject, url: URL)?
    var loading = false
    var left: [String] = []

    init() {
        binding = webView.cylObserveWebPages()
        binding.historyEntry = { [unowned self] in self.entry }
        binding.isWebViewLoading = { [unowned self] in self.loading }
        webView.cylAddLifecycleCallback(for: .webPageDidLeave) { [unowned self] _, _, info in
            let reason = info.webPage?.leaveReason == .reload ? "reload" : "navigation"
            left.append("\(info.webPage?.url?.lastPathComponent ?? "-") \(reason)")
        }
    }

    /// The order of a load: `url`, start, commit (with a new history entry), finish, not loading.
    func load(_ url: URL) {
        loading = true
        binding.historyUpdated(url: url)
        binding.didStartProvisionalNavigation(nil, url: url)
        entry = (item: NSObject(), url: url)
        binding.didCommit(nil, url: url)
        binding.didFinish(nil)
        end()
    }

    /// A load that makes no history entry: the one before stays current (`loadHTMLString`).
    func loadString(_ url: URL) {
        loading = true
        binding.historyUpdated(url: url)
        binding.didStartProvisionalNavigation(nil, url: url)
        binding.didCommit(nil, url: url)
        binding.didFinish(nil)
        end()
    }

    func end() {
        loading = false
        binding.loadingEnded()
    }
}

/// After `loadHTMLString` the history entry of the page before is still current, so loading its address again looked like a
/// script change of the address and then like a reload.
func runWebPageStaleEntryTests(first: URL, second: URL) {
    var script = WebPageScript()
    script.load(first)
    script.loadString(second)
    script.left = []
    script.load(first)
    check(script.left == ["b navigation"] && !script.binding.currentPage.isReload,
          "loading the address again after an HTML string is not a reload", "\(script.left)")

    // replaceState to the old entry's address on the HTML page changes that entry while nothing loads: a reload stays one.
    script = WebPageScript()
    script.load(first)
    script.loadString(second)
    script.binding.historyUpdated(url: first)
    script.left = []
    script.load(first)
    check(script.left == ["a reload"], "reload after replaceState on an HTML page", "\(script.left)")

    // replaceState to that address while the HTML page is still loading (run with a slow image).
    script = WebPageScript()
    script.load(first)
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.binding.didCommit(nil, url: second)
    script.binding.historyUpdated(url: first)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(script.left == ["a reload"], "reload after replaceState on a loading HTML page", "\(script.left)")

    // pushState makes a new entry.
    script = WebPageScript()
    script.load(first)
    script.loadString(second)
    script.entry = (item: NSObject(), url: first)
    script.binding.historyUpdated(url: first)
    script.left = []
    script.load(first)
    check(script.left == ["a reload"], "reload after pushState on an HTML page", "\(script.left)")

    // A fragment changes the same entry and its address.
    script = WebPageScript()
    script.load(first)
    script.loadString(second)
    let pushed = webPageURL("pushed")
    script.entry = script.entry.map { (item: $0.item, url: pushed) }
    script.binding.historyUpdated(url: pushed)
    script.left = []
    script.load(pushed)
    check(script.left == ["pushed reload"], "reload after the old entry took a new address", "\(script.left)")

    // A page with its own entry: a script change of the address while it loads is not taken back.
    script = WebPageScript()
    script.load(first)
    script.loading = true
    script.binding.historyUpdated(url: first)
    script.left = []
    script.load(first)
    check(script.left == ["a reload"], "reload after a script change while loading", "\(script.left)")
}

/// The cases of the review of PRs 93 and 96.
func runWebPageReviewTests(first: URL, second: URL) {
    let third = webPageURL("c")

    // history.back() in a script, to another document: url and the history entry change together, while loading.
    var script = WebPageScript()
    script.load(first)
    script.load(second)
    script.left = []
    script.loading = true
    script.entry = (item: NSObject(), url: first)
    script.binding.historyUpdated(url: first)
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(script.left == ["b navigation"] && !script.binding.currentPage.isReload, "history.back to another document is not a reload",
          "\(script.left)")

    // The same while the page is still loading: WebKit cancels it first (didFail -999).
    script = WebPageScript()
    script.load(first)
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.entry = (item: NSObject(), url: second)
    script.binding.didCommit(nil, url: second)
    _ = script.binding.didFail(nil, withError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled))
    script.entry = (item: NSObject(), url: first)
    script.left = []
    script.binding.historyUpdated(url: first)
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(script.left == ["b navigation"], "history.back while loading is not a reload", "\(script.left)")

    // The load is over once it finished, also before `isLoading` turns false; and once loading ended without `didFinish`.
    for finished in [true, false] {
        script = WebPageScript()
        script.loading = true
        script.binding.didStartProvisionalNavigation(nil, url: first)
        script.entry = (item: NSObject(), url: first)
        script.binding.didCommit(nil, url: first)
        if finished { script.binding.didFinish(nil) } else { script.binding.loadingEnded() }
        script.entry = (item: NSObject(), url: second)
        script.binding.historyUpdated(url: second)
        script.left = []
        script.binding.didStartProvisionalNavigation(nil, url: second)
        check(script.left == ["a navigation"], finished ? "a finished load is over" : "a load that ended without didFinish is over",
              "\(script.left)")
    }

    // A new start: its load is not over, so a script change while it loads stays one.
    script = WebPageScript()
    script.load(first)
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.entry = (item: NSObject(), url: second)
    script.binding.didCommit(nil, url: second)
    script.entry = (item: NSObject(), url: third)
    script.binding.historyUpdated(url: third)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: third)
    check(script.left == ["c reload"], "a start resets the finished load", "\(script.left)")

    // A commit with no new history entry while the web view already shows the next address keeps the start's address.
    script = WebPageScript()
    script.load(first)
    var next: URL? = second
    script.binding.shownURL = { next }
    script.binding.didStartProvisionalNavigation(nil)
    next = third
    script.binding.didCommit(nil)
    check(script.binding.currentPage.url == second, "a commit without a new entry keeps the start's address",
          "\(String(describing: script.binding.currentPage.url))")

    // load() of another page while the commit of this one is in flight: the web view already shows the next address.
    script = WebPageScript()
    script.load(first)
    var shown: URL? = second
    script.binding.shownURL = { shown }
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.binding.didStartProvisionalNavigation(nil)
    shown = third
    script.binding.historyUpdated(url: third)
    script.entry = (item: NSObject(), url: second)
    script.binding.didCommit(nil)
    check(script.binding.currentPage.url == second, "a commit in flight keeps the page's address",
          "\(String(describing: script.binding.currentPage.url))")
    script.left = []
    script.binding.didStartProvisionalNavigation(nil)
    check(script.left == ["b navigation"] && !script.binding.currentPage.isReload, "the load after a commit in flight is not a reload",
          "\(script.left)")

    // The commit takes the new entry's address when the web view shows neither.
    script = WebPageScript()
    script.load(first)
    shown = second
    script.binding.shownURL = { shown }
    script.binding.didStartProvisionalNavigation(nil)
    shown = webPageURL("x")
    script.entry = (item: NSObject(), url: third)
    script.binding.didCommit(nil)
    check(script.binding.currentPage.url == third, "the commit takes the new history entry's address")

    // A redirect and callbacks forwarded without a url argument.
    script = WebPageScript()
    shown = first
    script.binding.shownURL = { shown }
    script.binding.didStartProvisionalNavigation(nil)
    check(script.binding.currentPage.url == first, "a start without url takes the web view's address")
    shown = third
    script.entry = (item: NSObject(), url: third)
    script.binding.didCommit(nil)
    check(script.binding.currentPage.url == third, "a commit without url takes the web view's address")

    // A destroyed binding is replaced; a change of owner does not let the old one destroy it.
    let reused = appBoundWebView()
    var owner1: NSObject? = NSObject()
    let firstBinding = reused.cylObserveWebPages(owner: owner1)
    owner1 = nil
    let secondBinding = reused.cylObserveWebPages(owner: NSObject.keepAlive)
    check(firstBinding.isDestroyed && secondBinding !== firstBinding && !secondBinding.isDestroyed,
          "a reused web view gets a new binding after its first owner is gone")
    let shared = appBoundWebView()
    var old: NSObject? = NSObject()
    let new = NSObject()
    let binding = shared.cylObserveWebPages(owner: old)
    _ = shared.cylObserveWebPages(owner: new)
    _ = shared.cylObserveWebPages()
    old = nil
    check(!binding.isDestroyed, "the owner before does not destroy the binding")
    var current: NSObject? = NSObject()
    _ = shared.cylObserveWebPages(owner: current)
    _ = shared.cylObserveWebPages()
    current = nil
    check(binding.isDestroyed, "a call without owner keeps the current owner")

    // Two web views with one owner.
    let one = appBoundWebView()
    let two = appBoundWebView()
    var both: NSObject? = NSObject()
    let bindings = [one.cylObserveWebPages(owner: both), two.cylObserveWebPages(owner: both)]
    both = nil
    check(bindings.allSatisfy { $0.isDestroyed }, "one owner of two web views destroys both bindings")

    // A long-lived owner keeps no destroyed binding.
    let lasting = NSObject()
    weak var released: CYLWebViewPageBinding?
    autoreleasepool {
        let view = appBoundWebView()
        let b = view.cylObserveWebPages(owner: lasting)
        released = b
        b.onDestroy()
    }
    spinRunLoop { released == nil }
    check(released == nil, "a long-lived owner keeps no destroyed binding")

    // A leave block that starts a page: that page is left too.
    var log: [String] = []
    let host = NSObject()
    let controller = CYLWebPageController(host: host)
    controller.pageStarted(url: first)
    var nested: CYLWebPage?
    host.cylAddLifecycleCallback(for: .webPageDidLeave, invokeOnce: true) { [unowned controller] _, _, _ in
        nested = controller.pageStarted(url: third)
        nested?.document.addCleanup { log.append("nested cleanup") }
    }
    let after = controller.pageStarted(url: second)
    check(nested?.isLeft == true && log == ["nested cleanup"] && controller.currentPage === after && after?.url == second,
          "a page started by a leave block is left", "\(log)")

    // The sample of docs/Usage-iOS.md: the screen deallocates.
    weak var sample: WebSampleScreen?
    autoreleasepool {
        let screen = WebSampleScreen()
        sample = screen
        screen.viewDidLoad()
        screen.pages?.didStartProvisionalNavigation(nil, url: first)
    }
    check(sample == nil, "the Usage-iOS web page sample deallocates")
}

extension NSObject {
    /// An owner that lives as long as the test process.
    static let keepAlive = NSObject()
}

final class WebPageOwnerBox: @unchecked Sendable {
    private var object: NSObject?
    init(_ object: NSObject?) { self.object = object }
    func release() { object = nil }
}

/// Runs the run loop until `done`, at most 20 s: a fixed wait was too short on a loaded machine.
func spinRunLoop(until done: () -> Bool) {
    let end = Date(timeIntervalSinceNow: 20)
    while !done() && Date() < end { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
}

/// The same for the async checks.
@MainActor
/// Waits for `done`. A wait that reaches its limit is a failed check of its own: the checks after it would otherwise
/// report a stall as a wrong result.
func webPageWait(line: UInt = #line, until done: () -> Bool) async {
    let end = Date(timeIntervalSinceNow: webPageWaitLimit)
    while !done() && Date() < end { await webPagePause(0.05) }
    if !done() { check(false, "wait at main.swift:\(line) ended within \(webPageWaitLimit) s") }
}

let webPageWaitLimit: Double = 20

/// Releases owners on a background queue while the main thread destroys their bindings. A callback model that outlives
/// its owner runs the owner's blocks on freed memory: the process dies.
func raceOwnerReleaseAgainstOnDestroy(rounds: Int) {
    let view = appBoundWebView()
    let group = DispatchGroup()
    let queue = DispatchQueue(label: "cyl.test.owners", attributes: .concurrent)
    for _ in 0..<rounds {
        autoreleasepool {
            var owner: NSObject? = NSObject()
            let binding = view.cylObserveWebPages(owner: owner)
            let box = WebPageOwnerBox(owner)
            owner = nil
            queue.async(group: group) { box.release() }
            binding.onDestroy()
        }
    }
    group.wait()
}

/// Drops the owner on a background thread while the main thread waits, so the main queue has not run yet.
func releaseInBackground(_ box: WebPageOwnerBox) {
    let group = DispatchGroup()
    DispatchQueue.global().async(group: group) { box.release() }
    group.wait()
}

func webPagePause(_ seconds: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

/// A loopback HTTP server that sends the headers and part of the body of a longer response, then drops the connection
/// when the test asks for it.
final class CutOffServer {
    private let listener: NWListener
    private var held: [NWConnection] = []
    var port: UInt16 { listener.port?.rawValue ?? 0 }
    var isHolding: Bool { !held.isEmpty }

    init?() {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        guard let listener = try? NWListener(using: parameters) else { return nil }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener.start(queue: .main)
    }

    /// Reads the request and sends the headers and a part of the body; the connection stays open.
    private func accept(_ connection: NWConnection) {
        connection.start(queue: .main)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] _, _, _, _ in
            self?.answer(connection)
        }
    }

    private func answer(_ connection: NWConnection) {
        let body = "<html><body>" + String(repeating: "<p>x</p>", count: 2000)
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(body.utf8.count * 4)\r\n\r\n"
        connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in
            // A failed send shows as a missing commit, which the checks report.
        })
        held.append(connection)
    }

    func drop(reset: Bool) {
        held.forEach { reset ? $0.forceCancel() : $0.cancel() }
        held = []
    }

    func stop() {
        drop(reset: false)
        listener.cancel()
    }
}

/// Forwards the delegate callbacks as an app does and records them.
final class ForwardingDelegate: NSObject, WKNavigationDelegate {
    var pages: CYLWebViewPageBinding?
    var calls: [String] = []

    /// The checks load from the loopback server only: every other navigation is cancelled.
    func webView(_: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.host == "127.0.0.1" ? .allow : .cancel
    }

    func webView(_: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        calls.append("start")
        pages?.didStartProvisionalNavigation(navigation)
    }

    func webView(_: WKWebView, didCommit navigation: WKNavigation!) {
        calls.append("commit")
        pages?.didCommit(navigation)
    }

    func webView(_: WKWebView, didFinish navigation: WKNavigation!) {
        calls.append("finish")
        pages?.didFinish(navigation)
    }

    func webView(_: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        calls.append("fail \((error as NSError).code)")
        pages?.didFail(navigation, withError: error)
    }

    func webView(_: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        calls.append("fail provisional \((error as NSError).code)")
        pages?.didFailProvisionalNavigation(navigation, withError: error)
    }
}

/// Real loads: the connection is lost after the commit. An orderly close and a reset.
@MainActor
func runWebPageConnectionLossTests() async {
    guard let server = CutOffServer() else { return check(false, "connection lost: a loopback server starts") }
    defer { server.stop() }
    await webPageWait { server.port != 0 }
    // Without a port every check below fails with an unrelated message.
    guard server.port != 0 else { return check(false, "connection lost: the loopback server has a port within the wait") }
    let address = URL(string: "http://127.0.0.1:\(server.port)/page")!
    for reset in [false, true] {
        let how = reset ? "reset" : "closed"
        let view = appBoundWebView()
        let delegate = ForwardingDelegate()
        view.navigationDelegate = delegate
        delegate.pages = view.cylObserveWebPages()
        var events: [String] = []
        for event in [CYLLifecycleEvent.webPageDidStart, .webPageDidCommit, .webPageDidFinish, .webPageDidFail, .webPageDidLeave] {
            view.cylAddLifecycleCallback(for: event) { _, _, info in
                events.append("\(event) \(info.webPage?.index ?? -1) \(info.webPage?.error?.code ?? 0)")
            }
        }
        view.load(URLRequest(url: address))
        await webPageWait { delegate.calls.contains("commit") && server.isHolding }
        server.drop(reset: reset)
        await webPageWait { delegate.calls.count > 2 }
        await webPagePause(0.5)
        check(delegate.calls == ["start", "commit", "fail -1005"], "connection \(how) after the commit: WebKit fails the load",
              "\(delegate.calls)")
        check(events == ["webPageDidStart 1 0", "webPageDidCommit 1 0", "webPageDidFail 1 -1005"],
              "connection \(how) after the commit: the page fails once and does not finish", "\(events)")
        events = []
        view.reload()
        await webPageWait { events.contains("webPageDidCommit 2 0") }
        check(events == ["webPageDidLeave 1 -1005", "webPageDidStart 2 0", "webPageDidCommit 2 0"],
              "connection \(how) after the commit: a reload leaves the failed page", "\(events)")
        delegate.pages?.onDestroy()
        server.drop(reset: false)
    }
}

/// The web page checks that need the main queue and WebKit's callbacks to run.
@MainActor
func runWebPageAsyncTests() async {
    let first = webPageURL("a")
    let second = webPageURL("b")
    // An owner released on a background queue destroys on the main thread.
    let backgroundView = appBoundWebView()
    var carried: NSObject? = NSObject()
    let background = backgroundView.cylObserveWebPages(owner: carried)
    var onMain = false
    background.didStartProvisionalNavigation(nil, url: first)
    background.currentPage.document.addCleanup { onMain = Thread.isMainThread }
    let box = WebPageOwnerBox(carried)
    carried = nil
    // Main waits for the release, so the destroy the library queues on main is ahead of the wait below: order on the main
    // queue decides, not the clock. A new thread, because a global queue held this block for seconds on a busy process.
    func releaseOnNewThread() -> Bool {
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread { box.release(); done.signal() }
        return done.wait(timeout: .now() + 60) == .success
    }
    let releaseStart = Date()
    let released = releaseOnNewThread()
    let destroyStart = Date()
    await webPageWait { background.isDestroyed }
    let timing = String(format: "release %.2f s, destroy %.2f s", destroyStart.timeIntervalSince(releaseStart), -destroyStart.timeIntervalSinceNow)
    print("INFO background owner release: \(timing)")
    check(released && background.isDestroyed && onMain, "an owner released in the background destroys on the main thread",
          "released \(released), destroyed \(background.isDestroyed), on main \(onMain), \(timing)")

    // The real closures: the history entry follows the web view, and the end of a load settles a pending address.
    let real = appBoundWebView()
    let realBinding = real.cylObserveWebPages()
    let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("cyl-web-page.html")
    try? "<p>x".write(to: file, atomically: true, encoding: .utf8)
    func settle() async {
        var waited = 0
        repeat {
            await webPagePause(0.5)
            waited += 1
        } while real.isLoading && waited < 60
        await webPagePause(0.5)
    }
    real.loadFileURL(file, allowingReadAccessTo: file)
    await settle()
    check(realBinding.historyEntry()?.url.lastPathComponent == file.lastPathComponent && realBinding.shownURL() == real.url,
          "the history entry and address come from the web view", "\(String(describing: realBinding.historyEntry()?.url))")
    realBinding.didStartProvisionalNavigation(nil, url: first)
    realBinding.didCommit(nil, url: first)
    realBinding.isWebViewLoading = { true }
    realBinding.historyUpdated(url: second)
    real.reload()
    await settle()
    var realLeft: [String] = []
    real.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, info in realLeft.append(info.webPage?.url?.lastPathComponent ?? "-") }
    realBinding.didStartProvisionalNavigation(nil, url: second)
    check(realLeft == ["b"], "the end of a real load settles a pending address", "\(realLeft)")
    realBinding.onDestroy()

    // Real loads with no closure replaced: back to another document, then reload after pushState.
    let folder = URL(fileURLWithPath: NSTemporaryDirectory())
    let pageA = folder.appendingPathComponent("cyl-a.html")
    let pageB = folder.appendingPathComponent("cyl-b.html")
    try? "<p>a".write(to: pageA, atomically: true, encoding: .utf8)
    try? "<p>b<script>onload=()=>setTimeout(()=>history.pushState(null,'','?p'),200)</script>"
        .write(to: pageB, atomically: true, encoding: .utf8)
    let forwarder = WebPageForwarder()
    func finished(_ index: Int) async {
        await webPageWait { forwarder.binding.currentPage.index == index && forwarder.binding.currentPage.isFinished }
        await webPagePause(0.5)
    }
    forwarder.webView.loadFileURL(pageA, allowingReadAccessTo: folder)
    await finished(1)
    forwarder.webView.loadFileURL(pageB, allowingReadAccessTo: folder)
    await finished(2)
    forwarder.webView.goBack()
    await finished(3)
    check(forwarder.left == ["cyl-a.html navigation", "cyl-b.html navigation"], "real loads and goBack are navigations",
          "\(forwarder.left), \(forwarder.starts) starts of 3")
    forwarder.webView.loadFileURL(pageB, allowingReadAccessTo: folder)
    await finished(4)
    await webPageWait { forwarder.webView.url?.query == "p" }
    forwarder.left = []
    forwarder.webView.reload()
    await finished(5)
    check(forwarder.left == ["cyl-b.html reload"] && forwarder.binding.currentPage.url?.query == "p",
          "a real reload after pushState is a reload", "\(forwarder.left) \(String(describing: forwarder.binding.currentPage.url))")
    forwarder.binding.onDestroy()

    // An owner released in the background, and the web view observed again before the main queue runs.
    for hasNext in [true, false] {
        let view = appBoundWebView()
        var gone: NSObject? = NSObject()
        let before = view.cylObserveWebPages(owner: gone)
        let holder = WebPageOwnerBox(gone)
        gone = nil
        releaseInBackground(holder)
        let next = NSObject()
        let after = view.cylObserveWebPages(owner: hasNext ? next : nil)
        await webPagePause(0.5)
        check(after !== before && before.isDestroyed && !after.isDestroyed,
              hasNext ? "the next owner gets a living binding" : "a call without owner gets a living binding")
        withExtendedLifetime(next) { after.onDestroy() }
    }

    // Last: each of these ends or hangs the process when it is broken, and then no RESULT line is printed.
    weak var unopened: WebScreen?
    autoreleasepool {
        let screen = WebScreen()
        unopened = screen
    }
    check(unopened == nil, "a screen released before its first use does not abort")
    weak var computed: WebComputedScreen?
    autoreleasepool {
        let screen = WebComputedScreen()
        computed = screen
        screen.pages.didStartProvisionalNavigation(nil, url: first)
    }
    check(computed == nil, "a computed binding used in deinit does not abort")
    let again = appBoundWebView()
    autoreleasepool {
        let binding = again.cylObserveWebPages()
        binding.didStartProvisionalNavigation(nil, url: first)
        let token = WebPageCancelsOnDeinit(again)
        binding.currentPage.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, _ in _ = token } // the block only holds the token
        binding.onDestroy()
    }
    check(!again.cylObserveWebPages().isDestroyed, "observing again after onDestroy does not hang")

    // Two blocks of one leave each start a page (two leave blocks, or a leave block and a cleanup of the document).
    for withCleanup in [false, true] {
        var started: [Int] = []
        var ended: [Int] = []
        let host = NSObject()
        let controller = CYLWebPageController(host: host)
        let third = webPageURL("c")
        host.cylAddLifecycleCallback(for: .webPageDidStart) { [unowned controller] _, _, info in
            started.append(info.webPage?.index ?? -1)
            if withCleanup { info.webPage?.document.addCleanup { [unowned controller] in _ = controller.pageStarted(url: third) } }
        }
        for _ in 0..<(withCleanup ? 1 : 2) {
            host.cylAddLifecycleCallback(for: .webPageDidLeave) { [unowned controller] _, _, info in
                if !ended.contains(info.webPage?.index ?? -1) { ended.append(info.webPage?.index ?? -1) }
                _ = controller.pageStarted(url: third)
            }
        }
        controller.pageStarted(url: first)
        let wanted = controller.pageStarted(url: second)
        let shown = wanted != nil && controller.currentPage === wanted && wanted?.url == second
        controller.destroy()
        check(shown && started == ended, withCleanup ? "a leave block and a cleanup that each start a page"
              : "two leave blocks that each start a page", "start \(started) leave \(ended)")
    }

    raceOwnerReleaseAgainstOnDestroy(rounds: 20000)
    check(true, "owners released in the background while the main thread destroys their bindings")
}

/// The creation and `deinit` of the sample of docs/Usage-iOS.md, "Web page events".
final class WebSampleScreen: NSObject {
    let webView = appBoundWebView()
    var pages: CYLWebViewPageBinding?
    func pageWasLeft() { /* the test is about deallocation */ }
    func viewDidLoad() {
        pages = webView.cylObserveWebPages(owner: self)
        webView.cylAddLifecycleCallback(for: .webPageDidStart) { [weak self] _, _, info in
            // Runs once, when this page is left. Never capture self strongly here (see below).
            info.webPage?.document.addCleanup { [weak self] in self?.pageWasLeft() }
        }
    }
    deinit { pages?.onDestroy() }
}

/// The cases of the review of PR 98.
func runWebPageSecondReviewTests(first: URL, second: URL) {
    let third = webPageURL("c")
    let fragment = URL(string: first.absoluteString + "#s")!

    // loadHTMLString has no history entry: a load() asked for while it commits does not give it the next address.
    var script = WebPageScript()
    var shown: URL? = first
    script.binding.shownURL = { shown }
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil)
    shown = third
    script.binding.didCommit(nil)
    check(script.binding.currentPage.url == first, "a commit without any entry keeps the start's address",
          "\(String(describing: script.binding.currentPage.url))")

    // A redirected commit that reuses its history entry takes the entry's new address.
    script = WebPageScript()
    let reusedItem = NSObject()
    script.entry = (item: reusedItem, url: first)
    shown = first
    script.binding.shownURL = { shown }
    script.binding.didStartProvisionalNavigation(nil)
    script.entry = (item: reusedItem, url: second)
    shown = third
    script.binding.didCommit(nil)
    check(script.binding.currentPage.url == second, "a redirected commit in a reused entry takes its address",
          "\(String(describing: script.binding.currentPage.url))")

    // location.hash, goBack() and reload() while the page still loads.
    script = WebPageScript()
    let plainItem = NSObject()
    let hashItem = NSObject()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.entry = (item: plainItem, url: first)
    script.binding.didCommit(nil, url: first)
    script.entry = (item: hashItem, url: fragment)
    script.binding.historyUpdated(url: fragment)
    script.binding.historyUpdated(url: first)
    script.entry = (item: plainItem, url: first)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(script.left == ["a reload"], "reload after going back over a fragment while loading", "\(script.left)")

    // The same, the load cancelled once the entry has moved back: the step is still settled.
    script = WebPageScript()
    let backItem = NSObject()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.entry = (item: backItem, url: first)
    script.binding.didCommit(nil, url: first)
    script.entry = (item: NSObject(), url: fragment)
    script.binding.historyUpdated(url: fragment)
    script.binding.historyUpdated(url: first)
    script.entry = (item: backItem, url: first)
    _ = script.binding.didFail(nil, withError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled))
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(script.left == ["a reload"], "reload after going back over a fragment, the load cancelled", "\(script.left)")

    // A fragment on a loading page without a history entry, then reload().
    script = WebPageScript()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.binding.didCommit(nil, url: first)
    script.binding.historyUpdated(url: fragment)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: fragment)
    check(script.binding.currentPage.isReload, "reload after a fragment on a loading page without an entry", "\(script.left)")

    // load() of the page's address without the fragment stays a navigation.
    script = WebPageScript()
    script.load(fragment)
    script.left = []
    script.load(first)
    check(script.left.count == 1 && script.left[0].hasSuffix("navigation"), "dropping the fragment by load is not a reload",
          "\(script.left)")

    // load() of another page while this one still loads: its finish reports its own address.
    script = WebPageScript()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.entry = (item: NSObject(), url: first)
    script.binding.didCommit(nil, url: first)
    script.binding.historyUpdated(url: third)
    script.binding.didFinish(nil)
    check(script.binding.currentPage.url == first, "an address that is not settled is not the finished page's",
          "\(String(describing: script.binding.currentPage.url))")

    // A failure without a start (an app-bound domain): the page being left keeps its address.
    script = WebPageScript()
    script.load(first)
    script.left = []
    script.loading = true
    script.binding.historyUpdated(url: third)
    _ = script.binding.didFailProvisionalNavigation(nil, withError: NSError(domain: "WKErrorDomain", code: 13,
                                                                            userInfo: [NSURLErrorFailingURLErrorKey: third]))
    check(script.left == ["a navigation"] && !script.binding.currentPage.isReload, "a failure without a start is not a reload",
          "\(script.left)")

    // A blocked load has no start of its own: its provisional failure is not that of the committed page that still loads.
    script = WebPageScript()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.entry = (item: NSObject(), url: first)
    script.binding.didCommit(nil, url: first)
    script.binding.historyUpdated(url: third)
    let blocked = NSError(domain: "WKErrorDomain", code: 13, userInfo: [NSURLErrorFailingURLErrorKey: third])
    let failed = script.binding.didFailProvisionalNavigation(nil, withError: blocked)
    check(!failed && !script.binding.currentPage.isFailed, "a blocked load does not fail the page that still loads",
          "\(failed) \(String(describing: script.binding.currentPage.error))")
    script.binding.didFinish(nil)
    check(script.binding.currentPage.isFinished && script.binding.currentPage.url == first, "that page still finishes, at its address",
          "\(String(describing: script.binding.currentPage.url))")

    // The order WebKit gives on a simulator: a page fails, then a blocked load fails without a start of its own.
    script = WebPageScript()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    let unreachable = NSError(domain: "WebKitErrorDomain", code: 103, userInfo: [NSURLErrorFailingURLErrorKey: first])
    _ = script.binding.didFailProvisionalNavigation(nil, withError: unreachable)
    script.left = []
    check(script.binding.didFailProvisionalNavigation(nil, withError: blocked)
              && script.binding.currentPage.url == third && script.binding.currentPage.error?.code == 13
              && script.left == ["a navigation"],
          "after a failed page a failure for another address is a page of its own", "\(script.left)")

    // As the other ports: a second report is the same failure by either address, until that load finishes.
    let failing = CYLWebPageController()
    failing.pageStarted(url: first)
    check(failing.pageFailed(url: second), "the failure of another address fails the page that loads")
    check(!failing.pageFailed(url: second) && !failing.pageFailed(url: first) && !failing.pageFailed()
              && failing.currentPage.index == 1, "a second report of a failure by either address is ignored")
    check(!failing.pageFinished() && failing.pageFailed(url: second) && failing.currentPage.index == 2,
          "a failure after the failed page finished is a new page", "\(failing.currentPage.index)")
    let adopted = failing.currentPage
    check(failing.pageFailed(url: third) && failing.currentPage.index == 3 && adopted.isLeft
              && failing.pageStarted(url: third) === failing.currentPage,
          "a failure for another address is a new page that its start keeps", "\(failing.currentPage.index)")

    // A leave block that starts a page every time: every started page is left once.
    var started: [Int] = []
    var ended: [Int] = []
    let host = NSObject()
    let controller = CYLWebPageController(host: host)
    host.cylAddLifecycleCallback(for: .webPageDidStart) { _, _, info in started.append(info.webPage?.index ?? -1) }
    host.cylAddLifecycleCallback(for: .webPageDidLeave) { [unowned controller] _, _, info in
        ended.append(info.webPage?.index ?? -1)
        _ = controller.pageStarted(url: third)
    }
    controller.pageStarted(url: first)
    controller.pageStarted(url: second)
    controller.destroy()
    check(started == ended, "every page started by a leave block is left once", "start \(started) leave \(ended)")

    // onDestroy() takes its block off a long-lived owner.
    let owner = NSObject()
    let observed = appBoundWebView()
    let owned = observed.cylObserveWebPages(owner: owner)
    owned.onDestroy()
    check(!owner.cylCancelDeallocCallback(key: "cyl.webview.\(owned.serial)"), "onDestroy takes its block off the owner")

    // The web view goes to the next owner from the first owner's deinit.
    let pooled = appBoundWebView()
    let next = NSObject()
    var handed: CYLWebViewPageBinding?
    autoreleasepool {
        var holder: WebPageDeinitHook? = WebPageDeinitHook()
        _ = pooled.cylObserveWebPages(owner: holder)
        holder?.onDeinit = { handed = pooled.cylObserveWebPages(owner: next) }
        holder = nil
    }
    check(handed?.isDestroyed == false && pooled.cylObserveWebPages() === handed, "a hand-over in the owner's deinit survives it")
}

/// The cases of the second review of PR 98.
func runWebPageThirdReviewTests(first: URL, second: URL) {
    let third = webPageURL("c")
    let fragment = URL(string: first.absoluteString + "#s")!
    let thirdFragment = URL(string: third.absoluteString + "#x")!

    // A redirect to a fragment, finished, then goBack() to the address without it: not a reload.
    var script = WebPageScript()
    script.load(first)
    script.load(fragment)
    script.left = []
    var full: [URL?] = []
    script.webView.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, info in full.append(info.webPage?.url) }
    script.loading = true
    script.binding.historyUpdated(url: first)
    script.entry = (item: NSObject(), url: first)
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(full == [fragment] && !script.binding.currentPage.isReload, "goBack after a redirect to a fragment is a navigation",
          "\(full) \(script.left)")

    // goBack() over a fragment redirect while the page still loads: a cancelled load does not settle the step.
    for ending in ["cancelled", "finished", "none"] {
        script = WebPageScript()
        script.loading = true
        script.binding.didStartProvisionalNavigation(nil, url: fragment)
        script.entry = (item: NSObject(), url: fragment)
        script.binding.didCommit(nil, url: fragment)
        script.binding.historyUpdated(url: first)
        if ending == "cancelled" {
            _ = script.binding.didFail(nil, withError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled))
        } else if ending == "finished" {
            script.binding.didFinish(nil)
        }
        script.entry = (item: NSObject(), url: first)
        script.left = []
        var leftAddresses: [URL?] = []
        script.webView.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, info in leftAddresses.append(info.webPage?.url) }
        script.binding.didStartProvisionalNavigation(nil, url: first)
        if ending != "none" {
            check(leftAddresses == [fragment] && !script.binding.currentPage.isReload,
                  "a step over a fragment redirect, \(ending), is a navigation", "\(leftAddresses) \(script.left)")
        } else {
            check(script.binding.currentPage.isReload, "the same step without a failure is a reload", "\(script.left)")
        }
    }

    // A dealloc block of the owner, added before the binding, asks for the web view's pages: the old binding has ended.
    let observed = appBoundWebView()
    var before: CYLWebViewPageBinding?
    var after: CYLWebViewPageBinding?
    autoreleasepool {
        var owner: NSObject? = NSObject()
        owner?.cylWillDealloc { _, _ in after = observed.cylObserveWebPages() }
        before = observed.cylObserveWebPages(owner: owner)
        owner = nil
    }
    check(after != nil && after !== before && before?.isDestroyed == true && after?.isDestroyed == false,
          "a dealloc block of the owner gets a new binding")

    // A load of an address with another path and a fragment is not the page's own fragment.
    script = WebPageScript()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.entry = (item: NSObject(), url: first)
    script.binding.didCommit(nil, url: first)
    script.left = []
    script.binding.historyUpdated(url: thirdFragment)
    script.binding.didStartProvisionalNavigation(nil, url: thirdFragment)
    check(script.left == ["a navigation"] && !script.binding.currentPage.isReload, "a load of another page with a fragment",
          "\(script.left)")

    // load() of the page's address without its fragment while it still loads.
    script = WebPageScript()
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: fragment)
    script.entry = (item: NSObject(), url: fragment)
    script.binding.didCommit(nil, url: fragment)
    script.binding.historyUpdated(url: first)
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(!script.binding.currentPage.isReload, "dropping the fragment by load while loading is not a reload", "\(script.left)")

    // Fragment, back, then load() of another page: the step back is settled when the next address is announced.
    script = WebPageScript()
    let plainItem = NSObject()
    let hashItem = NSObject()
    var leftURLs: [URL?] = []
    script.webView.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, info in leftURLs.append(info.webPage?.url) }
    script.loading = true
    script.binding.didStartProvisionalNavigation(nil, url: first)
    script.entry = (item: plainItem, url: first)
    script.binding.didCommit(nil, url: first)
    script.entry = (item: hashItem, url: fragment)
    script.binding.historyUpdated(url: fragment)
    script.binding.historyUpdated(url: first)
    script.entry = (item: plainItem, url: first)
    script.binding.historyUpdated(url: third)
    script.binding.didStartProvisionalNavigation(nil, url: third)
    check(leftURLs == [first], "a step back is settled before the next address", "\(leftURLs)")
}

final class WebPageDeinitHook: NSObject {
    var onDeinit: (() -> Void)?
    deinit { onDeinit?() }
}

/// The computed form of the binding, with the documented `deinit`.
final class WebComputedScreen: NSObject {
    let webView = appBoundWebView()
    var pages: CYLWebViewPageBinding { webView.cylObserveWebPages(owner: self) }
    deinit { pages.onDestroy() }
}

/// Calls back into the web view while it is deallocated.
final class WebPageCancelsOnDeinit {
    private weak var webView: WKWebView?
    init(_ webView: WKWebView) { self.webView = webView }
    deinit { webView?.cylCancelLifecycleCallback(key: "cyl.test") }
}

/// Forwards a real web view's callbacks, as an app does.
final class WebPageForwarder: NSObject, WKNavigationDelegate {
    let webView = appBoundWebView()
    let binding: CYLWebViewPageBinding
    var left: [String] = []
    /// Start callbacks from WebKit: they tell a web process that stopped answering from an error of the library.
    var starts = 0
    private var observation: NSKeyValueObservation?

    override init() {
        binding = webView.cylObserveWebPages()
        super.init()
        webView.navigationDelegate = self
        observation = webView.observe(\.url) { [unowned self] view, _ in binding.historyUpdated(url: view.url) }
        webView.cylAddLifecycleCallback(for: .webPageDidLeave) { [unowned self] _, _, info in
            left.append("\(info.webPage?.url?.lastPathComponent ?? "-") \(info.webPage?.leaveReason == .reload ? "reload" : "navigation")")
        }
    }

    /// The test loads local files only: every other navigation is cancelled.
    func webView(_: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.isFileURL == true ? .allow : .cancel
    }
    func webView(_: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        starts += 1
        binding.didStartProvisionalNavigation(navigation)
    }
    func webView(_: WKWebView, didCommit navigation: WKNavigation!) { binding.didCommit(navigation) }
    func webView(_: WKWebView, didFinish navigation: WKNavigation!) { binding.didFinish(navigation) }
}

/// The other orders of `url`, start, commit, failure and cancel.
func runWebPageURLOrderTests(first: URL, second: URL) {
    let third = webPageURL("c")

    // A reload changes no address.
    var script = WebPageScript()
    script.load(first)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: first)
    check(script.left == ["a reload"], "reload with no url change", "\(script.left)")

    // A redirect: url and start with the old address, url with the new one before the commit.
    script = WebPageScript()
    script.load(first)
    script.left = []
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.binding.historyUpdated(url: third)
    check(script.binding.currentPage.url == second, "a redirect before the commit does not move the page",
          "\(String(describing: script.binding.currentPage.url))")
    script.entry = (item: NSObject(), url: third)
    script.binding.didCommit(nil, url: third)
    check(script.left == ["a navigation"] && script.binding.currentPage.url == third, "the commit brings the redirect's address",
          "\(script.left)")

    // pushState, replaceState, fragment, history.back in a script: the entry matches, the page follows and is not left.
    script = WebPageScript()
    script.load(first)
    script.left = []
    script.entry = (item: NSObject(), url: second)
    script.binding.historyUpdated(url: second)
    check(script.left.isEmpty && script.binding.currentPage.url == second, "the page follows a script change", "\(script.left)")
    script.load(third)
    check(script.left == ["b navigation"], "leaving after a script change reports the new address", "\(script.left)")

    // goBack inside one document, then a script change whose entry matches: nothing stays pending.
    script = WebPageScript()
    script.load(first)
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.loading = false
    script.entry = (item: NSObject(), url: third)
    script.binding.historyUpdated(url: third)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: third)
    check(script.left == ["c reload"], "a matching change settles an earlier pending one", "\(script.left)")

    // Synthetic order (not seen from WebKit): a start without its url change keeps what is pending out of it.
    script = WebPageScript()
    script.load(first)
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: third)
    check(script.left == ["b navigation"], "a load of another address leaves the pending one", "\(script.left)")

    // A commit settles the address: the next load of it is a reload.
    script = WebPageScript()
    script.load(first)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.binding.didCommit(nil, url: second)
    script.loading = true
    script.binding.historyUpdated(url: third)
    script.binding.didCommit(nil, url: second)
    script.left = []
    script.binding.didStartProvisionalNavigation(nil, url: third)
    check(script.left == ["c reload"], "a commit settles a pending address", "\(script.left)")

    // Stopped or downloaded before the commit: url goes to the new address and back, then the failure is ignored.
    for error in [NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled), NSError(domain: "WebKitErrorDomain", code: 102)] {
        script = WebPageScript()
        script.load(first)
        script.left = []
        script.loading = true
        script.binding.historyUpdated(url: second)
        script.binding.didStartProvisionalNavigation(nil, url: second)
        script.binding.historyUpdated(url: first)
        check(!script.binding.didFailProvisionalNavigation(nil, withError: error), "\(error.domain) \(error.code) is no failure")
        script.end()
        script.load(first)
        check(script.left == ["a navigation", "b navigation"], "leaving a page stopped before its commit (\(error.code))",
              "\(script.left)")
    }

    // Stopped after the commit: no failure, and loading the same address is a reload.
    script = WebPageScript()
    script.load(first)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.binding.didCommit(nil, url: second)
    check(!script.binding.didFail(nil, withError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)),
          "a cancel after the commit is no failure")
    script.left = []
    script.load(second)
    check(script.left == ["b reload"], "reload after stopping a committed page", "\(script.left)")

    // A failed load: url goes back first, the failing address comes with the error.
    script = WebPageScript()
    script.load(first)
    script.left = []
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.binding.historyUpdated(url: first)
    check(script.binding.didFailProvisionalNavigation(nil, withError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotFindHost,
                                                                              userInfo: [NSURLErrorFailingURLErrorKey: second]))
          && script.binding.currentPage.url == second, "a failed load keeps its address")
    script.end()
    script.load(second)
    check(script.left == ["a navigation", "b reload"], "trying a failed address again is a reload", "\(script.left)")

    // Superseded before its commit: the second address is announced while the first page is not committed.
    script = WebPageScript()
    script.load(first)
    script.left = []
    script.loading = true
    script.binding.historyUpdated(url: second)
    script.binding.didStartProvisionalNavigation(nil, url: second)
    script.binding.historyUpdated(url: third)
    script.binding.didStartProvisionalNavigation(nil, url: third)
    check(script.left == ["a navigation", "b navigation"], "a superseded load keeps its own address", "\(script.left)")
}

/// Order across page, host and center; destroy from a block; history; scopes; the blank page; the binding's other paths.
func runWebPageMoreTests(first: URL, second: URL) {
    CYLLifecycleCenter.reset()
    log = []
    var host = NSObject()
    var controller = CYLWebPageController(host: host)
    host.cylAddLifecycleCallback(for: .webPageDidStart, timing: .beforeSuper) { _, _, _ in log.append("host before") }
    host.cylAddLifecycleCallback(for: .webPageDidStart) { _, _, _ in log.append("host after") }
    CYLLifecycleCenter.addCallback(for: .webPageDidStart) { _, _, _ in log.append("global start") }
    let page = controller.pageStarted(url: first)!
    check(log == ["host before", "host after", "global start"], "web page start order: before, after, center", "\(log)")
    log = []
    page.cylAddLifecycleCallback(for: .webPageDidFinish) { _, _, _ in log.append("page") }
    host.cylAddLifecycleCallback(for: .webPageDidFinish) { _, _, _ in log.append("host") }
    CYLLifecycleCenter.addCallback(for: .webPageDidFinish) { _, _, _ in log.append("global") }
    check(!controller.pageFailed(url: first, isMainFrame: false) && !page.isFailed, "web page sub-resource failure ignored")
    controller.pageFinished()
    check(log == ["page", "host", "global"], "web page finish order: page, host, center", "\(log)")
    CYLLifecycleCenter.reset()

    // History updates keep the page; a later start of the new address is a reload.
    controller.historyUpdated(url: second)
    check(controller.currentPage === page && page.url == second && !page.isReload, "web page history update keeps the page")
    controller.historyUpdated(url: second, isReload: true)
    check(page.isReload, "web page history update reports a reload")

    // Named scopes end by hand once; with the page they end before the document scope.
    log = []
    page.scope("menu").addCleanup { log.append("menu 1") }
    page.scope("menu").addCleanup { log.append("menu 2") }
    page.scope("player").addCleanup { log.append("player") }
    page.document.addCleanup { log.append("document") }
    check(page.endScope("menu") && !page.endScope("menu") && !page.endScope(CYLWebPage.documentScopeName), "web page end scope by hand")
    page.scope("menu").addCleanup { log.append("menu again") }
    controller.pageStarted(url: first)
    check(log == ["menu 1", "menu 2", "player", "menu again", "document", "host before", "host after"], "web page scope order", "\(log)")

    // Destroy inside a leave block: no new page, one release.
    log = []
    host = NSObject()
    controller = CYLWebPageController(host: host)
    let leaving = controller.pageStarted(url: first)!
    host.cylAddLifecycleCallback(for: .webPageDidLeave) { [unowned controller] _, _, _ in log.append("left"); controller.destroy() }
    leaving.document.addCleanup { log.append("document") }
    check(controller.pageStarted(url: second) == nil && log == ["left", "document"] && leaving.leaveReason == .navigation,
          "web page destroy inside a leave block", "\(log)")

    // Destroy inside the start block of an inferred failure: the left page does not fail.
    host = NSObject()
    controller = CYLWebPageController(host: host)
    controller.pageStarted(url: first)
    controller.pageFinished()
    host.cylAddLifecycleCallback(for: .webPageDidStart) { [unowned controller] _, _, _ in controller.destroy() }
    check(!controller.pageFailed(url: second) && controller.isDestroyed && !controller.currentPage.isFailed,
          "web page destroy inside a start block")

    // The blank page before the first load releases its cleanups without a leave event.
    log = []
    host = NSObject()
    controller = CYLWebPageController(host: host)
    host.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, _ in log.append("left") }
    let blank = controller.currentPage
    blank.document.addCleanup { log.append("blank") }
    controller.pageStarted(url: first)
    check(log == ["blank"] && blank.leaveReason == .navigation, "web page blank page cleanups", "\(log)")

    // The binding: commit, finish, a provisional failure with its failing address, WebKit 102.
    let webView = appBoundWebView()
    let binding = webView.cylObserveWebPages()
    binding.didStartProvisionalNavigation(nil, url: first)
    binding.didCommit(nil, url: first)
    binding.didFinish(nil)
    check(binding.currentPage.isCommitted && binding.currentPage.isFinished, "web page binding commit and finish")
    binding.didStartProvisionalNavigation(nil, url: second)
    check(!binding.didFailProvisionalNavigation(nil, withError: NSError(domain: "WebKitErrorDomain", code: 102)),
          "web page binding ignores WebKit 102")
    let unreachable = NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotFindHost,
                              userInfo: [NSURLErrorFailingURLErrorKey: second])
    check(binding.didFailProvisionalNavigation(nil, withError: unreachable)
          && binding.currentPage.error?.url == second && binding.currentPage.error?.code == NSURLErrorCannotFindHost,
          "web page binding provisional failure with its address")

    // The web view's dealloc leaves the page.
    log = []
    var orphan: CYLWebViewPageBinding?
    weak var weakWebView: WKWebView?
    autoreleasepool {
        let shortLived = appBoundWebView()
        weakWebView = shortLived
        orphan = shortLived.cylObserveWebPages()
        orphan?.didStartProvisionalNavigation(nil, url: first)
        orphan?.currentPage.document.addCleanup { log.append("released") }
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))  // WebKit releases the web view a turn later
    check(orphan?.isDestroyed == true && log == ["released"], "web view dealloc leaves the page", "\(log)")

    // A screen with a weak-self cleanup deallocates, and its deinit lets blocks on the web view hear the last leave.
    log = []
    weak var weakScreen: WebScreen?
    autoreleasepool {
        let screen = WebScreen()
        weakScreen = screen
        screen.open(first)
        screen.webView.cylAddLifecycleCallback(for: .webPageDidLeave) { _, _, _ in log.append("last leave") }
    }
    check(weakScreen == nil, "web page screen with a weak-self cleanup deallocates")
    check(log == ["last leave"], "web page last leave heard on the web view from deinit", "\(log)")
}

/// Design v5: custom events, global observers, forwarding, window moves, screen and scrolling.
func runObservableTests(window: UIWindow) {
    // Custom events: order, userInfo, key replacement, invoke once, cancel.
    log = []
    let poster = NSObject()
    let first = poster.cylAddLifecycleCallback(forCustomEvent: "test.sample.didShow") { owner, identifier, info in
        log.append("a \(info.customEvent ?? "-") \(info.userInfo?["value"] as? String ?? "-") \(info.isDealloc)")
    }
    poster.cylAddLifecycleCallback(forCustomEvent: "test.sample.didShow", invokeOnce: true, key: "once") { _, _, _ in log.append("once") }
    poster.cylAddLifecycleCallback(forCustomEvent: "test.sample.didShow", key: "k") { _, _, _ in log.append("k1") }
    poster.cylAddLifecycleCallback(forCustomEvent: "test.sample.didShow", key: "k") { _, _, _ in log.append("k2") }
    poster.cylPostLifecycleEvent("test.sample.didShow", userInfo: ["value": "3"])
    poster.cylPostLifecycleEvent("test.sample.didShow", userInfo: ["value": "4"])
    check(log == ["a test.sample.didShow 3 false", "once", "k2", "a test.sample.didShow 4 false", "k2"], "custom events: order, userInfo, invoke once, replace by key", "\(log)")
    check(poster.cylCancelLifecycleCallback(identifier: first), "custom events: cancel by identifier")
    log = []
    poster.cylPostLifecycleEvent("another")
    check(log.isEmpty, "custom events: another name does not fire")

    // Global observers: after the owner's blocks, owner type, key, cancel, custom events, never dealloc.
    CYLLifecycleCenter.reset()
    log = []
    let owned = NSObject()
    owned.cylAddLifecycleCallback(forCustomEvent: "c") { _, _, _ in log.append("own") }
    CYLLifecycleCenter.addCallback(forCustomEvent: "c") { owner, _, info in log.append("g1 \(owner === owned) \(info.customEvent ?? "-")") }
    CYLLifecycleCenter.addCallback(forCustomEvent: "c", ownerType: UIView.self) { _, _, _ in log.append("only views") }
    let removable = CYLLifecycleCenter.addCallback(forCustomEvent: "c", key: "k") { _, _, _ in log.append("removable") }
    owned.cylPostLifecycleEvent("c")
    check(log == ["own", "g1 true c", "removable"], "global observers: after the owner's blocks, owner type filter", "\(log)")
    check(CYLLifecycleCenter.cancelCallback(identifier: removable), "global observers: cancel by identifier")
    check(!CYLLifecycleCenter.cancelCallback(key: "k"), "global observers: a cancelled observer is gone")
    log = []
    do {
        let dying = NSObject()
        dying.cylWillDealloc { _, _, _ in log.append("own dealloc") }
        CYLLifecycleCenter.addCallback(for: .viewDidLoad) { _, _, _ in log.append("global at dealloc") }
    }
    check(log == ["own dealloc"], "global observers: never receive dealloc", "\(log)")

    // Forwarding.
    CYLLifecycleCenter.reset()
    log = []
    let source = NSObject()
    let target = NSObject()
    target.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in log.append("target enter") }
    target.cylAddLifecycleCallback(for: .didLeaveScreen) { _, _, _ in log.append("target leave") }
    target.cylAddLifecycleCallback(forCustomEvent: "test.sample.didShow") { _, _, _ in log.append("target custom") }
    source.cylForwardLifecycleEvents([.didEnterScreen], to: target)
    source.cylFireDerived(.didEnterScreen)
    source.cylFireDerived(.didLeaveScreen)
    check(log == ["target enter"], "forwarding: only the chosen events reach the target", "\(log)")
    log = []
    source.cylForwardLifecycleEvents(to: target)
    source.cylFireDerived(.didLeaveScreen)
    source.cylPostLifecycleEvent("test.sample.didShow")
    source.cylFireDerived(.didEnterScreen)
    check(log == ["target leave", "target custom", "target enter"], "forwarding: a second forward replaces the first (no double delivery)", "\(log)")

    // Window moves and screen events of a view.
    log = []
    let host = window.rootViewController?.view ?? window
    let probe = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    probe.cylAddLifecycleCallback(for: .willMoveToWindow) { _, _, info in log.append("will \(info.window == nil ? "nil" : "window")") }
    probe.cylAddLifecycleCallback(for: .didMoveToWindow) { _, _, info in log.append("did \(info.window == nil ? "nil" : "window")") }
    probe.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in log.append("enter") }
    probe.cylAddLifecycleCallback(for: .didLeaveScreen) { _, _, _ in log.append("leave") }
    host.addSubview(probe)
    probe.isHidden = true
    probe.isHidden = false
    probe.removeFromSuperview()
    check(log == ["will window", "did window", "enter", "leave", "enter", "will nil", "did nil", "leave"], "window moves and screen events of a view", "\(log)")

    // didTouchOutside: a view hears a touch that began elsewhere in its window, never one on itself or its subviews.
    CYLLifecycleCenter.reset()
    log = []
    let touchBar = UIView(frame: CGRect(x: 0, y: 100, width: 200, height: 40))
    let touchInner = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
    touchBar.addSubview(touchInner)
    let touchOther = UIView(frame: CGRect(x: 0, y: 300, width: 100, height: 100))
    host.addSubview(touchBar)
    host.addSubview(touchOther)
    touchBar.cylAddLifecycleCallback(for: .didTouchOutside) { _, _, info in log.append("outside \(info.touchedView === touchOther ? "other" : "none")") }
    CYLLifecycleSources.dispatchTouchBegan(in: window, touchedView: touchOther)
    CYLLifecycleSources.dispatchTouchBegan(in: window, touchedView: touchBar)
    CYLLifecycleSources.dispatchTouchBegan(in: window, touchedView: touchInner)
    CYLLifecycleSources.dispatchTouchBegan(in: window, touchedView: nil)
    check(log == ["outside other", "outside none"], "didTouchOutside: outside touches only, with the touched view", "\(log)")
    touchBar.removeFromSuperview()
    touchOther.removeFromSuperview()

    // Scrolling: a view reports the scrolling of its scroll view; isUserScrolling follows it; a global observer pauses and resumes.
    CYLLifecycleCenter.reset()
    log = []
    let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    let cell = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    scrollView.addSubview(cell)
    cell.cylAddLifecycleCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("begin") }
    cell.cylAddLifecycleCallback(for: .scrollDidEndDragging) { _, _, info in log.append("end drag \(info.willDecelerate ?? false)") }
    cell.cylAddLifecycleCallback(for: .scrollDidEndScrolling) { _, _, _ in log.append("end scroll") }
    CYLLifecycleCenter.addCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("pause all") }
    CYLLifecycleCenter.addCallback(for: .scrollDidEndScrolling) { _, _, _ in log.append("resume all") }
    host.addSubview(scrollView)
    check(!CYLLifecycleCenter.isUserScrolling, "isUserScrolling is false before a drag")
    let observer = CYLLifecycleSources.scrollObserver(of: scrollView)
    observer.notify(.scrollWillBeginDragging, CYLLifecycleInfo(window: nil, scrollView: scrollView))
    check(CYLLifecycleCenter.isUserScrolling, "isUserScrolling is true while dragging")
    observer.notify(.scrollDidEndDragging, CYLLifecycleInfo(window: nil, scrollView: scrollView, willDecelerate: true))
    observer.notify(.scrollDidEndScrolling, CYLLifecycleInfo(window: nil, scrollView: scrollView))
    check(!CYLLifecycleCenter.isUserScrolling, "isUserScrolling is false after scrolling ended")
    check(log == ["begin", "pause all", "end drag true", "end scroll", "resume all"], "scroll events of a view and the global pause / resume", "\(log)")
    scrollView.removeFromSuperview()

    // A flick: UIKit clears isDecelerating after the last contentOffset change, so only polling sees the end.
    CYLLifecycleCenter.reset()
    log = []
    final class FlickScrollView: UIScrollView {
        var fakeDecelerating = false
        override var isDecelerating: Bool { fakeDecelerating }
        override var isDragging: Bool { false }
    }
    let flick = FlickScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    flick.contentSize = CGSize(width: 100, height: 1000)
    host.addSubview(flick)
    CYLLifecycleCenter.addCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("pause") }
    CYLLifecycleCenter.addCallback(for: .scrollDidEndScrolling) { _, _, _ in log.append("resume") }
    let flickObserver = CYLLifecycleSources.scrollObserver(of: flick)
    flickObserver.dragBegan()
    flick.fakeDecelerating = true
    flickObserver.dragEnded()
    func spin(_ seconds: TimeInterval) {   // a run loop with no source returns at once: keep it alive with a timer
        let keepAlive = Timer.scheduledTimer(withTimeInterval: 0.005, repeats: true) { _ in /* keeps the run loop busy */ }
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        keepAlive.invalidate()
    }
    spin(0.1)
    flick.contentOffset = CGPoint(x: 0, y: 300)   // offset changes while still decelerating
    flick.contentOffset = CGPoint(x: 0, y: 400)
    check(log == ["pause"], "a flick does not resume while it is still decelerating", "\(log)")
    flick.fakeDecelerating = false                 // no further offset change, like UIKit
    spin(0.2)
    check(log == ["pause", "resume"], "a flick resumes once the deceleration is over, without another offset change", "\(log)")
    flick.removeFromSuperview()

    // Teardown mid-scroll: a scroll view that leaves its window while dragged or decelerating never reports the end by itself,
    // so the observer sends it once; a global pause always gets its resume.
    for decelerates in [false, true] {
        CYLLifecycleCenter.reset()
        log = []
        let torn = FlickScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        host.addSubview(torn)
        CYLLifecycleCenter.addCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("pause") }
        CYLLifecycleCenter.addCallback(for: .scrollDidEndScrolling) { _, _, _ in log.append("resume") }
        let tornObserver = CYLLifecycleSources.scrollObserver(of: torn)
        tornObserver.dragBegan()
        if decelerates {
            torn.fakeDecelerating = true
            tornObserver.dragEnded()
            spin(0.1)
        }
        torn.removeFromSuperview()
        let name = decelerates ? "decelerating" : "dragging"
        check(log == ["pause", "resume"] && !CYLLifecycleCenter.isUserScrolling,
              "teardown while \(name): the global pause gets its resume", "\(log)")
        torn.fakeDecelerating = false
        tornObserver.dragEnded()
        spin(0.1)
        check(log == ["pause", "resume"], "teardown while \(name): the end is sent once", "\(log)")
    }

    // A block of a subscribed owner removes the scroll view while it hears the moment: the global observers still hear the begin
    // first, and one end.
    for removeAt in [CYLLifecycleEvent.scrollWillBeginDragging, .scrollDidEndDragging] {
        CYLLifecycleCenter.reset()
        log = []
        let removed = FlickScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        host.addSubview(removed)
        let subscriber = UIView()
        subscriber.cylAddLifecycleCallback(for: removeAt) { _, _, _ in removed.removeFromSuperview() }
        CYLLifecycleCenter.addCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("pause") }
        CYLLifecycleCenter.addCallback(for: .scrollDidEndScrolling) { _, _, _ in log.append("resume") }
        subscriber.cylObserveScrolling(of: removed)
        let removedObserver = CYLLifecycleSources.scrollObserver(of: removed)
        removedObserver.dragBegan()
        removedObserver.dragEnded()
        spin(0.1)
        check(log == ["pause", "resume"] && !CYLLifecycleCenter.isUserScrolling,
              "removed inside a \(removeAt) block: begin, then one end", "\(log)")
    }

    // A global observer cancelled by an earlier one during a dispatch does not run in that dispatch, as on the ports.
    CYLLifecycleCenter.reset()
    log = []
    var cancelledLater: UInt = 0
    CYLLifecycleCenter.addCallback(forCustomEvent: "f8") { _, _, _ in
        log.append("first")
        CYLLifecycleCenter.cancelCallback(identifier: cancelledLater)
    }
    cancelledLater = CYLLifecycleCenter.addCallback(forCustomEvent: "f8") { _, _, _ in log.append("cancelled") }
    NSObject().cylPostLifecycleEvent("f8")
    check(log == ["first"], "global observers: cancelled during a dispatch does not run", "\(log)")

    // A global scroll observer added while the page is already on screen (the app switches the option on later) observes it at once.
    CYLLifecycleCenter.reset()
    log = []
    let livePage = PlainViewController()
    let liveScroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    livePage.view.addSubview(liveScroll)
    appear(livePage, in: window)
    log = []
    check(CYLLifecycleSources.existingScrollObserver(of: liveScroll) == nil, "before the global observer: the scroll view has no observer")
    CYLLifecycleCenter.addCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("pause") }
    let liveObserver = CYLLifecycleSources.existingScrollObserver(of: liveScroll)
    check(liveObserver != nil, "a global scroll observer added later attaches to the scroll view already on screen")
    liveObserver?.dragBegan()
    check(log == ["pause"], "...and hears its drag", "\(log)")

    // A view controller reports didEnterScreen / didLeaveScreen right after viewDidAppear / viewDidDisappear.
    log = []
    let screenController = PlainViewController()
    screenController.cylAddLifecycleCallback(for: .viewDidAppear) { _, _, _ in log.append("appear") }
    screenController.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in log.append("enter") }
    screenController.cylAddLifecycleCallback(for: .viewDidDisappear) { _, _, _ in log.append("disappear") }
    screenController.cylAddLifecycleCallback(for: .didLeaveScreen) { _, _, _ in log.append("leave") }
    screenController.beginAppearanceTransition(true, animated: false)
    screenController.endAppearanceTransition()
    screenController.beginAppearanceTransition(false, animated: false)
    screenController.endAppearanceTransition()
    check(log == ["appear", "enter", "disappear", "leave"], "view controller screen events follow the appearance events", "\(log)")

    runViewWithoutLifecycleInterestChecks(window)
    runLeftScrollViewChecks(window)
    runForwardingControllerChecks()
    runForwardCycleChecks()
    runChangingSubscriberChecks(window)
    runReclassedOwnerCheck()
    runDyingClassMessageCheck()

    // appDidBecomeActiveOnScreen: the app became active again; only owners on screen at that moment hear it, once per activation.
    log = []
    let activeOn = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    window.addSubview(activeOn)
    let activeHidden = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    window.addSubview(activeHidden)
    activeHidden.isHidden = true
    let activeDetached = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    for (name, view) in [("on", activeOn), ("hidden", activeHidden), ("detached", activeDetached)] {
        view.cylAddLifecycleCallback(for: .appDidBecomeActiveOnScreen) { _, _, _ in log.append(name) }
    }
    NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    check(log == ["on"], "appDidBecomeActiveOnScreen: only the view on screen hears the activation", "\(log)")
    NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    check(log == ["on", "on"], "...once per activation", "\(log)")
    activeOn.removeFromSuperview()
    NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    check(log == ["on", "on"], "...and nothing after it left the window", "\(log)")
    var activeHeard: [String] = []
    CYLLifecycleCenter.addCallback(for: .appDidBecomeActiveOnScreen) { owner, _, _ in
        if owner === window.rootViewController { activeHeard.append("root") }
    }
    NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    check(activeHeard == ["root"], "a global appDidBecomeActiveOnScreen observer hears the visible view controllers", "\(activeHeard)")
    CYLLifecycleCenter.reset()

    // A forward does not make a global observer hear the same moment twice; whileUserScrolls pauses and resumes.
    CYLLifecycleCenter.reset()
    var heard: [String] = []
    let forwardSource = NSObject()
    let forwardTarget = NSObject()
    CYLLifecycleCenter.addCallback(for: .didEnterScreen) { owner, _, _ in heard.append(owner === forwardSource ? "source" : "target") }
    CYLLifecycleCenter.addCallback(forCustomEvent: "test.sample.didShow") { owner, _, _ in heard.append(owner === forwardSource ? "source" : "target") }
    forwardSource.cylForwardLifecycleEvents(to: forwardTarget)
    forwardSource.cylFireDerived(.didEnterScreen)
    forwardSource.cylPostLifecycleEvent("test.sample.didShow")
    check(heard == ["source", "source"], "forwarding: a global observer hears each moment once", "\(heard)")
    CYLLifecycleCenter.reset()
    var scrollCalls: [String] = []
    let cancelScroll = CYLLifecycleCenter.whileUserScrolls(pause: { scrollCalls.append("pause") }, resume: { scrollCalls.append("resume") })
    let scroller = NSObject()
    scroller.cylFireDerived(.scrollWillBeginDragging)
    scroller.cylFireDerived(.scrollDidEndScrolling)
    check(scrollCalls == ["pause", "resume"], "whileUserScrolls pauses and resumes", "\(scrollCalls)")
    cancelScroll()
    scroller.cylFireDerived(.scrollWillBeginDragging)
    check(scrollCalls == ["pause", "resume"], "whileUserScrolls: the returned function cancels both observers")
    CYLLifecycleCenter.reset()

    // Debug log: off by default, then names the owner, event, timing and the number of blocks; dealloc observers.
    CYLLifecycleLog.isEnabled = false
    var lines: [String] = []
    CYLLifecycleLog.sink = { lines.append($0) }
    let logged = NSObject()
    logged.cylAddLifecycleCallback(forCustomEvent: "test.sample.didPause") { _, _, _ in /* only the log line is tested */ }
    logged.cylPostLifecycleEvent("test.sample.didPause")
    check(lines.isEmpty, "debug log: disabled prints nothing")
    CYLLifecycleLog.isEnabled = true
    logged.cylPostLifecycleEvent("test.sample.didPause")
    let describe = CYLLifecycleLog.describe(logged)
    check(lines == ["[CYLLifecycle] \(describe) posts test.sample.didPause: 1 block(s)"], "debug log: names the owner, the event and the block count", "\(lines)")
    var destroyed: [String] = []
    let observerId = CYLLifecycleCenter.addDeallocObserver { description, info in destroyed.append("\(description) \(info.isDealloc)") }
    var dyingDescription = ""
    do {
        let dying = NSObject()
        dying.cylWillDealloc { _, _, _ in /* only the registration is tested */ }
        dyingDescription = CYLLifecycleLog.describe(dying)
    }
    check(destroyed == ["\(dyingDescription) true"], "dealloc observer: learns that any object with blocks was destroyed", "\(destroyed)")
    check(CYLLifecycleCenter.cancelDeallocObserver(identifier: observerId), "dealloc observer: cancel")
    CYLLifecycleLog.isEnabled = false
    CYLLifecycleLog.sink = { print($0) }
    CYLLifecycleCenter.reset()
}

@objc(CYLTestAppDelegate)
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        true
    }
}

// MARK: - Checks that run before anything installs a hook

/// An appearance and a disappearance, as UIKit drives them.
func appearAndDisappear(_ viewController: UIViewController) {
    viewController.beginAppearanceTransition(true, animated: false)
    viewController.endAppearanceTransition()
    viewController.beginAppearanceTransition(false, animated: false)
    viewController.endAppearanceTransition()
}

/// Hooks stay once installed, so each of these runs in a launch of its own (`-beforeHooks <name>`, see the test script).
func runHookInstallCheck(_ name: String, window: UIWindow) {
    check(!CYLLifecycleSources.windowHooksInstalled && !CYLLifecycleHooks.isInstalled, "\(name): no hook is installed yet")
    log = []
    switch name {
    case "scrollBeforeWindow":
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        scrollView.addSubview(view)
        view.cylAddLifecycleCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("drag") }
        window.addSubview(scrollView)
        CYLLifecycleSources.existingScrollObserver(of: scrollView)?.dragBegan()
        check(log == ["drag"], "a scroll block on a view not yet in a window hears the drag", "\(log)")
    case "controllerScreenBlocks":
        let controller = PlainViewController()
        controller.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in log.append("enter") }
        controller.cylAddLifecycleCallback(for: .didLeaveScreen) { _, _, _ in log.append("leave") }
        appearAndDisappear(controller)
        check(log == ["enter", "leave"], "a view controller with only screen blocks hears them", "\(log)")
    case "controllerScrollBlocks":
        let controller = PlainViewController()
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        controller.view.addSubview(scrollView)
        controller.cylAddLifecycleCallback(for: .scrollWillBeginDragging) { _, _, _ in log.append("drag") }
        window.addSubview(controller.view)
        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
        CYLLifecycleSources.existingScrollObserver(of: scrollView)?.dragBegan()
        check(log == ["drag"], "a view controller with only a scroll block hears the drag", "\(log)")
    case "controllerForwardAll":
        let controller = PlainViewController()
        let target = NSObject()
        target.cylAddLifecycleCallback(for: .didEnterScreen) { _, _, _ in log.append("enter") }
        target.cylAddLifecycleCallback(for: .didLeaveScreen) { _, _, _ in log.append("leave") }
        target.cylAddLifecycleCallback(for: .viewDidAppear) { _, _, _ in log.append("appear") }
        target.cylAddLifecycleCallback(for: .viewDidDisappear) { _, _, _ in log.append("disappear") }
        controller.cylForwardLifecycleEvents(to: target)
        appearAndDisappear(controller)
        check(log == ["appear", "enter", "disappear", "leave"],
              "a view controller with only a forward of all events delivers appearance and screen events, once each", "\(log)")
    case "controllerForwardObserved":
        for timing in [CYLLifecycleTiming.beforeSuper, .end] {
            CYLLifecycleCenter.addCallback(for: .viewDidAppear, timing: timing) { _, _, _ in /* another part of the app */ }
        }
        let controller = PlainViewController()
        let target = NSObject()
        target.cylAddLifecycleCallback(for: .viewDidAppear) { _, _, _ in log.append("appear") }
        controller.cylForwardLifecycleEvents([.viewDidAppear], to: target)
        appearAndDisappear(controller)
        check(log == ["appear"], "a global observer of another timing does not switch a forward off", "\(log)")
    case "controllerForwardSome":
        let controller = PlainViewController()
        let target = NSObject()
        target.cylAddLifecycleCallback(for: .viewDidAppear) { _, _, _ in log.append("appear") }
        target.cylAddLifecycleCallback(for: .viewDidDisappear) { _, _, _ in log.append("disappear") }
        controller.cylForwardLifecycleEvents([.viewDidAppear], to: target)
        appearAndDisappear(controller)
        check(log == ["appear"], "a view controller that only forwards one event delivers that event", "\(log)")
    case "globalControllerScreen":
        var heard: [ObjectIdentifier: [String]] = [:]
        CYLLifecycleCenter.addCallback(for: .didEnterScreen) { owner, _, _ in heard[ObjectIdentifier(owner), default: []].append("enter") }
        CYLLifecycleCenter.addCallback(for: .didLeaveScreen) { owner, _, _ in heard[ObjectIdentifier(owner), default: []].append("leave") }
        func events(_ owner: AnyObject) -> [String] { heard[ObjectIdentifier(owner)] ?? [] }
        let plain = PlainViewController()
        appearAndDisappear(plain)
        check(events(plain) == ["enter", "leave"], "global screen observers hear a view controller without blocks", "\(events(plain))")
        CYLLifecycleCenter.addCallback(for: .viewDidAppear) { _, _, _ in /* makes the appearance event observed */ }
        let observed = PlainViewController()
        appearAndDisappear(observed)
        check(events(observed) == ["enter", "leave"], "...also with a global viewDidAppear observer", "\(events(observed))")
        let blocked = PlainViewController()
        for (event, word) in [(CYLLifecycleEvent.viewDidAppear, "appear"), (.didEnterScreen, "enter"),
                              (.viewDidDisappear, "disappear"), (.didLeaveScreen, "leave")] {
            blocked.cylAddLifecycleCallback(for: event) { _, _, _ in log.append(word) }
        }
        appearAndDisappear(blocked)
        check(log == ["appear", "enter", "disappear", "leave"] && events(blocked) == ["enter", "leave"],
              "a view controller with blocks: screen events after the appearance events, once", "\(log) \(events(blocked))")
        let parent = PlainViewController()
        let child = PlainViewController()
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        appearAndDisappear(parent)
        check(events(parent) == ["enter", "leave"] && events(child) == ["enter", "leave"],
              "a container and its child each hear one enter and one leave", "\(events(parent)) \(events(child))")
    default:
        check(false, "unknown check \(name)")
    }
    print("RESULT: \(failures.isEmpty ? "PASS" : "FAIL") \(passes) passed, \(failures.count) failed \(failures)")
    fflush(stdout)
    exit(failures.isEmpty ? 0 : 1)
}

// MARK: - Owners whose references Core Foundation or libdispatch counts

/// A new object of the type `name`. Retaining one of these while it is disposed of ends the process.
func makeCountedOwner(_ name: String) -> NSObject? {
    switch name {
    case "Timer": return Timer(timeInterval: 100, repeats: false) { _ in /* never scheduled */ }
    case "NSURL": return NSURL(string: ["https:", "", "example.com", "a"].joined(separator: "/")) // never loaded
    case "InputStream": return InputStream(data: Data([1, 2, 3]))
    case "NSMutableString": return NSMutableString(string: "abc def ghi jkl mno pqr")
    case "NSNumber": return NSNumber(value: 1_234_567_890_123_456.5)
    case "CGImage":
        let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage().map { unsafeBitCast($0, to: NSObject.self) }
    case "DispatchQueue": return DispatchQueue(label: "cyl.test.counted")
    default: return nil
    }
}

/// Every way the library keeps something for an owner; no block uses its owner. A crash leaves no RESULT line.
func runCountedOwnerCheck(_ name: String) {
    var runs = 0
    let partner = NSObject()
    partner.cylAddLifecycleCallback(for: .didReceiveMemoryWarning) { _, _, _ in /* only a forward target */ }
    func scenario(_ title: String, _ expectedRuns: Int, _ prepare: (NSObject) -> Void) {
        print("INFO \(name): \(title)")
        fflush(stdout)
        runs = 0
        var made = false
        autoreleasepool {
            guard let owner = makeCountedOwner(name) else { return }
            made = true
            prepare(owner)
        }
        check(made && runs == expectedRuns, "\(name): \(title)", "made \(made), runs \(runs)")
    }
    scenario("a dealloc block runs once", 1) { $0.cylWillDealloc(callback: { _, _, _ in runs += 1 }) }
    scenario("only a weak key", 0) { $0.cylSetWeakObject(partner, forKey: "partner") }
    scenario("a lifecycle block", 0) { $0.cylAddLifecycleCallback(for: .didReceiveMemoryWarning) { _, _, _ in runs += 1 } }
    scenario("a custom event block", 0) { $0.cylAddLifecycleCallback(forCustomEvent: "test.counted.happened") { _, _, _ in runs += 1 } }
    scenario("a forward", 0) { $0.cylForwardLifecycleEvents([.didReceiveMemoryWarning], to: partner) }
    scenario("a cancelled dealloc block", 0) { owner in
        let identifier = owner.cylWillDealloc(callback: { _, _, _ in runs += 1 })
        _ = owner.cylCancelDeallocCallback(identifier: identifier)
    }
    scenario("what a dealloc block captured is released", 2) { owner in
        let token = OnDeinit { runs += 1 }
        owner.cylWillDealloc(callback: { _, _, _ in runs += 1; _ = token })
    }
    scenario("the Objective-C selectors with an unretained parameter", 2) { owner in
        CYLAddCountedOwnerObjCBlocks(owner) { runs += 1 }
    }
    var heard: [String] = []
    var alive = ""
    CYLLifecycleLog.isEnabled = true
    CYLLifecycleCenter.addDeallocObserver { description, _ in heard.append(description) }
    scenario("a dealloc observer and the debug log", 1) { owner in
        alive = CYLLifecycleLog.describe(owner)
        owner.cylWillDealloc(callback: { _, _, _ in runs += 1 })
    }
    CYLLifecycleLog.isEnabled = false
    check(heard == [alive], "\(name): the observer hears class name and address", "\(heard), alive \(alive)")
    CYLLifecycleCenter.reset()
    let holder = NSObject()
    scenario("as the value of a weak key", 0) { holder.cylSetWeakObject($0, forKey: "value") }
    check(holder.cylWeakObject(forKey: "value") == nil, "\(name): the weak key is empty after its value is gone")
    print("RESULT: \(failures.isEmpty ? "PASS" : "FAIL") \(passes) passed, \(failures.count) failed \(failures)")
    fflush(stdout)
    exit(failures.isEmpty ? 0 : 1)
}

/// iOS 27 requires the scene life cycle.
@objc(CYLTestSceneDelegate)
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        self.window = window
        if CommandLine.arguments.contains("-exchangeFirst") {
            UIViewController.cylTestInstallExchange()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let arguments = CommandLine.arguments
            if let flag = arguments.firstIndex(of: "-beforeHooks"), flag + 1 < arguments.count {
                runHookInstallCheck(arguments[flag + 1], window: window)
            } else if let flag = arguments.firstIndex(of: "-countedOwner"), flag + 1 < arguments.count {
                runCountedOwnerCheck(arguments[flag + 1])
            } else {
                runTests(window: window)
            }
        }
    }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
