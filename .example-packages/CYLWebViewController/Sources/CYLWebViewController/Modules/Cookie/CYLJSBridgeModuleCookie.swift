//
//  CYLJSBridgeModuleCookie.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/8/1.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

@objc(CYLJSBridgeModuleCookie)
public class CYLJSBridgeModuleCookie: NSObject, CYLJSBridgeModule {

    /// [EN] The default path of a cookie set by a page at `url` (RFC 6265 5.1.4): the path up to, not including, its
    ///      last "/"; "/" when that is empty.
    /// [CN] 位于 `url` 的页面所设置 cookie 的默认 path（RFC 6265 5.1.4）：取到最后一个 "/" 之前；为空时为 "/"。
    static func defaultCookiePath(for url: URL?) -> String {
        guard let path = url?.path, path.hasPrefix("/"), let lastSlash = path.lastIndex(of: "/"), lastSlash != path.startIndex else {
            return "/"
        }
        return String(path[..<lastSlash])
    }

    private let queue: OperationQueue

    @objc public class func moduleName() -> String {
        return "cookie"
    }

    @objc public class func isSingleton() -> Bool {
        return true
    }

    @objc(initWithEngine:context:)
    public required init(engine: CYLJSBridgeEngine, context: Any?) {
        queue = OperationQueue()
        super.init()
    }

    @objc public func methodInvokeQueue() -> OperationQueue? {
        return queue
    }

    // [EN] Used to make sure the jsbridge is ready.
    // [CN] 用于确定 jsbridge 已经准备好了
    @objc(bridgeReady:params:responseCallback:)
    func bridgeReady(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        // nothing
    }

    /**
     [EN] Hooks cookie changes and syncs the WKWebView cookie to NSHTTPCookieStorage.

     For example:
     run the statement below in the H5 console
     > document.cookie='qq=55x; domain=172.16.12.72; path=/; expires=Mon, 01 Aug 2050 06:44:35 GMT; Secure'

     and the method below is called. After it has run, the result of the cookie sync can be checked:
     > Python BinaryCookieReader.py ./Cookies.binarycookies
     Cookie : qq=55 x; domain=172.16.12.72; path=/; expires=Mon, 01 Aug 2050; Secure

     > Python BinaryCookieReader.py ./com.xxx.CYLWebview.binarycookies
     Cookie : qq=55 x; domain=172.16.12.72; path=/; expires=Mon, 01 Aug 2050; Secure

     [CN] Hook cookie 修改操作，把 WKWebView cookie 同步给 NSHTTPCookieStorage

     比如：
     H5 控制台执行如下语句
     > document.cookie='qq=55x; domain=172.16.12.72; path=/; expires=Mon, 01 Aug 2050 06:44:35 GMT; Secure'

     就会触发下方方法的调用。执行完方法后，可以去查看 cookie 同步的结果：
     > Python BinaryCookieReader.py ./Cookies.binarycookies
     Cookie : qq=55 x; domain=172.16.12.72; path=/; expires=Mon, 01 Aug 2050; Secure

     > Python BinaryCookieReader.py ./com.xxx.CYLWebview.binarycookies
     Cookie : qq=55 x; domain=172.16.12.72; path=/; expires=Mon, 01 Aug 2050; Secure

     */
    @objc(setCookie:params:responseCallback:)
    func setCookie(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        guard let cookieString = params?["cookie"] as? String, !cookieString.isEmpty else {
            return
        }

        var properties = [HTTPCookiePropertyKey: Any](minimumCapacity: 6)
        let segements = cookieString.components(separatedBy: ";")
        for (i, seg) in segements.enumerated() {
            let trimSeg = seg.trimmingCharacters(in: .whitespaces)
            // [EN] Split at the first "=" only: a value may hold "=" (base64 padding, a JWT, "a=b=c").
            // [CN] 只在第一个 "=" 处拆分：值中可以含有 "="（base64 补位、JWT、"a=b=c"）。
            let keyWithValues: [String]
            if let equals = trimSeg.firstIndex(of: "=") {
                keyWithValues = [String(trimSeg[trimSeg.startIndex..<equals]), String(trimSeg[trimSeg.index(after: equals)...])]
            } else {
                keyWithValues = [trimSeg]
            }
            if keyWithValues.count == 2 && !keyWithValues[0].isEmpty {
                let trimKey = keyWithValues[0].trimmingCharacters(in: .whitespaces)
                let trimValue = keyWithValues[1].trimmingCharacters(in: .whitespaces)
                let lowerKey = trimKey.lowercased()

                if i == 0 {
                    properties[.name] = trimKey
                    properties[.value] = trimValue
                } else if lowerKey == "domain" {
                    properties[.domain] = trimValue
                } else if lowerKey == "path" {
                    properties[.path] = trimValue
                } else if lowerKey == "max-age" {
                    properties[.maximumAge] = trimValue
                } else if lowerKey == "expires" && !trimValue.isEmpty {
                    properties[.expires] = CYLWebViewCookieManager.cookieDateFormatter().date(from: trimValue)
                } else {
                    // [EN] Setting it may have no effect, but this is the fallback: only constants such as
                    //      NSHTTPCookieName used as keys are recognized by NSHTTPCookie.
                    // [CN] 虽然设置可能也不会生效，但是在这里做个兜底。因为必须设置 NSHTTPCookieName 这样的常量作为键，NSHTTPCookie 才能识别。
                    properties[HTTPCookiePropertyKey(trimKey)] = trimValue
                }
            } else if keyWithValues.count == 1 && !keyWithValues[0].isEmpty {
                // [EN] This is an attribute with a single key.
                // [CN] 说明是单个 key 的属性
                let trimKey = keyWithValues[0].trimmingCharacters(in: .whitespaces)
                if trimKey.lowercased() == "secure" {
                    properties[.secure] = true
                } else {
                    // [EN] NSHTTPCookie does not support setting the HTTPOnly attribute; it is still set as a
                    //      fallback, although it may have no effect.
                    // [CN] 虽然 NSHTTPCookie 不支持 HTTPOnly 属性设置，还是做个兜底设置，虽然可能也不会生效。
                    properties[HTTPCookiePropertyKey(trimKey)] = true
                }
            }
        }

        // [EN] `document.cookie = 'a=1'` has no domain: the cookie belongs to the page's own address (`originURL`). With
        //      no path it gets the directory of the page (RFC 6265 5.1.4), as WebKit does for its own copy: with "/"
        //      the app held a second cookie of the same name once the web view's store was copied. The address is
        //      read on the main thread. A cookie set inside an iframe belongs to the address of that iframe, which the
        //      engine adds to the message (before, the address of the top page was used).
        //      A cookie set from JavaScript is never HttpOnly (RFC 6265 5.3), so that attribute is ignored.
        // [CN] `document.cookie = 'a=1'` 没有 domain：该 cookie 属于页面自身的地址（`originURL`）。未指定 path 时取页面
        //      所在目录（RFC 6265 5.1.4），与 WebKit 对自己那份 cookie 的处理一致：若取 "/"，复制 WebView 的存储后
        //      App 中会出现同名的第二个 cookie。地址在主线程读取。iframe 内设置的 cookie 属于该 iframe 的地址，
        //      由 engine 写入消息（此前使用的是顶层页面的地址）。
        //      由 JavaScript 设置的 cookie 不可能是 HttpOnly（RFC 6265 5.3），因此忽略该属性。
        let parsed = properties
        let frameURL = (params?[CYLJSBridgeEngine.frameURLKey] as? String).flatMap { URL(string: $0) }
        DispatchQueue.main.async { [weak engine] in
            var properties = parsed
            let pageURL = frameURL ?? engine?.webView?.url
            if properties[.domain] == nil {
                guard let pageURL = pageURL else {
                    return
                }
                properties[.originURL] = pageURL
            }
            if properties[.path] == nil {
                properties[.path] = CYLJSBridgeModuleCookie.defaultCookiePath(for: pageURL)
            }
            properties[HTTPCookiePropertyKey("HttpOnly")] = nil
            guard properties[.name] != nil, let cookieObject = HTTPCookie(properties: properties) else {
                return
            }
            // [EN] max-age <= 0 is how a page deletes a cookie. [CN] max-age <= 0 是页面删除 cookie 的方式。
            if let maxAge = (properties[.maximumAge] as? String).flatMap({ Int($0) }), maxAge <= 0 {
                HTTPCookieStorage.shared.deleteCookie(cookieObject)
            } else {
                HTTPCookieStorage.shared.setCookie(cookieObject)
            }
        }
    }

