//
//  CYLJSBridgeEngine.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/19.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import WebKit

private let cylJSBridgeMessageName = "CYLJSBridgeMessage"

public typealias CYLJSBridgeReadyCallback = (CYLJSBridgeEngine) -> Void

/**
 [EN] The JSBridge engine: manages the web view bridge, module registration, the JSBridge configuration and event
 dispatch in one place.
 [CN] JSBridge 引擎，统一管理 webView 桥接，模块注册，JSBridge 配置和分发事件
 */
@objc(CYLJSBridgeEngine)
public class CYLJSBridgeEngine: NSObject, WKScriptMessageHandler {

    /// [EN] The key under which a module finds the address of the iframe that called it (absent for the main frame).
    /// [CN] 模块据此 key 取得调用它的 iframe 的地址（主 frame 没有该项）。
    @objc public static let frameURLKey = "cylFrameURL"

    // [EN] The web view that belongs to the bridge.
    // [CN] 与桥接器对应的 webView
    @objc public private(set) weak var webView: WKWebView?
    // [EN] The module register.
    // [CN] 模块注册者
    @objc public private(set) lazy var moduleRegister = CYLJSBridgeModuleRegister(engine: self)
    // [EN] The message dispatcher.
    // [CN] 消息分发者
    private lazy var dispatcher = CYLJSBridgeMessageDispatcher(engine: self)
    // [EN] The jsbridge configuration.
    // [CN] jsbridge 配置
    @objc public private(set) lazy var config = CYLJSBridgeConfig(engine: self)
    // [EN] Whether the jsbridge is ready.
    // [CN] jsbridge 是否已经 ready
    @objc public var bridgeReady: Bool {
        @objc(isBridgeReady) get {
            return storedBridgeReady
        }
        set {
            storedBridgeReady = newValue
        }
    }
    private var storedBridgeReady = false
    // [EN] The jsbridge ready callback.
    // [CN] jsbridge ready callback
    @objc public var bridgeReadyCallback: CYLJSBridgeReadyCallback?

    /// [EN] The pages that may use the bridge, as origin rules: "*" (the default, every frame of every page, as before),
    ///      "https://example.com", "https://*.example.com", or a scheme alone ("https://"). A message or sync call from a
    ///      frame outside them is dropped (a sync call is answered with nil). The same rules as `allowedOriginRules` of the
    ///      Android library, so the platforms match. An app that shows pages it does not own should name its origins.
    /// [CN] 可以使用桥的页面，以来源规则表示："*"（默认，所有页面的所有 frame，与之前一致）、"https://example.com"、
    ///      "https://*.example.com"，或只有协议（"https://"）。规则之外的 frame 发来的消息会被丢弃（同步调用应答 nil）。
    ///      与 Android 库的 `allowedOriginRules` 规则相同，各平台一致。展示非自有页面的 App 应指定来源。
    @objc public var allowedOriginRules: [String] = ["*"]

    /// [EN] Whether a frame may use the bridge (`allowedOriginRules`). A call without frame information is allowed only
    ///      when the rules hold "*".
    /// [CN] frame 是否可以使用桥（`allowedOriginRules`）。没有 frame 信息的调用仅在规则含 "*" 时允许。
    @objc(isFrameAllowed:)
    public func isFrameAllowed(_ frame: WKFrameInfo?) -> Bool {
        if allowedOriginRules.contains("*") {
            return true
        }
        guard let origin = frame?.securityOrigin else {
            return false
        }
        return CYLJSBridgeOriginRules.matches(allowedOriginRules, scheme: origin.protocol, host: origin.host, port: origin.port)
    }

    deinit {
        #if DEBUG
        NSLog("CYLJSBridgeEngine dealloc")
        #endif

        // [EN] Only while no other engine has taken over the web view: the handler has one name, and removing it by name
        //      would silence the bridge of a newer engine (a second `bridge(for:)`, or a pool web view bridged again).
        //      A weak reference to this object is already nil here, so a nil `cylEngine` means nobody took over.
        // [CN] 仅在没有其他 engine 接管该 webView 时移除：handler 只有一个名字，按名字移除会让较新 engine 的桥失声
        //      （第二次 `bridge(for:)`，或再次被桥接的复用池 webView）。指向本对象的弱引用此时已为 nil，
        //      所以 `cylEngine` 为 nil 表示没有其他 engine。
        // [EN] The last reference can be dropped on a module queue (a block that captured the engine); WebKit objects
        //      are for the main thread, so the removal goes there.
        // [CN] 最后一个引用可能在模块队列上释放（捕获了 engine 的 block）；WebKit 对象只能在主线程使用，因此移除操作切到主线程。
        let webView = self.webView
        let remove = {
            if webView?.cylEngine == nil {
                webView?.configuration.userContentController.removeScriptMessageHandler(forName: cylJSBridgeMessageName)
            }
        }
        if Thread.isMainThread {
            remove()
        } else {
            DispatchQueue.main.async(execute: remove)
        }
    }

    /**
     [EN] Creates a bridge for the web view.
     [CN] 为 webView 创建一个桥接

     - Parameter webView: webView
     - Returns: [EN] a bridge instance [CN] 返回一个桥接实例
     */
    @objc(bridgeForWebView:)
    public class func bridge(for webView: WKWebView) -> CYLJSBridgeEngine {
        // [EN] A second bridge on the same web view would inject the script again (XHR, fetch and document.cookie hooked
        //      twice): the engine that is already there is returned.
        // [CN] 在同一个 webView 上再桥接一次会重复注入脚本（XHR、fetch、document.cookie 被 hook 两次）：返回已有的 engine。
        if let existing = webView.cylEngine {
            return existing
        }
        let bridge = self.init(webView: webView)
        webView.cylEngine = bridge
        return bridge
    }

