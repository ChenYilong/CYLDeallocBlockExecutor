//
//  CYLJSBridgeModuleXMLHttpRequestDispatcher.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/21.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import WebKit

/**
 [EN] The ajax module dispatcher: every ajax request is dispatched here.
 [CN] ajax 模块分发者，所有 ajax 请求统一会在这里分发
 */
@objc(CYLJSBridgeModuleXMLHttpRequestDispatcher)
public class CYLJSBridgeModuleXMLHttpRequestDispatcher: NSObject, CYLJSBridgeModule, CYLJSBridgeModuleXMLHttpRequestDelegate {
    private let xhrMap: CYLJSBridgeSafeDictionary
    private let queue: OperationQueue

    /**
     [EN] The module name JavaScript calls.
     [CN] JavaScript 调用的模块名。
     */
    @objc(moduleName)
    public class func moduleName() -> String {
        return "ajax"
    }

    /**
     [EN] One instance serves every call.
     [CN] 单例模块。
     */
    @objc(isSingleton)
    public class func isSingleton() -> Bool {
        return true
    }

    /**
     [EN] The module initializer the register calls.
     [CN] 模块注册者调用的初始化方法。
     */
    @objc(initWithEngine:context:)
    public required init(engine: CYLJSBridgeEngine, context: Any?) {
        xhrMap = CYLJSBridgeSafeDictionary()
        queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        super.init()
    }

    /**
     [EN] The queue the module methods run on.
     [CN] 方法调用所在的 queue。
     */
    @objc(methodInvokeQueue)
    public func methodInvokeQueue() -> OperationQueue? {
        return queue
    }

    @objc(create:params:responseCallback:)
    func create(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let objectId = params?["id"] as? NSNumber
        generateXHR(engine, objectId: objectId, responseCallback: responseCallback)
    }

    @objc(open:params:responseCallback:)
    func open(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let objectId = params?["id"] as? NSNumber
        let xhr = getXHR(engine.webView, objectId: objectId) ?? generateXHR(engine, objectId: objectId, responseCallback: responseCallback)
        let method = params?["method"] as? String
        var url = params?["url"] as? String
        let userAgent = params?["useragent"] as? String ?? "iOS"
        let referer = params?["referer"] as? String
        let scheme = params?["scheme"] as? String
        let host = params?["host"] as? String
        let port = params?["port"] as? String ?? ""
        let href = params?["href"] as? String
        let async = boolValue(params?["async"])

        // [EN] NSURL, not URL: the test below needs the nil `pathComponents` of NSURL.
        // [CN] 使用 NSURL 而不是 URL：下面的判断依赖 NSURL 的 `pathComponents` 可为 nil。
        let nativeURL = url.flatMap { NSURL(string: $0) }
        if nativeURL?.scheme == nil {
            if let nativeURL = nativeURL, let currentUrl = url, nativeURL.pathComponents != nil {
                if nativeURL.host != nil {
                    url = "\(formatted(scheme))\(currentUrl)"
                } else {
                    if currentUrl.hasPrefix("/") {
                        // [EN] Handles the 【/】 case.
                        // [CN] 处理 【/】情况
                        let tmpPath = currentUrl
                        let tmpPort = !port.isEmpty ? ":\(port)" : ""
                        url = "\(formatted(scheme))//\(formatted(host))\(tmpPort)\(tmpPath)"
                    } else {
                        // [EN] Handles 【./】 【../】 【../../】 and a URL without a prefix.
                        // [CN] 处理 【./】 【../】 【../../】和前面没有前缀的情况
                        let newUrl = NSURL(string: currentUrl, relativeTo: href.flatMap { URL(string: $0) })
                        url = newUrl?.absoluteString
                    }
                }
            } else {
                url = href
            }
        }

        // [EN] The page's own URL and `xhr.withCredentials` decide the origin rules (cookies, CORS, preflight).
        // [CN] 页面自身的 URL 与 `xhr.withCredentials` 决定源规则（Cookie、CORS、预检）。
        xhr.open(method, url: url, userAgent: userAgent, referer: referer, async: async, pageUrl: href, withCredentials: boolValue(params?["withCredentials"]))
    }

    @objc(send:params:responseCallback:)
    func send(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let objectId = params?["id"] as? NSNumber
        if let xhr = getXHR(engine.webView, objectId: objectId) {
            xhr.send(params, responseCallback: responseCallback)
        }
    }

    @objc(setRequestHeader:params:responseCallback:)
    func setRequestHeader(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let objectId = params?["id"] as? NSNumber
        if let xhr = getXHR(engine.webView, objectId: objectId), let headerName = params?["headerName"] as? String {
            let headerValue = params?["headerValue"]
            var headerValueString = ""
            if let headerValue = headerValue as? String {
                headerValueString = headerValue
            } else if let headerValue = headerValue as? NSNumber {
                headerValueString = headerValue.stringValue
            }
            xhr.setRequestHeader(headerName, headerValue: headerValueString)
        }
    }

