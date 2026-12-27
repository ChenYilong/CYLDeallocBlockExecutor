//
//  CYLWebViewPool.swift
//  CYLJSBridge
//
//  [EN] Based on HybridPageKit.
//  [CN] 参考的是 HybridPageKit
//
//  Created by karos li on 2019/8/16.
//  Copyright © 2019 karosli. All rights reserved.
//

import UIKit
import WebKit

@objc(CYLWebViewPool)
public class CYLWebViewPool: NSObject {

    private static let singleton = CYLWebViewPool()

    @objc(sharedInstance)
    public class func sharedInstance() -> CYLWebViewPool {
        return singleton
    }

    /// [EN] The maximum number of cached web views. Default 5.
    /// [CN] webView最大缓存数量，默认为5个
    @objc public var webViewMaxReuseCount: Int = 5

    /// [EN] The URL a web view loads before it enters the reuse pool; refreshes the web view and guards against a
    /// [EN] broken page. Default empty.
    /// [CN] webview进入回收复用池前加载的url，用于刷新webview和容错，默认为空
    @objc public var webViewReuseLoadUrlStr: String = ""

    /// [EN] How many times a web view may be reused. Default: no limit.
    /// [CN] webview最大重用次数，默认为最大无限制
    @objc public var webViewMaxReuseTimes: Int = .max

    private let lock = DispatchSemaphore(value: 1)
    private var dequeueWebViews: [String: NSMutableSet] = [:]
    private var enqueueWebViews: [String: NSMutableSet] = [:]
    private var makeWebViewConfigurationBlock: ((WKWebViewConfiguration) -> Void)?

    @objc public override init() {
        super.init()
        // [EN] Clear everything on a memory warning.
        // [CN] memory warning 时清理全部
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(clearAllReusableWebViews as () -> Void),
                                               name: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        dequeueWebViews.removeAll()
        enqueueWebViews.removeAll()
    }

    // MARK: - public method

    /// [EN] Returns a reusable web view.
    /// [CN] 获得一个可复用的webview
    ///
    /// - Parameters:
    ///   - webViewClass: [EN] the custom class of the web view [CN] webview的自定义class
    ///   - webViewHolder: [EN] the holder of the web view, used to take the web view back automatically
    ///     [CN] webview的持有者，用于自动回收webview
    @objc(dequeueWebViewWithClass:webViewHolder:)
    public func dequeueWebView(with webViewClass: AnyClass, webViewHolder: NSObject?) -> WKWebView? {
        if !(webViewClass is WKWebView.Type) {
#if DEBUG
            NSLog("CYLWebViewPool dequeue with invalid class:%@", NSStringFromClass(webViewClass))
#endif
            return nil
        }

        //auto recycle
        tryCompactWeakHolderOfWebView()

        let dequeueWebView = getWebView(with: webViewClass)
        dequeueWebView?.cylHolderObject = webViewHolder
        return dequeueWebView
    }

    /// [EN] Builds the web view configuration: the default configuration of every reusable web view.
    /// [CN] 构建 webView configuration，作为所有复用 webView 提供预先的默认 configuration
    ///
    /// - Parameter block: [EN] the builder block [CN] 构建 block
    @objc(makeWebViewConfiguration:)
    public func makeWebViewConfiguration(_ block: ((WKWebViewConfiguration) -> Void)?) {
        makeWebViewConfigurationBlock = block
    }

    /// [EN] Creates a web view and puts it into the reuse pool.
    /// [CN] 创建一个 webview，并且将它放入到回收池中
    @objc(enqueueWebViewWithClass:)
    public func enqueueWebView(with webViewClass: AnyClass) {
        if !(webViewClass is WKWebView.Type) {
#if DEBUG
            NSLog("CYLWebViewPool enqueue with invalid class:%@", NSStringFromClass(webViewClass))
#endif
        }

        lock.wait()
        let webViewClassString = NSStringFromClass(webViewClass)

        // [EN] `generateInstance` returns nil for a class that is not a WKWebView (the Objective-C code sent
        //      `initWithFrame:configuration:` to it and crashed); nothing is added then.
        // [CN] 对于不是 WKWebView 的 class，`generateInstance` 返回 nil（Objective-C 代码向它发送
        //      `initWithFrame:configuration:` 并崩溃）；此时不添加任何对象。
        if let viewSet = enqueueWebViews[webViewClassString] {
            if viewSet.count < CYLWebViewPool.sharedInstance().webViewMaxReuseCount {
                if let webView = generateInstance(withWebViewClass: webViewClass) {
                    viewSet.add(webView)
                }
            } else {
            }
        } else {
            let viewSet = NSMutableSet()
            if let webView = generateInstance(withWebViewClass: webViewClass) {
                viewSet.add(webView)
            }
            enqueueWebViews[webViewClassString] = viewSet
        }
        lock.signal()
    }