    /**
     [EN] Dispatches an event to H5.
     [CN] 分发一个事件到 H5

     - Parameter eventName: [EN] the event name [CN] 事件名称
     - Parameter data: [EN] the data [CN] 数据
     */
    @objc(dispatchEvent:data:)
    public func dispatchEvent(_ eventName: String, data: [String: Any]?) {
        dispatcher.dispatchEventMessage(eventName, data: data)
    }

    /**
     [EN] Dispatches a call. The call can come from H5 or from the native side.

     Discussion:
     If you use your own WKWebView instead of CYLWebView and still want to handle synchronous JSBridge calls, handle
     them as below.

     func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
         // [EN] Handle the synchronous call coming from CYLJSBridge
         // [CN] 处理来自 CYLJSBridge 的同步调用
         if webView.cylHandleSyncCall(withPrompt: prompt, defaultText: defaultText, initiatedBy: frame, completionHandler: completionHandler) {
             return
         }
     }

     [CN] 分发一个调用。这个分发可以是来自 H5，也可以是来自 Native。

     讨论：
     如果使用的不是 CYLWebView 而且自定义的 WKWebView，而又想要处理同步 JSBridge 调用，可以按上面方式来处理 JSBridge 同步调用。

     - Parameter module: [EN] the module name [CN] 模块名
     - Parameter method: [EN] the method name [CN] 方法名
     - Parameter data: [EN] the data [CN] 数据
     - Parameter callback: [EN] the callback [CN] 回调
     */
    @objc(dispatchCall:method:data:callback:)
    public func dispatchCall(_ module: String?, method: String?, data: [String: Any]?, callback: (([String: Any]?) -> Void)?) {
        let message = CYLJSBridgeMessage()
        message.module = module
        message.method = method
        message.data = data
        message.callback = callback

        dispatcher.dispatchCallbackMessage(message)
    }

    required init(webView: WKWebView) {
        self.webView = webView
        super.init()
        commonInit()
        setup()
    }

    private func commonInit() {
        _ = moduleRegister
        _ = dispatcher
        // [EN] Records the outside configuration.
        // [CN] 用于记录外部配置
        _ = config
    }

    // MARK: - [EN] setup [CN] 安装

    private func setup() {
        setupJSBridge()
        setupDefaultModuleRegister()
    }

    private func setupJSBridge() {
        // [EN] Objective-C created a `WKUserContentController` here when the configuration had none; in Swift
        //      `userContentController` is never nil, so there is nothing to create.
        // [CN] Objective-C 在 configuration 没有 `WKUserContentController` 时会在此创建；Swift 中
        //      `userContentController` 不会为 nil，无需创建。
        guard let userContentController = webView?.configuration.userContentController else {
            return
        }

        let bridgeJSName = "CYLJSBridgeAJAXHook"

        var bridgeJSString = ""
        if let url = Bundle.module.url(forResource: bridgeJSName, withExtension: "js"),
           let string = try? String(contentsOf: url, encoding: .utf8) {
            bridgeJSString = string
        } else {
            // [EN] Without the script there is no bridge and nothing else to do: say so (the resource list of Package.swift
            //      and the file names drifted apart).
            // [CN] 没有脚本就没有桥，也无法继续：明确报错（Package.swift 的资源列表与文件名不一致）。
            NSLog("CYLJSBridge Error: the script %@.js is not in the package resources", bridgeJSName)
            assertionFailure("CYLJSBridge: \(bridgeJSName).js is missing from the package resources")
        }
        let userScript = WKUserScript(source: bridgeJSString, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        userContentController.removeScriptMessageHandler(forName: cylJSBridgeMessageName)
        userContentController.addUserScript(userScript)
        // [EN] Prevents a memory leak.
        // [CN] 防止内存泄露
        userContentController.add(CYLJSBridgeWeakScriptMessageDelegate(delegate: self), name: cylJSBridgeMessageName)
    }

    private func setupDefaultModuleRegister() {
        moduleRegister.registerModuleClass(CYLJSBridgeModuleXMLHttpRequestDispatcher.self)
        moduleRegister.registerModuleClass(CYLJSBridgeModuleCookie.self)
    }

    // MARK: - WKScriptMessageHandler

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == cylJSBridgeMessageName {
            guard isFrameAllowed(message.frameInfo) else {
                NSLog("CYLJSBridge Warning: a message from a frame outside allowedOriginRules was dropped")
                return
            }
            var messageJson = message.body as? [String: Any] ?? [:]
            // [EN] The address of the frame that sent the message, from WebKit (a page cannot set it): the cookie
            //      module needs it for a cookie set inside an iframe.
            // [CN] 发送消息的 frame 的地址，来自 WebKit（页面无法伪造）：cookie 模块需要它来处理 iframe 内设置的 cookie。
            if var data = messageJson["data"] as? [String: Any] {
                data[CYLJSBridgeEngine.frameURLKey] = message.frameInfo.isMainFrame ? nil : message.frameInfo.request.url?.absoluteString
                messageJson["data"] = data
            }
            let messageInstance = dispatcher.convertMessage(fromMessageJson: messageJson)
            dispatcher.dispatchPageMessage(messageInstance)
        }
    }
}
