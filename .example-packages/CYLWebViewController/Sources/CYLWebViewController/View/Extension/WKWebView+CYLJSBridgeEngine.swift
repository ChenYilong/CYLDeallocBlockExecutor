//
//  WKWebView+CYLJSBridgeEngine.swift
//  CYLJSBridge
//
//  Created by karos li on 2020/11/20.
//  Copyright © 2020 karosli. All rights reserved.
//

import ObjectiveC
import WebKit

private var cylEngineKey: UInt8 = 0

/// [EN] Holds the completion handler of a prompt and answers it exactly once, on the main thread; when the reply is
///      released without an answer it answers nil.
/// [CN] 持有 prompt 的 completion handler，并保证只应答一次、在主线程应答；reply 未应答就被释放时应答 nil。
private final class CYLJSBridgeSyncReply {
    private let lock = NSLock()
    private var handler: (@MainActor (String?) -> Void)?

    init(_ handler: (@MainActor (String?) -> Void)?) {
        self.handler = handler
    }

    func answer(_ value: String?) {
        lock.lock()
        let pending = handler
        handler = nil
        lock.unlock()
        guard let pending = pending else {
            return
        }
        Task { @MainActor in
            pending(value)
        }
    }

    deinit {
        answer(nil)
    }
}

/// [EN] Lets a WKWebView reach its engine to dispatch sync calls.
/// [CN] 方便 WKWebView 获取 engine 做同步请求派发
extension WKWebView {

    /// [EN] Assigned by CYLJSBridgeEngine when it is installed. Held weakly (through CYLJSBridgeWeakProxy).
    /// [CN] CYLJSBridgeEngine 在安装的时候，会赋值。弱引用（通过 CYLJSBridgeWeakProxy）。
    @objc(cyl_engine)
    public var cylEngine: CYLJSBridgeEngine? {
        get {
            let proxy = objc_getAssociatedObject(self, &cylEngineKey) as? CYLJSBridgeWeakProxy
            return proxy?.target as? CYLJSBridgeEngine
        }
        set {
            let proxy = CYLJSBridgeWeakProxy(target: newValue)
            objc_setAssociatedObject(self, &cylEngineKey, proxy, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    // MARK: - [EN] Handle the sync JS call made through prompt [CN] 处理 prompt 同步 JS 调用

    /// [EN] Handles a sync call. Returns true when the prompt is a CYLJSBridge sync call (the completion handler is
    /// [EN] then owned by this method); false when the caller has to handle the prompt itself.
    /// [EN] The handler is typed `@MainActor` so the `completionHandler` WebKit passes to
    /// [EN] `webView(_:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:completionHandler:)` can be
    /// [EN] handed over as is.
    /// [CN] 处理同步调用。prompt 是 CYLJSBridge 的同步调用时返回 true（completion handler 由本方法负责调用）；
    /// [CN] 返回 false 时由调用方自行处理该 prompt。
    /// [CN] handler 的类型带 `@MainActor`，这样 WebKit 传给
    /// [CN] `webView(_:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:completionHandler:)` 的
    /// [CN] `completionHandler` 可以原样传入。
    @objc(cyl_handleSyncCallWithPrompt:defaultText:completionHandler:)
    public func cylHandleSyncCall(withPrompt prompt: String?, defaultText: String?, completionHandler: (@MainActor (String?) -> Void)?) -> Bool {
        return cylHandleSyncCall(withPrompt: prompt, defaultText: defaultText, initiatedBy: nil, completionHandler: completionHandler)
    }

    /// [EN] The same, with the frame that called `prompt()`: a frame outside `CYLJSBridgeEngine.allowedOriginRules` gets nil
    ///      and runs no module. Pass the `initiatedByFrame` of the prompt delegate method.
    /// [CN] 同上，并带有调用 `prompt()` 的 frame：`CYLJSBridgeEngine.allowedOriginRules` 之外的 frame 得到 nil，不会执行任何模块。
    ///      请传入 prompt 代理方法的 `initiatedByFrame`。
    @objc(cyl_handleSyncCallWithPrompt:defaultText:initiatedByFrame:completionHandler:)
    public func cylHandleSyncCall(withPrompt prompt: String?, defaultText: String?, initiatedBy frame: WKFrameInfo?, completionHandler: (@MainActor (String?) -> Void)?) -> Bool {
        if prompt != "CYLJSBridge" {
            return false
        }

        // [EN] WebKit raises when its completion handler is released without a call. Whatever the dispatcher or a module
        //      does with the callback (a module that never answers, an unknown module, a released engine), the reply
        //      answers nil when it is released, and answers once only, on the main thread.
        // [CN] completion handler 未被调用就释放时 WebKit 会抛异常。无论 dispatcher 或模块如何处理回调（模块不应答、
        //      未知模块、engine 已释放），reply 在释放时都会应答 nil，且只应答一次，并在主线程。
        let reply = CYLJSBridgeSyncReply(completionHandler)

        guard let defaultText = defaultText, let engine = cylEngine else {
            reply.answer(nil)
            return true
        }

        // [EN] A call without a frame (the overload without `initiatedBy`) passes only when the rules hold "*", as
        //      `isFrameAllowed` documents; skipping the check for a nil frame let it bypass narrowed rules.
        // [CN] 没有 frame 的调用（不带 `initiatedBy` 的重载）只有在规则含 "*" 时才放行，与 `isFrameAllowed` 的说明一致；
        //      frame 为 nil 时跳过检查会绕过收窄后的规则。
        if !engine.isFrameAllowed(frame) {
            NSLog("CYLJSBridge Warning: a sync call from a frame outside allowedOriginRules was refused")
            reply.answer(nil)
            return true
        }

        let jsonData = defaultText.data(using: .utf8) ?? Data()
        guard let body = (try? JSONSerialization.jsonObject(with: jsonData, options: [])) as? [String: Any] else {
            reply.answer(nil)
            return true
        }

        let module = body["module"] as? String
        let method = body["method"] as? String
        let data = body["data"] as? [String: Any]
        engine.dispatchCall(module, method: method, data: data, callback: { responseData in
            guard let responseData = responseData, !responseData.isEmpty,
                  let jsonData = try? JSONSerialization.data(withJSONObject: responseData, options: []) else {
                reply.answer(nil)
                return
            }
            reply.answer(String(data: jsonData, encoding: .utf8))
        })

        return true
    }
}