    /// [EN] Takes a reusable WKWebView back.
    /// [CN] 回收可复用的WKWebView
    ///
    /// - Parameter webView: [EN] the reusable web view [CN] 可复用的webView
    @objc(enqueueWebView:)
    public func enqueueWebView(_ webView: WKWebView?) {
        guard let webView = webView else {
#if DEBUG
            NSLog("CYLWebViewPool enqueue with invalid view:%@", "(null)")
#endif
            return
        }
        webView.removeFromSuperview()
        // [EN] Not reused: used too often, marked invalid (its web content process ended), or it has shown a page and
        //      the private API that empties its back list is not allowed (`cylAllowsPrivateWebKitAPI`).
        // [CN] 不再复用：复用次数已到上限、被标记为无效（WebContent 进程已结束），或它展示过页面而清空返回列表所需的
        //      私有 API 未被允许（`cylAllowsPrivateWebKitAPI`）。
        if webView.cylReusedTimes >= CYLWebViewPool.sharedInstance().webViewMaxReuseTimes || !webView.cylCanBeReused {
            removeReusableWebView(webView)
        } else {
            recycleWebView(webView)
        }
    }

    /// [EN] Reloads the web views in the reuse pool.
    /// [CN] 重新刷新在回收池中的WebView
    @objc(reloadAllReusableWebViews)
    public func reloadAllReusableWebViews() {
        // [EN] The web views are called after the lock is given back: an override of `componentViewWillEnterPool`
        //      that asks the pool something would otherwise wait for the lock this method holds, for ever (the lock
        //      is a semaphore and the main thread would wait for itself).
        // [CN] 归还锁之后再调用各 WebView：否则重写的 `componentViewWillEnterPool` 一旦访问复用池，就会永远等待本方法
        //      持有的锁（该锁是信号量，主线程会等待自己）。
        lock.wait()
        let waiting = enqueueWebViews.values.flatMap { $0.allObjects }
        lock.signal()
        for case let webView as WKWebView in waiting {
            webView.componentViewWillEnterPool()
        }
    }

    @objc(clearAllReusableWebViews)
    public func clearAllReusableWebViews() {
        //auto recycle
        tryCompactWeakHolderOfWebView()

        lock.wait()
        enqueueWebViews.removeAll()
        lock.signal()
    }

    /// [EN] Takes a WKWebView back, destroys it and removes it from the reuse pool.
    /// [CN] 回收并销毁WKWebView，并且将之从回收池里删除
    ///
    /// - Parameter webView: [EN] the reusable web view [CN] 可复用的webView
    @objc(removeReusableWebView:)
    public func removeReusableWebView(_ webView: WKWebView?) {
        guard let webView = webView else {
            return
        }

        if webView.responds(to: #selector(WKWebView.componentViewWillEnterPool)) {
            webView.componentViewWillEnterPool()
        }
        lock.wait()

        let webViewClassString = poolKey(of: webView)

        if let viewSet = dequeueWebViews[webViewClassString] {
            viewSet.remove(webView)
        }

        if let viewSet = enqueueWebViews[webViewClassString] {
            viewSet.remove(webView)
        }
        lock.signal()
    }

    /// [EN] Destroys the web views of one class in the reuse pool.
    /// [CN] 销毁在回收池中特定Class的WebView
    ///
    /// - Parameter webViewClass: [EN] the class of the reusable web view [CN] 可复用的webView的类型
    @objc(clearAllReusableWebViewsWithClass:)
    public func clearAllReusableWebViews(with webViewClass: AnyClass) {
        let webViewClassString = NSStringFromClass(webViewClass)

        if webViewClassString.isEmpty {
            return
        }

        lock.wait()
        if enqueueWebViews[webViewClassString] != nil {
            enqueueWebViews.removeValue(forKey: webViewClassString)
        }
        lock.signal()
    }

    /// [EN] Whether the reuse pool holds web views of one class.
    /// [CN] 判断回收池中是否包含特定Class的WebView
    ///
    /// - Parameter webViewClass: [EN] the class of the reusable web view [CN] 可复用的webView的类型
    @objc(containsReusableWebViewWithClass:)
    public func containsReusableWebView(with webViewClass: AnyClass) -> Bool {
        lock.wait()
        let webViewClassString = NSStringFromClass(webViewClass)

        var contains = false
        if dequeueWebViews[webViewClassString] != nil || enqueueWebViews[webViewClassString] != nil {
            contains = true
        }
        lock.signal()

        return contains
    }

    // MARK: - private method

    /// [EN] Whether `webView` waits in the pool (it is not in use). [CN] `webView` 是否在复用池中等待（未被使用）。
    @objc(isWaitingInPool:)
    public func isWaitingInPool(_ webView: WKWebView) -> Bool {
        lock.wait()
        defer { lock.signal() }
        return enqueueWebViews[poolKey(of: webView)]?.contains(webView) ?? false
    }

    /// [EN] How many web views of the class wait in the pool. [CN] 复用池中等待的该类 WebView 数量。
    @objc(waitingWebViewCountWithClass:)
    public func waitingWebViewCount(with webViewClass: AnyClass) -> Int {
        lock.wait()
        defer { lock.signal() }
        return enqueueWebViews[NSStringFromClass(webViewClass)]?.count ?? 0
    }

