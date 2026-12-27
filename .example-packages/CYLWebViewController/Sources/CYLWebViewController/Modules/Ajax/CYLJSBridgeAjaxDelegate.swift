//
//  CYLJSBridgeAjaxDelegate.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/26.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

/**
 [EN] The callbacks that hand the result of a request back to ajax.
 [CN] 需要回传给 ajax 的回调实现
 */
@objc public protocol CYLJSBridgeAjaxDelegate: NSObjectProtocol {
    /**
     [EN] The response arrived. A missing response is replaced by a fallback one by the receiver.
     [CN] 收到响应。缺失的响应由接收方兜底处理。
     */
    @objc(JSBridgeAjax:didReceiveResponse:)
    func jsBridgeAjax(_ ajax: CYLJSBridgeAjaxDelegate, didReceive response: URLResponse?)

    /**
     [EN] A piece of the response body arrived.
     [CN] 收到一段响应数据。
     */
    @objc(JSBridgeAjax:didReceiveData:)
    func jsBridgeAjax(_ ajax: CYLJSBridgeAjaxDelegate, didReceive data: Data)

    /**
     [EN] The request finished; `error` is nil on success.
     [CN] 请求结束；成功时 `error` 为 nil。
     */
    @objc(JSBridgeAjax:didCompleteWithError:)
    func jsBridgeAjax(_ ajax: CYLJSBridgeAjaxDelegate, didCompleteWithError error: Error?)
}

/**
 [EN] The Ajax request delegate manager: it takes over the JSBridge Ajax requests, lets an external network library
 [EN] send them, and hands the results back through the callback delegate.
 [CN] Ajax 请求代理管理者，用于统一代理 JSBridge Ajax 内部请求，交由外部网络库来处理请求，并把处理结果回传给内部

 [EN] Limit: redirects are then followed by the external library. The fix of issue #66 (301 / 302 / 303 handed back
 [EN] to the web view) only covers the built-in URLSession path, so the page sees the final response only.
 [CN] 限制：此时重定向由外部网络库跟随。issue #66 的修复（301 / 302 / 303 交还给 WebView）只覆盖内置的 URLSession
 [CN] 路径，页面只能看到最终的响应。
 */
@objc public protocol CYLJSBridgeAjaxDelegateManager: NSObjectProtocol {
    /**
     [EN] Creates the task for `request`; its results go to `callbackDelegate`.
     [CN] 为 `request` 创建任务；处理结果回传给 `callbackDelegate`。
     */
    @objc(dataTaskWithRequest:callbackDelegate:)
    func dataTask(with request: URLRequest, callbackDelegate: NSObject & CYLJSBridgeAjaxDelegate) -> URLSessionDataTask
}

/**
 [EN] A request that the bridge can start and cancel: a `URLSessionDataTask`, or the task of another network stack.
 [CN] 桥可以启动与取消的请求：`URLSessionDataTask`，或其它网络栈的任务。
 */
public protocol CYLJSBridgeAjaxTask: AnyObject {
    func resume()
    func cancel()
}

extension URLSessionDataTask: CYLJSBridgeAjaxTask {}

/**
 [EN] A network stack that sends the requests the bridge takes over (set `CYLJSBridgeConfig.ajaxTransport`), for example
      Cronet through the `CYLWebViewControllerCronet` product. It reports through `callbackDelegate`, like
      `CYLJSBridgeAjaxDelegateManager`, but returns a `CYLJSBridgeAjaxTask`, which need not be a `URLSessionDataTask`.
      It follows redirects itself, so the web view does not see a 301 / 302 / 303 of these requests (issue #66 is a
      property of the built-in path).
 [CN] 发送桥所接管请求的网络栈（设置 `CYLJSBridgeConfig.ajaxTransport`），例如通过 `CYLWebViewControllerCronet` 产品使用
      Cronet。与 `CYLJSBridgeAjaxDelegateManager` 一样通过 `callbackDelegate` 回报，但返回 `CYLJSBridgeAjaxTask`，不必是
      `URLSessionDataTask`。它自行跟随重定向，因此 WebView 看不到这些请求的 301 / 302 / 303（issue #66 属于内置路径的行为）。
 */
public protocol CYLJSBridgeAjaxTransport: AnyObject {
    func task(with request: URLRequest, callbackDelegate: NSObject & CYLJSBridgeAjaxDelegate) -> CYLJSBridgeAjaxTask
}