    @objc(overrideMimeType:params:responseCallback:)
    func overrideMimeType(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let objectId = params?["id"] as? NSNumber
        if let xhr = getXHR(engine.webView, objectId: objectId), let mimeType = params?["mimetype"] as? String {
            xhr.overrideMimeType(mimeType)
        }
    }

    /**
     [EN] The page asks to turn the hook of its web view off or on again: `params["enable"]`. See
     [EN] `CYLJSBridgeConfig.pageRequestedAjaxHook(_:)`.
     [CN] 页面要求关闭或重新开启所在 WebView 的 hook：`params["enable"]`。见 `CYLJSBridgeConfig.pageRequestedAjaxHook(_:)`。
     */
    @objc(setAjaxHookEnabled:params:responseCallback:)
    func setAjaxHookEnabled(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let enable = (params?["enable"] as? NSNumber)?.boolValue ?? false
        DispatchQueue.main.async {
            engine.config.pageRequestedAjaxHook(enable)
            responseCallback?(["enabled": engine.config.isAjaxHookActive])
        }
    }

    @objc(abort:params:responseCallback:)
    func abort(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        let objectId = params?["id"] as? NSNumber
        if let xhr = getXHR(engine.webView, objectId: objectId) {
            xhr.abort()
        }
    }

    // MARK: - CYLJSBridgeXMLHttpRequestDelegate

    /**
     [EN] The request finished: free its object.
     [CN] 请求完成：释放对应的对象。
     */
    @objc(notifyDispatcherFetchComplete:)
    public func notifyDispatcherFetchComplete(_ xmlHttpRequest: CYLJSBridgeXMLHttpRequest) {
        freeXMLHttpRequestObject(xmlHttpRequest.webView, objectId: xmlHttpRequest.objectId)
    }

    /**
     [EN] The request failed: free its object.
     [CN] 请求失败：释放对应的对象。
     */
    @objc(notifyDispatcherFetchFailed:)
    public func notifyDispatcherFetchFailed(_ xmlHttpRequest: CYLJSBridgeXMLHttpRequest) {
        freeXMLHttpRequestObject(xmlHttpRequest.webView, objectId: xmlHttpRequest.objectId)
    }

    // MARK: - util

    @discardableResult
    private func generateXHR(_ engine: CYLJSBridgeEngine, objectId: NSNumber?, responseCallback: (([String: Any]?) -> Void)?) -> CYLJSBridgeXMLHttpRequest {
        let xhr = CYLJSBridgeXMLHttpRequest(objectId: objectId, engine: engine)
        xhr.delegate = self

        xhrMap.setObject(xhr, forKey: uniqueId(with: engine.webView, objectId: objectId) as NSString)

        return xhr
    }

    private func getXHR(_ webView: WKWebView?, objectId: NSNumber?) -> CYLJSBridgeXMLHttpRequest? {
        let xhr = xhrMap.object(forKey: uniqueId(with: webView, objectId: objectId)) as? CYLJSBridgeXMLHttpRequest

        return xhr
    }

    private func freeXMLHttpRequestObject(_ webView: WKWebView?, objectId: NSNumber?) {
        if let objectId = objectId {
            let uniqueString = uniqueId(with: webView, objectId: objectId)
            CYLJSBridgeXMLHttpRequest.evaluateJSToDeleteAjaxCache(objectId, in: webView)
            xhrMap.removeObject(forKey: uniqueString)
        }
    }

    private func uniqueId(with webView: WKWebView?, objectId: NSNumber?) -> String {
        // [EN] A `:` between the two parts, so "12" + "3" and "1" + "23" are different keys.
        // [CN] 两部分之间加 `:`，使 "12" + "3" 与 "1" + "23" 成为不同的 key。
        return "\(UInt(bitPattern: webView?.hash ?? 0)):\(objectId?.stringValue ?? "(null)")"
    }

    // [EN] What `%@` prints for a string that may be nil.
    // [CN] `%@` 对可能为 nil 的字符串的输出。
    private func formatted(_ string: String?) -> String {
        return string ?? "(null)"
    }

    // [EN] `-boolValue` of a JSON value: a number or a string.
    // [CN] JSON 值（数字或字符串）的 `-boolValue`。
    private func boolValue(_ value: Any?) -> Bool {
        if let number = value as? NSNumber {
            return number.boolValue
        }
        if let string = value as? NSString {
            return string.boolValue
        }
        return false
    }
}