    private func tryCompactWeakHolderOfWebView() {
        // [EN] Snapshot the sets under the lock (other threads change them under it), then enqueue without it,
        //      because `enqueueWebView` takes the lock itself.
        // [CN] 在锁内拍下集合的快照（其他线程在锁内修改它们），再在锁外回收，因为 `enqueueWebView` 自己会加锁。
        lock.wait()
        let webViewsTmp = dequeueWebViews.values.flatMap { $0.allObjects }
        lock.signal()
        for case let webView as WKWebView in webViewsTmp {
            if webView.cylHolderObject == nil {
                enqueueWebView(webView)
            }
        }
    }

    /// [EN] The pool key of a web view. `type(of:)` returns the KVO subclass (`NSKVONotifying_…`) of an observed web
    ///      view; `classForCoder` returns the class the pool knows, like `[self class]` in Objective-C.
    /// [CN] webView 在池中的 key。被 KVO 观察的 webView，`type(of:)` 返回 KVO 子类（`NSKVONotifying_…`）；
    ///      `classForCoder` 返回池所知道的类，与 Objective-C 的 `[self class]` 相同。
    private func poolKey(of webView: WKWebView) -> String {
        return NSStringFromClass(webView.classForCoder)
    }

    private func recycleWebView(_ webView: WKWebView?) {
        guard let webView = webView else {
            return
        }

        // [EN] Clean up before entering the reuse pool.
        // [CN] 进入回收池前清理
        if webView.responds(to: #selector(WKWebView.componentViewWillEnterPool)) {
            webView.componentViewWillEnterPool()
        }

        lock.wait()
        let webViewClassString = poolKey(of: webView)
        if let viewSet = dequeueWebViews[webViewClassString] {
            viewSet.remove(webView)
        } else {
            // [EN] The lock is released once, at the end of the method (the Objective-C code also released it here,
            //      which let two threads into the pool from then on).
            // [CN] 锁只在方法末尾释放一次（Objective-C 代码在这里也释放了一次，此后两个线程可以同时进入）。
#if DEBUG
            NSLog("CYLWebViewPool recycle invalid view")
#endif
        }

        if let viewSet = enqueueWebViews[webViewClassString] {
            if viewSet.count < CYLWebViewPool.sharedInstance().webViewMaxReuseCount {
                viewSet.add(webView)
            } else {
            }
        } else {
            let viewSet = NSMutableSet()
            viewSet.add(webView)
            enqueueWebViews[webViewClassString] = viewSet
        }

        lock.signal()
    }

    private func getWebView(with webViewClass: AnyClass) -> WKWebView? {
        let webViewClassString = NSStringFromClass(webViewClass)

        if webViewClassString.isEmpty {
            return nil
        }

        var webView: WKWebView?

        lock.wait()

        if let viewSet = enqueueWebViews[webViewClassString] {
            // [EN] A web view whose web content process ended while it waited is not handed out.
            // [CN] 等待期间 WebContent 进程已结束的 WebView 不再发放。
            for case let waiting as WKWebView in viewSet.allObjects where waiting.cylInvalid {
                viewSet.remove(waiting)
            }
            if viewSet.count > 0 {
                webView = viewSet.anyObject() as? WKWebView
                if let webView = webView {
                    if !webView.isMember(of: webViewClass) {
#if DEBUG
                        NSLog("CYLWebViewPool webViewClassString: %@ already has webview of class:%@, params is %@", webViewClassString, NSStringFromClass(type(of: webView)), NSStringFromClass(webViewClass))
#endif
                        // [EN] Release the lock before returning (the Objective-C code kept it, so the next call
                        //      blocked forever).
                        // [CN] 返回前释放锁（Objective-C 代码没有释放，下一次调用会永远阻塞）。
                        lock.signal()
                        return nil
                    }
                    viewSet.remove(webView)
                }
            }
        }

        if webView == nil {
            webView = generateInstance(withWebViewClass: webViewClass)
        }

        if let webView = webView {
            if let viewSet = dequeueWebViews[webViewClassString] {
                viewSet.add(webView)
            } else {
                let viewSet = NSMutableSet()
                viewSet.add(webView)
                dequeueWebViews[webViewClassString] = viewSet
            }
        }
        lock.signal()

        // [EN] Set up before leaving the reuse pool.
        // [CN] 出回收池前初始化
        if let webView = webView, webView.responds(to: #selector(WKWebView.componentViewWillLeavePool)) {
            webView.componentViewWillLeavePool()
        }

        return webView
    }

    private func generateInstance(withWebViewClass webViewClass: AnyClass) -> WKWebView? {
        guard let webViewType = webViewClass as? WKWebView.Type else {
            return nil
        }
        let config = WKWebViewConfiguration()
        CYLOfflinePackage.installRegistered(in: config)
        if let makeWebViewConfigurationBlock = makeWebViewConfigurationBlock {
            makeWebViewConfigurationBlock(config)
        }
        return webViewType.init(frame: .zero, configuration: config)
    }
}
