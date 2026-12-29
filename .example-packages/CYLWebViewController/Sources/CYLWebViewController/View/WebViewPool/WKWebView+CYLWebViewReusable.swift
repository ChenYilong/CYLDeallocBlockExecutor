//
//  WKWebView+CYLWebViewReusable.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/8/16.
//  Copyright © 2019 karosli. All rights reserved.
//

import ObjectiveC
import WebKit

@objc public protocol CYLWebViewReusableProtocol: NSObjectProtocol {

    /// [EN] About to leave the reuse pool.
    /// [CN] 即将离开回收池
    @objc optional func componentViewWillLeavePool()

    /// [EN] About to enter the reuse pool.
    /// [CN] 即将进入回收池
    @objc optional func componentViewWillEnterPool()
}

private final class CYLWebViewWeakWrapper: NSObject {
    weak var weakObj: NSObject?
}

private var cylHolderObjectKey: UInt8 = 0
private var cylReusedTimesKey: UInt8 = 0
private var cylInvalidKey: UInt8 = 0
private var cylNeedsClearBackForwardListOnCommitKey: UInt8 = 0

extension WKWebView: CYLWebViewReusableProtocol {

    // MARK: -

    /// [EN] The holder of the web view, held weakly; the pool takes the web view back once the holder is gone.
    /// [CN] webView 的持有者，弱引用；持有者释放后复用池会自动回收该 webView。
    @objc(cyl_holderObject)
    public var cylHolderObject: NSObject? {
        get {
            let wrapObj = objc_getAssociatedObject(self, &cylHolderObjectKey) as? CYLWebViewWeakWrapper
            return wrapObj?.weakObj
        }
        set {
            if let wrapObj = objc_getAssociatedObject(self, &cylHolderObjectKey) as? CYLWebViewWeakWrapper {
                wrapObj.weakObj = newValue
            } else {
                let wrapObj = CYLWebViewWeakWrapper()
                wrapObj.weakObj = newValue
                objc_setAssociatedObject(self, &cylHolderObjectKey, wrapObj, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
        }
    }

    @objc(cyl_reusedTimes)
    public var cylReusedTimes: Int {
        get {
            return (objc_getAssociatedObject(self, &cylReusedTimesKey) as? NSNumber)?.intValue ?? 0
        }
        set {
            objc_setAssociatedObject(self, &cylReusedTimesKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    @objc(cyl_invalid)
    public var cylInvalid: Bool {
        get {
            return (objc_getAssociatedObject(self, &cylInvalidKey) as? NSNumber)?.boolValue ?? false
        }
        set {
            objc_setAssociatedObject(self, &cylInvalidKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    // MARK: -

    /// [EN] true after the web view left the pool, until its first navigation commits; the placeholder page it showed in
    /// [EN] the pool is then removed from the back list (FIX: issue #78).
    /// [CN] 离开复用池后为 true，直到首个导航提交；届时把复用池里的占位页从返回列表移除（FIX: issue #78）。
    @objc(cyl_needsClearBackForwardListOnCommit)
    public var cylNeedsClearBackForwardListOnCommit: Bool {
        get {
            return (objc_getAssociatedObject(self, &cylNeedsClearBackForwardListOnCommitKey) as? NSNumber)?.boolValue ?? false
        }
        set {
            objc_setAssociatedObject(self, &cylNeedsClearBackForwardListOnCommitKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    /// [EN] About to leave the reuse pool. An override must call super (`objc_requires_super` in the Objective-C
    /// [EN] header; Swift has no such attribute).
    /// [CN] 即将离开回收池。重写时必须调用 super（Objective-C 头文件中为 `objc_requires_super`；Swift 没有对应的属性）。
    @objc open func componentViewWillLeavePool() {
        cylReusedTimes += 1
        cylClearBackForwardList()
        // FIX: issue #78
        // [EN] The current item is still the pool's placeholder page; clear again after the first new page commits,
        // [EN] or goBack returns to a blank page.
        // [CN] 当前项仍是复用池的占位页，首个新页面提交后再清一次，否则 goBack 会回到空白页。
        cylNeedsClearBackForwardListOnCommit = true
    }

    /// [EN] About to enter the reuse pool. An override must call super (`objc_requires_super` in the Objective-C
    /// [EN] header; Swift has no such attribute).
    /// [CN] 即将进入回收池。重写时必须调用 super（Objective-C 头文件中为 `objc_requires_super`；Swift 没有对应的属性）。
    @objc open func componentViewWillEnterPool() {
        cylHolderObject = nil
        cylEngine = nil
        scrollView.delegate = nil
        scrollView.isScrollEnabled = true
        stopLoading()
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        evaluateJavaScript("window.sessionStorage.clear();", completionHandler: nil)
        configuration.userContentController.removeAllUserScripts()
        let reuseLoadUrl = CYLWebViewPool.sharedInstance().webViewReuseLoadUrlStr
        // [EN] `URL(string: "")` is nil in Swift while `[NSURL URLWithString:@""]` is an empty URL; go through NSURL so
        //      the empty placeholder request is still loaded.
        // [CN] Swift 的 `URL(string: "")` 为 nil，而 `[NSURL URLWithString:@""]` 是一个空 URL；这里经由 NSURL，
        //      保证仍然加载空的占位请求。
        let emptyURL = NSURL(string: "") as URL?
        let reuseURL = reuseLoadUrl.isEmpty ? emptyURL : (URL(string: reuseLoadUrl) ?? emptyURL)
        if let reuseURL = reuseURL {
            load(URLRequest(url: reuseURL))
        }
    }

    // MARK: - clear backForwardList

    /// [EN] Whether the library may call WebKit selectors that are not public (`_removeAllItems` and `_clear` of the
    /// [EN] back list, `_userAgent` of the web view). Default false. While it is false the pool does not hand out a
    /// [EN] web view that has shown a page (its back list cannot be emptied with public API): it only keeps the web
    /// [EN] views it made ahead, and `cylConfigCustomUA` reads the user agent with JavaScript.
    /// [CN] 是否允许本库调用 WebKit 的非公开 selector（返回列表的 `_removeAllItems` 与 `_clear`、WebView 的 `_userAgent`）。
    /// [CN] 默认 false。为 false 时，复用池不会再次发放展示过页面的 WebView（公开 API 无法清空其返回列表），
    /// [CN] 只保留提前创建的 WebView；`cylConfigCustomUA` 改用 JavaScript 读取 user agent。
    @objc(cyl_allowsPrivateWebKitAPI)
    public static var cylAllowsPrivateWebKitAPI: Bool = false

    /// [EN] Whether the pool may hand this web view out again: always with the private API allowed, otherwise only
    /// [EN] while it has never shown a page.
    /// [CN] 复用池能否再次发放该 WebView：允许私有 API 时始终可以，否则仅当它从未展示过页面。
    @objc(cyl_canBeReused)
    public var cylCanBeReused: Bool {
        if cylInvalid {
            return false
        }
        return WKWebView.cylAllowsPrivateWebKitAPI || backForwardList.currentItem == nil
    }

    @objc(cyl_clearBackForwardList)
    public func cylClearBackForwardList() {
        // [EN] Private WebKit API, only behind `cylAllowsPrivateWebKitAPI` (see docs/FAQ.md). If a later WebKit
        //      renames it, the call is skipped and the back list keeps the placeholder page again (issue #78).
        // [CN] WebKit 私有 API，仅在 `cylAllowsPrivateWebKitAPI` 开启时调用（见 docs/FAQ.md）。如果之后的 WebKit 改名，
        //      此调用会被跳过，返回列表会重新保留占位页（issue #78）。
        guard WKWebView.cylAllowsPrivateWebKitAPI else {
            return
        }
        let sel = NSSelectorFromString("_removeAllItems")
        if backForwardList.responds(to: sel) {
            _ = backForwardList.perform(sel)
        }
    }

    /// [EN] Removes every item of the back list except the page shown now. Used when the first page after the pool
    /// [EN] commits: `_removeAllItems` there also removed the new page, so the page opened after it had no way back.
    /// [EN] Does nothing unless `cylAllowsPrivateWebKitAPI` is on.
    /// [CN] 移除返回列表中除当前页面以外的所有项。用于离开复用池后首个页面提交时：此时用 `_removeAllItems`
    /// [CN] 会把新页面也移除，之后打开的页面无法返回到它。`cylAllowsPrivateWebKitAPI` 未开启时不做任何事。
    @objc(cyl_clearBackForwardListKeepingCurrentItem)
    public func cylClearBackForwardListKeepingCurrentItem() {
        guard WKWebView.cylAllowsPrivateWebKitAPI else {
            return
        }
        // [EN] Private WebKit API (`_clear` keeps the current item). Without it the old call is used.
        // [CN] WebKit 私有 API（`_clear` 保留当前项）。不存在时使用原来的调用。
        let sel = NSSelectorFromString("_clear")
        if backForwardList.responds(to: sel) {
            _ = backForwardList.perform(sel)
        } else {
            cylClearBackForwardList()
        }
    }
}