    /**
     [EN] Hooks cookie reads and returns the NSHTTPCookieStorage cookie to H5.

     For example:
     run the statement below in the H5 console
     > document.cookie
     > qq=55x; name=66y;

     [CN] Hook cookie 读取操作，把 NSHTTPCookieStorage cookie 返回给 H5

     比如：
     H5 控制台执行如下语句
     > document.cookie
     > qq=55x; name=66y;

    */
    @objc(cookie:params:responseCallback:)
    func cookie(_ engine: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        // FIX: issue #75
        // [CN] url 可能不是字符串，或含中文/空格导致 URLWithString 返回 nil，cookiesForURL:nil 会崩溃。
        // [EN] The url may not be a string, or contain characters (Chinese, spaces) that make URLWithString return nil;
        // [EN] cookiesForURL: crashes on nil.
        let url = params?["url"] as? String
        var cookieURL = url.flatMap { URL(string: $0) }
        if cookieURL == nil, let url = url,
           let encodedURL = url.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) {
            cookieURL = URL(string: encodedURL)
        }
        guard let cookieURL = cookieURL else {
            responseCallback?(["cookie": ""])
            return
        }

        // [EN] What `document.cookie` shows in a browser: the url must belong to the page that is shown (the same host, or
        //      its parent or child domain), HttpOnly cookies are never given, and Secure cookies only for https. Otherwise
        //      any script could read the session cookies of every domain in HTTPCookieStorage.
        // [CN] 与浏览器中 `document.cookie` 一致：url 必须属于当前显示的页面（同一主机，或其父域/子域），不返回 HttpOnly
        //      cookie，Secure cookie 只用于 https。否则任何脚本都能读取 HTTPCookieStorage 中所有域的会话 cookie。
        DispatchQueue.main.async { [weak engine] in
            let pageHost = engine?.webView?.url?.host?.lowercased()
            let host = cookieURL.host?.lowercased()
            guard let pageHost = pageHost, let host = host,
                  host == pageHost || pageHost.hasSuffix("." + host) || host.hasSuffix("." + pageHost) else {
                responseCallback?(["cookie": ""])
                return
            }
            let isSecureURL = cookieURL.scheme?.lowercased() == "https"
            let availableCookie = (HTTPCookieStorage.shared.cookies(for: cookieURL) ?? []).filter { cookie in
                !cookie.isHTTPOnly && (isSecureURL || !cookie.isSecure)
            }
            if !availableCookie.isEmpty {
                let reqHeader = HTTPCookie.requestHeaderFields(with: availableCookie)
                responseCallback?(["cookie": reqHeader["Cookie"] ?? ""])
            } else {
                responseCallback?(["cookie": ""])
            }
        }
    }
}
