//
//  CYLJSBridgeJSExecutor.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/23.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import WebKit

@objc(CYLJSBridgeJSExecutor)
public class CYLJSBridgeJSExecutor: NSObject {

    @objc(evaluateJavaScript:inWebView:completionHandler:)
    public class func evaluateJavaScript(_ javaScriptString: String, in webView: WKWebView?, completionHandler: ((Any?, Error?) -> Void)?) {
        let evaluate = { [weak webView] in
            // [EN] A nil web view is a no-op, as messaging nil was in Objective-C (the completion handler is not called).
            // [CN] webView 为 nil 时不做任何事，与 Objective-C 中向 nil 发消息一致（不会调用 completionHandler）。
            webView?.evaluateJavaScript(javaScriptString) { [weak webView] result, error in
                let strongWebView = webView
                _ = strongWebView?.title
                completionHandler?(result, error)
            }
        }
        // [EN] `main.async`, not `main.sync`: a dispatcher queue that blocks the main thread (or the main thread waiting for
        //      that queue) would deadlock. The calls keep their order.
        // [CN] 用 `main.async` 而不是 `main.sync`：阻塞主线程的 dispatcher 队列（或主线程等待该队列）会死锁。调用顺序保持不变。
        if Thread.current.isMainThread {
            evaluate()
        } else {
            DispatchQueue.main.async { evaluate() }
        }
    }

    @objc(evaluateJavaScriptFunction:withJson:inWebView:completionHandler:)
    public class func evaluateJavaScriptFunction(_ function: String, withJson json: [String: Any]?, in webView: WKWebView?, completionHandler: ((Any?, Error?) -> Void)?) {
        let messageString = jsSerialize(withJson: json)
        let jsString = "\(function)('\(messageString)')"
        evaluateJavaScript(jsString, in: webView, completionHandler: completionHandler)
    }

    @objc(evaluateJavaScriptFunction:withString:inWebView:completionHandler:)
    public class func evaluateJavaScriptFunction(_ function: String, with string: String, in webView: WKWebView?, completionHandler: ((Any?, Error?) -> Void)?) {
        let jsString = "\(function)('\(escapeForSingleQuotedLiteral(string))')"
        evaluateJavaScript(jsString, in: webView, completionHandler: completionHandler)
    }

    @objc(evaluateJavaScriptFunction:withNumber:inWebView:completionHandler:)
    public class func evaluateJavaScriptFunction(_ function: String, with number: NSNumber, in webView: WKWebView?, completionHandler: ((Any?, Error?) -> Void)?) {
        let jsString = "\(function)(\(number.description))"
        evaluateJavaScript(jsString, in: webView, completionHandler: completionHandler)
    }

    // MARK: - util

    // [EN] Serializes into a string that JS can execute.
    // [CN] 序列化成 JS 可以执行的字符串
    @objc(jsSerializeWithJson:)
    public class func jsSerialize(withJson json: [String: Any]?) -> String {
        return escapeForSingleQuotedLiteral(serialize(withJson: json ?? [:], pretty: false))
    }

    /// [EN] Escapes text for a single-quoted JavaScript string literal: a quote, a backslash or a line break would end the
    ///      literal or inject script.
    /// [CN] 把文本转义为单引号 JavaScript 字符串字面量：引号、反斜杠或换行会提前结束字面量或注入脚本。
    class func escapeForSingleQuotedLiteral(_ text: String) -> String {
        var messageJSON = text
        messageJSON = messageJSON.replacingOccurrences(of: "\\", with: "\\\\")
        messageJSON = messageJSON.replacingOccurrences(of: "\"", with: "\\\"")
        messageJSON = messageJSON.replacingOccurrences(of: "'", with: "\\'")
        messageJSON = messageJSON.replacingOccurrences(of: "\n", with: "\\n")
        messageJSON = messageJSON.replacingOccurrences(of: "\r", with: "\\r")
        messageJSON = messageJSON.replacingOccurrences(of: "\u{000C}", with: "\\f")
        messageJSON = messageJSON.replacingOccurrences(of: "\u{2028}", with: "\\u2028")
        messageJSON = messageJSON.replacingOccurrences(of: "\u{2029}", with: "\\u2029")

        return messageJSON
    }

    @objc(serializeWithJson:pretty:)
    public class func serialize(withJson json: [String: Any]?, pretty: Bool) -> String {
        return serialize(withJsonObject: json, pretty: pretty)
    }

    // [EN] The Objective-C method took any `id` in practice (CYLJSBridgeLogger passes non-dictionary data); this is the
    //      untyped body shared by `serialize(withJson:pretty:)` and the logger.
    // [CN] Objective-C 方法实际上可接收任意 `id`（CYLJSBridgeLogger 会传入非字典数据）；这是
    //      `serialize(withJson:pretty:)` 与日志共用的无类型实现。
    class func serialize(withJsonObject json: Any?, pretty: Bool) -> String {
        var str: String?
        do {
            let data = try JSONSerialization.data(withJSONObject: json ?? [String: Any](), options: pretty ? [.prettyPrinted] : [])
            str = String(data: data, encoding: .utf8)
        } catch {
            #if DEBUG
            NSLog("CYLJSBridge Error: format json error %@", error.localizedDescription)
            #endif
        }

        return str ?? ""
    }
}
