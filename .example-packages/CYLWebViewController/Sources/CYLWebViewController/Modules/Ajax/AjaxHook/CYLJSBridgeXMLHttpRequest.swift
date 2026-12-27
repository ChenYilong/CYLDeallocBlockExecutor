//
//  CYLJSBridgeXMLHttpRequest.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/23.
//  Copyright © 2019 karosli. All rights reserved.
//

import CoreFoundation
import Foundation
import WebKit

/**
 https://developer.mozilla.org/zh-CN/docs/Web/API/XMLHttpRequest

 readyState:0 status:200 statusText:
 readyState:1 status:200 statusText:
 readyState:2 status:200 statusText:OK
 readyState:3 status:200 statusText:OK
 readyState:4 status:200 statusText:OK
 **/

private enum CYLJSBridgeXMLHttpRequestState: Int {
    // [EN] Created, but open() was not called yet.
    // [CN] 初始化，但尚未调用 open() 方法
    case unset = 0
    // [EN] open() was called.
    // [CN] open() 方法已经被调用
    case opened
    // [EN] send() was called, and the headers and the status are available.
    // [CN] send() 方法已经被调用，并且头部和状态已经可获得
    case headerReceived
    // [EN] Downloading; responseText already holds part of the data.
    // [CN] 下载中； responseText 属性已经包含部分数据
    case loading
    // [EN] The download finished.
    // [CN] 下载操作已完成
    case done
}

// [EN] CYLJSBridgeXMLHttpRequestStatus: every case is 200, and a Swift enum cannot repeat a raw value, so these are constants.
// [CN] CYLJSBridgeXMLHttpRequestStatus：所有取值都是 200，Swift 枚举不允许重复的原始值，因此写成常量。
private let cylJSBridgeXMLHttpRequestStatusUnset = 200
private let cylJSBridgeXMLHttpRequestStatusOpened = 200
private let cylJSBridgeXMLHttpRequestStatusHeaderReceived = 200
private let cylJSBridgeXMLHttpRequestStatusLoading = 200
private let cylJSBridgeXMLHttpRequestStatusDone = 200

private let cylJSBridgeXMLHttpRequestStatusTextInit = ""
private let cylJSBridgeXMLHttpRequestStatusTextOK = "OK"

/**
 [EN] Tells the ajax module dispatcher the state of a request.
 [CN] 通知给 ajax 模块分发者，当前请求的状态
 */
@objc public protocol CYLJSBridgeModuleXMLHttpRequestDelegate: NSObjectProtocol {
    /**
     [EN] The request finished.
     [CN] 请求完成。
     */
    @objc(notifyDispatcherFetchComplete:)
    func notifyDispatcherFetchComplete(_ xmlHttpRequest: CYLJSBridgeXMLHttpRequest)

    /**
     [EN] The request failed.
     [CN] 请求失败。
     */
    @objc(notifyDispatcherFetchFailed:)
    func notifyDispatcherFetchFailed(_ xmlHttpRequest: CYLJSBridgeXMLHttpRequest)
}

/**
 [EN] The actual request object created by the ajax module dispatcher.
 [CN] 由 ajax 模块分发者创建的实际请求对象
 */
@objc(CYLJSBridgeXMLHttpRequest)
public class CYLJSBridgeXMLHttpRequest: NSObject, URLSessionDataDelegate, CYLJSBridgeAjaxDelegate {
    /**
     [EN] The web view the request belongs to.
     [CN] 请求所属的 webView。
     */
    @objc public private(set) weak var webView: WKWebView?

    /**
     [EN] The id of the JavaScript XMLHttpRequest object.
     [CN] JavaScript 侧 XMLHttpRequest 对象的 id。
     */
    @objc public private(set) var objectId: NSNumber?

    /**
     [EN] Receives the end of the request.
     [CN] 接收请求结束的通知。
     */
    @objc public weak var delegate: CYLJSBridgeModuleXMLHttpRequestDelegate?

    private weak var engine: CYLJSBridgeEngine?
    private var dataTask: CYLJSBridgeAjaxTask?
    private var request: NSMutableURLRequest?
    // for example: gbk, gb2312, etc.
    private var responseCharset: String?
    // [EN] The origin rules of a browser (docs/AjaxHook.md): the page's origin ("scheme://host:port"), the same as an
    //      `Origin` header, `xhr.withCredentials`, and the `responseType` that asks for bytes.
    // [CN] 浏览器的源规则（docs/AjaxHook.md）：页面的源（"scheme://host:port"）、对应的 `Origin` 请求头、
    //      `xhr.withCredentials`，以及要求字节的 `responseType`。
    private var pageOrigin: String?
    private var originHeader: String?
    private var withCredentials = false
    private var responseType = ""
    private var responseBase64: String?
    private var blockedByCors = false
    private var preflightTask: URLSessionDataTask?
    private var receiveData: NSMutableData?

    private var headerProperties: [String: Any]?
    private var async = false
    private var aborted = false
    private var state: CYLJSBridgeXMLHttpRequestState

    private var response: URLResponse?
    private var httpResponse: HTTPURLResponse? {
        return response as? HTTPURLResponse
    }
    private var responseText: String?

    private var responseCallback: (([String: Any]?) -> Void)?

    private let lock: DispatchSemaphore

    /**
     [EN] Creates the request object for the JavaScript object `objectId` of the engine's web view.
     [CN] 为 engine 的 webView 中 id 为 `objectId` 的 JavaScript 对象创建请求对象。
     */
    @objc(initWithObjectId:engine:)
    public init(objectId: NSNumber?, engine: CYLJSBridgeEngine) {
        self.objectId = objectId
        self.engine = engine
        self.webView = engine.webView
        self.state = .unset
        self.lock = DispatchSemaphore(value: 1)
        super.init()
    }

    deinit {
        abort()
    }

    private func createHttpRequest(withMethod method: String?, url: String?) {
        if let method = method {
            let request = NSMutableURLRequest()
            request.url = url.flatMap { URL(string: $0) }
            request.cachePolicy = .useProtocolCachePolicy
            request.timeoutInterval = 30
            self.request = request
            if method.caseInsensitiveCompare("GET") == .orderedSame {
                request.httpMethod = "GET"
            } else if method.caseInsensitiveCompare("POST") == .orderedSame {
                request.httpMethod = "POST"
            } else if method.caseInsensitiveCompare("HEAD") == .orderedSame {
                // [EN] Gets the header meta information of a resource.
                // [CN] 获取资源的首部元信息
                request.httpMethod = "HEAD"
            } else if method.caseInsensitiveCompare("OPTIONS") == .orderedSame {
                // [EN] Usually the cross-origin preflight.
                // [CN] 一般用于跨域预检查
                request.httpMethod = "OPTIONS"
            } else if method.caseInsensitiveCompare("DELETE") == .orderedSame {
                // [EN] Deletes the given resource.
                // [CN] 删除指定资源
                request.httpMethod = "DELETE"
            } else if method.caseInsensitiveCompare("PUT") == .orderedSame {
                // [EN] Uploads a resource.
                // [CN] 上传资源
                request.httpMethod = "PUT"
            } else if method.caseInsensitiveCompare("PATCH") == .orderedSame {
                request.httpMethod = "PATCH"
            } else if method.caseInsensitiveCompare("LOCK") == .orderedSame {
                request.httpMethod = "LOCK"
            } else if method.caseInsensitiveCompare("PROPFIND") == .orderedSame {
                request.httpMethod = "PROPFIND"
            } else if method.caseInsensitiveCompare("PROPPATCH") == .orderedSame {
                request.httpMethod = "PROPPATCH"
            } else if method.caseInsensitiveCompare("SEARCH") == .orderedSame {
                request.httpMethod = "SEARCH"
            } else {
                returnError(405, statusText: "Method Not Allowed", errorType: "error")
                notifyFetchFailed()
            }
        } else {
            returnError(405, statusText: "Method Not Allowed", errorType: "error")
            notifyFetchFailed()
        }

        // [EN] The UNSET state is not reported to H5.
        // [CN] UNSET 状态不用回调给 H5
    }

    // MARK: - ajax method

    /**
     * The reason that userAgent and referer are not set in the constructor is
     * that XMLHttpRequest.constructor in the JS layer may be called only once,
     * while XMLHttpRequest.open may be called multiple times. In this case, we
     * still have to create a brand new XMLHttpRequest object internally in the
     * Java layer, in which case we have no way of acquiring userAgent of the
     * browser and referer of the current request, but JS#XMLHttpRequest.open
     * can send them to us here.
     *
     * @param method    - GET/POST/HEAD
     * @param url       - the url to request
     * @param userAgent - User-Agent of the browser(currently WebView)
     * @param referer   - referer of the current request
     * @param async   -  async
     */
    @objc(open:url:userAgent:referer:async:)
    public func open(_ method: String?, url: String?, userAgent: String?, referer: String?, async: Bool) {
        open(method, url: url, userAgent: userAgent, referer: referer, async: async, pageUrl: nil, withCredentials: false)
    }

    /**
     [EN] `open` with the origin rules of a browser. `pageUrl` is the page's own URL (`location.href`): a request to
     [EN] another origin carries no cookies unless `withCredentials` is set, a non-simple one is first allowed by an
     [EN] OPTIONS preflight, and its answer reaches the page only when the server allows it by CORS. A nil `pageUrl`
     [EN] keeps the request same-origin (the five-argument `open`).
     [CN] 带浏览器源规则的 `open`。`pageUrl` 为页面自身的 URL（`location.href`）：发往其他源的请求只在 `withCredentials`
     [CN] 为 true 时携带 Cookie，非简单请求先由 OPTIONS 预检允许，且只有服务端以 CORS 允许时应答才会交给页面。
     [CN] `pageUrl` 为 nil 时按同源处理（五个参数的 `open`）。
     */
    @objc(open:url:userAgent:referer:async:pageUrl:withCredentials:)
    public func open(_ method: String?, url: String?, userAgent: String?, referer: String?, async: Bool, pageUrl: String?, withCredentials: Bool) {
        let page = pageUrl.flatMap { URL(string: $0) }
        pageOrigin = CYLJSBridgeXMLHttpRequest.originOf(page)
        originHeader = CYLJSBridgeXMLHttpRequest.originHeaderOf(page)
        self.withCredentials = withCredentials
        createHttpRequest(withMethod: method, url: url)
        if let request = request {
            self.async = async
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let referer = referer {
                request.setValue(referer, forHTTPHeaderField: "Referer")
            }

            returnReadySate(.opened)
        }
    }

    /**
     * for GET and HEAD start data transmission(sending the request and reading
     * the response)
     */
    @objc(send:responseCallback:)
    public func send(_ body: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        // open() must be called before calling send()
        guard let request = request else {
            return
        }

        /// [EN] Used by a synchronous ajax call.
        /// [CN] 用于 ajax 同步调用
        self.responseCallback = responseCallback

        aborted = false

        /**
         [EN] The shared understanding: NSHTTPCookieStorage is the only store Cookies are read from and saved to. The
         [EN] WKWebView Cookie need not be the latest; only NSHTTPCookieStorage must be, and every request reads its
         [EN] Cookie from NSHTTPCookieStorage. Since the request is proxied, the Cookie stored in NSHTTPCookieStorage
         [EN] is used in full, which avoids the problem of a stale WKWebView Cookie.

         [EN] The Cookie is synced in all of these cases:
         [EN] 1. The first request of an H5 page: sync the latest Cookie from NSHTTPCookieStorage, because before the
         [EN]    first request the Cookie is stored in NSHTTPCookieStorage.
         [EN] 2. An asynchronous ajax request: sync the latest Cookie from NSHTTPCookieStorage. JS injection can keep
         [EN]    the WKWebView Cookie up to date for asynchronous requests, but not the Set-Cookie of an ajax response,
         [EN]    which is stored in NSHTTPCookieStorage.
         [EN] 3. The H5 page reads document.cookie and sets the Cookie request header: HTTP Only Cookies cannot be read
         [EN]    that way, so sync the latest Cookie from NSHTTPCookieStorage.

         [EN] This sets the Cookie more than once, but NSHTTPCookieStorage stays the only store read from and saved to.
         [EN] The one case not handled is an H5 page that reads document.cookie for its own logic; the hook of
         [EN] document.cookie.get now reads the latest Cookie from NSHTTPCookieStorage.

         [CN] 统一的理解：NSHTTPCookieStorage 是唯一读取和存储 Cookie 的仓库，此时是可以不用保证 WKWebView Cookie 是否是最新的，只需要保证 NSHTTPCookieStorage 是最新的，并且每个请求从 NSHTTPCookieStorage 读取 Cookie 即可。因为既然已经代理了请求，就应该全权使用 NSHTTPCookieStorage 存储的 Cookie，来避免 WKWebView 的 Cookie 不是最新的问题。

         [CN] 当有如下场景时，都可以统一同步 Cookie
         [CN] 1、当 H5 是首次请求时，可以使用 NSHTTPCookieStorage 来同步下最新的 Cookie，因为首次请求之前，Cookie 的存储都是基于 NSHTTPCookieStorage。
         [CN] 2、当 H5 是 ajax 异步请求时，可以使用 NSHTTPCookieStorage 来同步下最新的 Cookie，虽然异步请求可以通过 JS 注入的方式让 WKWebView 保持 Cookie 最新，但是无法保证 ajax 响应的 Set-Cookie 是最新的，而这部分 Set-Cookie 是存储在 NSHTTPCookieStorage 里面的。
         [CN] 3、当 H5 是使用 document.cookie 获取 Cookie 并设置的 Cookie 请求头，此时是获取不到 HTTP Only Cookie 的，可以使用 NSHTTPCookieStorage 来同步下最新的 Cookie。

         [CN] 虽然会产生重复设置，但是这里只要认准 NSHTTPCookieStorage 是唯一读取和存储 Cookie 的仓库事实就好了。
         [CN] 唯一不能处理的是，有些 H5 会通过 document.cookie 去获取 cookie 并做一些逻辑的时候。目前可以通过 hook document.cookie.get 方法可以从 NSHTTPCookieStorage 读取最新的 Cookie 了。
         */
        // [EN] As a browser: cookies go with a same-origin request, and with another origin only for `withCredentials`.
        //      `httpShouldHandleCookies` stops URLSession from adding (and saving) them by itself.
        // [CN] 与浏览器一致：同源请求携带 Cookie，跨源请求仅在 `withCredentials` 时携带。
        //      `httpShouldHandleCookies` 阻止 URLSession 自行添加（和保存）Cookie。
        prepareCookiesAndOrigin(of: request)

        responseType = (body?["responseType"] as? String)?.lowercased() ?? ""
        responseBase64 = nil
        blockedByCors = false

        if let body = body {
            CYLJSBridgeAjaxBodyHelper.setBodyRequest(body, to: request)
        }
        // [EN] `xhr.timeout` of the page, in milliseconds. The JavaScript hook fires the `timeout` event itself (the
        //      value counts the whole request); here the request only must not give up before it.
        // [CN] 页面的 `xhr.timeout`（毫秒）。`timeout` 事件由 JavaScript hook 自己触发（该值计的是整个请求的时间）；
        //      这里只需保证请求不会更早放弃。
        if let timeout = body?["timeout"] as? NSNumber, timeout.doubleValue > 0 {
            request.timeoutInterval = max(timeout.doubleValue / 1000, 1)
        }

        // [EN] As a browser: a request to another origin that is not "simple" is first allowed by an OPTIONS preflight.
        // [CN] 与浏览器一致：发往其他源的非"简单"请求，先由 OPTIONS 预检允许。
        if !CYLJSBridgeXMLHttpRequest.isSameOrigin(request.url, pageOrigin: pageOrigin) {
            let method = request.httpMethod.uppercased()
            let unsafeHeaders = CYLJSBridgeXMLHttpRequest.unsafeHeaderNames(request.allHTTPHeaderFields ?? [:])
            if !CYLJSBridgeXMLHttpRequest.simpleMethods.contains(method) || !unsafeHeaders.isEmpty {
                preflight(request, method: method, unsafeHeaders: unsafeHeaders)
                return
            }
        }
        start(request)
    }

    // [EN] Sends the request itself (after its preflight, if any).
    // [CN] 发送请求本身（如有预检，则在预检之后）。
    private func start(_ request: NSMutableURLRequest) {
        receiveData = NSMutableData()
        if let manager = CYLJSBridgeConfig.ajaxDelegateManager,
           manager.responds(to: #selector(CYLJSBridgeAjaxDelegateManager.dataTask(with:callbackDelegate:))) {
            // [EN] The request itself is handed to the external network library.
            // [CN] 实际请求代理外部网络库处理
            dataTask = manager.dataTask(with: request as URLRequest, callbackDelegate: self)
        } else if let transport = CYLJSBridgeConfig.ajaxTransport {
            dataTask = transport.task(with: request as URLRequest, callbackDelegate: self)
        } else {
            // [EN] The shared session of the library, so the limit of connections per host holds for all requests
            //      (see `CYLJSBridgeAjaxSessionRouter`; before: one session per request, without a limit).
            // [CN] 使用库内共享的 session，单主机连接数上限因此对全部请求生效（见 `CYLJSBridgeAjaxSessionRouter`；
            //      此前每个请求一个 session，没有上限）。
            dataTask = CYLJSBridgeAjaxSessionRouter.shared.dataTask(with: request as URLRequest, for: self)
        }

        dataTask?.resume()
    }

    /**
     [EN] Sets a request header.
     [CN] 设置请求头。
     */
    @objc(setRequestHeader:headerValue:)
    public func setRequestHeader(_ headerName: String, headerValue: String?) {
        request?.setValue(headerValue, forHTTPHeaderField: headerName)
    }

    // "text/html;charset=gbk", "gbk" will be extracted, others will be ignored.
    private func readCharset(_ mimeType: String) {
        let arr = mimeType.components(separatedBy: CharacterSet(charactersIn: ";="))
        for i in 0..<arr.count {
            let s = arr[i].trimmingCharacters(in: .whitespaces)

            if s.caseInsensitiveCompare("charset") == .orderedSame {
                if i + 1 < arr.count {
                    responseCharset = arr[i + 1]
                }
                break
            }
        }
    }

    /**
     [EN] Overrides the mimeType of the contentType the server returned; only the charset part is used.
     [CN] 重写服务器响应头返回的 contentType 中的 mimeType；只处理字符编码部分。
     */
    @objc(overrideMimeType:)
    public func overrideMimeType(_ mimeType: String) {
        /**
         [EN] As the name says, the browser uses this method to override the mimeType of the contentType in the
         [EN] response headers of the server (for example: text/html;charset=utf-8).

         [EN] Judging by the result of running ajax in the Chrome console at
         [EN] https://developer.mozilla.org/en-US/docs/Web/API/XMLHttpRequest :
         [EN] 1. The Content-Type of the response headers is always the value of the server (text/html;charset=utf-8).
         [EN] 2. Of the mimeType set for the ajax request (image/jpeg;charset=ASCII), the media type has no effect;
         [EN]    only the charset part has.

         [EN] Summary:
         [EN] 1. overrideMimeType is only needed when the server cannot return the Content-Type, and modern servers
         [EN]    nearly always return it.
         [EN] 2. For overrideMimeType the native code only has to handle the charset part.

         [EN] Test demo: see the code below. The results after running it:
         [EN] with charset=utf-8 the title reads "MDN Web 文档"; with charset=ASCII it reads "MDN Web æ–‡æ¡£".

         [CN] 顾名思义，该方法用于浏览器重写服务器响应头返回的 contentType 中的 mimeType (例如:text/html;charset=utf-8)

         [CN] 根据在 chrome 里 https://developer.mozilla.org/en-US/docs/Web/API/XMLHttpRequest 链接下的控制台上的 ajax 运行结果来看。
         [CN] 1、响应头里 Content-Type 始终返回的是服务器的值（text/html;charset=utf-8）。
         [CN] 2、ajax 请求时设置的 mimeType (image/jpeg;charset=ASCII)，媒体类型是不起作用的，只有编码部分是起作用的。

         [CN] 总结：
         [CN] 1、只有在服务器无法返回 Content-Type 数据类型时，才使用 overrideMimeType 方法，而现代服务器基本上都会返回 Content-Type。
         [CN] 2、针对这个 overrideMimeType，端上的代码目前只需要处理字符编码部分的逻辑。

         [CN] 测试demo：
         var xhr = new XMLHttpRequest(),
         method = "GET",
         url = "https://developer.mozilla.org/";
         xhr.overrideMimeType("image/jpeg;charset=ASCII");
         xhr.open(method, url, true);
         xhr.onreadystatechange = function () {
            if(xhr.readyState === 4 && xhr.status === 200) {
                console.log(xhr.responseText);
            }
         };
         xhr.send();

         [CN] 执行后返回的结果如下：
         xhr.overrideMimeType("image/jpeg;charset=utf-8");
         <title>MDN Web 文档</title>

         xhr.overrideMimeType("image/jpeg;charset=ASCII");
         <title>MDN Web æ–‡æ¡£</title>

         */
        readCharset(mimeType)
    }

    /**
     [EN] Whether open() was called and nothing later happened.
     [CN] 是否处于 open() 已调用的状态。
     */
    @objc(isOpened)
    public func isOpened() -> Bool {
        return state == .opened
    }

    /**
     [EN] Aborts the request unless it is done.
     [CN] 中止请求（已完成的请求除外）。
     */
    @objc(abort)
    public func abort() {
        if !aborted && state != .done {
            aborted = true
            cancelTask()
        }
    }

    private func cancelTask() {
        preflightTask?.cancel()
        preflightTask = nil
        if dataTask != nil {
            dataTask?.cancel()
            dataTask = nil
        }
    }

    // MARK: - [EN] Handles the data from the component's own network code [CN] 处理来自组件内网络逻辑的数据
    // MARK: - NSURLSessionDelegate

    @objc(URLSession:didBecomeInvalidWithError:)
    public func urlSession(_ session: URLSession, didBecomeInvalidWithError error: Error?) {
        #if DEBUG
        NSLog("ajax didBecomeInvalidWithError %@", error?.localizedDescription ?? "(null)")
        #endif
    }

    // MARK: -- NSURLSessionDataDelegate

    @objc(URLSession:dataTask:didReceiveResponse:completionHandler:)
    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        completionHandler(.allow)
        handleReceivedResponse(response)
    }

    @objc(URLSession:dataTask:didReceiveData:)
    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        receiveData?.append(data)
        returnReadySate(.loading)
    }

    // MARK: -- NSURLSessionTaskDelegate

    @objc(URLSession:task:didCompleteWithError:)
    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        var data: Data?
        if error == nil, let receiveData = receiveData {
            data = receiveData.copy() as? Data
            // [EN] No longer used: dropping the reference frees some memory.
            // [CN] 如果不使用了，可以释放引用，这样会释放些内存
            self.receiveData = nil
        }
        handleCompletion(data, error: error)
    }

    // MARK: - CYLJSBridgeAjaxDelegate - [EN] Handles the data from the external network library [CN] 处理来自外部网络库的数据

    @objc(JSBridgeAjax:didReceiveResponse:)
    public func jsBridgeAjax(_ ajax: CYLJSBridgeAjaxDelegate, didReceive response: URLResponse?) {
        handleReceivedResponse(response)
    }

    @objc(JSBridgeAjax:didReceiveData:)
    public func jsBridgeAjax(_ ajax: CYLJSBridgeAjaxDelegate, didReceive data: Data) {
        receiveData?.append(data)
        returnReadySate(.loading)
    }

    @objc(JSBridgeAjax:didCompleteWithError:)
    public func jsBridgeAjax(_ ajax: CYLJSBridgeAjaxDelegate, didCompleteWithError error: Error?) {
        var data: Data?
        if error == nil, let receiveData = receiveData {
            data = receiveData.copy() as? Data
            // [EN] No longer used: dropping the reference frees some memory.
            // [CN] 如果不使用了，可以释放引用，这样会释放些内存
            self.receiveData = nil
        }
        handleCompletion(data, error: error)
    }

    // MARK: - [EN] Handles the response headers and the returned data in one place [CN] 统一处理请求头和回来的数据

    private func handleReceivedResponse(_ response: URLResponse?) {
        // [EN] As a browser: the answer of another origin reaches the page only when its `Access-Control-Allow-Origin`
        //      allows the page; nothing of it (not even its headers) goes to the page otherwise.
        // [CN] 与浏览器一致：其他源的应答只有在其 `Access-Control-Allow-Origin` 允许本页面时才交给页面；
        //      否则它的任何内容（包括响应头）都不会交给页面。
        if let http = response as? HTTPURLResponse,
           !CYLJSBridgeXMLHttpRequest.isSameOrigin(http.url, pageOrigin: pageOrigin),
           !CYLJSBridgeXMLHttpRequest.corsAllows(http.allHeaderFields, pageOrigin: pageOrigin, withCredentials: withCredentials) {
            blockedByCors = true
            returnError(0, statusText: "blocked by CORS: \(http.url?.absoluteString ?? "")", errorType: "error")
            // [EN] Later data and the completion of the cancelled task are dropped.
            // [CN] 之后的数据与被取消任务的完成回调都被丢弃。
            aborted = true
            notifyFetchFailed()
            return
        }
        self.response = response
        returnReadySate(.headerReceived)
    }

    private func handleCompletion(_ responseData: Data?, error: Error?) {
        if blockedByCors {
            return
        }
        if let error = error {
            #if DEBUG
            NSLog("ajax didCompleteWithError %@ %@", request?.url?.absoluteString ?? "(null)", error.localizedDescription)
            #endif
            CYLJSBridgeConfig.reportAjaxHookEvent(.requestFailed, info: ["url": request?.url?.absoluteString ?? "",
                                                                         "error": error.localizedDescription])
            returnError(httpResponse?.statusCode ?? 0, statusText: error.localizedDescription, errorType: CYLJSBridgeXMLHttpRequest.errorType(of: error))
            notifyFetchFailed()
        } else {
            // [EN] Work out the encoding of the response.
            // [CN] 处理响应编码方式
            let textEncodingName = responseCharset ?? response?.textEncodingName
            var stringEncoding = String.Encoding.utf8.rawValue
            if let textEncodingName = textEncodingName {
                let encoding = CFStringConvertIANACharSetNameToEncoding(textEncodingName as CFString)
                if encoding != kCFStringEncodingInvalidId {
                    stringEncoding = CFStringConvertEncodingToNSStringEncoding(encoding)
                }
            }

            if responseType == "arraybuffer" || responseType == "blob" {
                // [EN] Binary answers stay bytes: the page turns `responseBase64` into an ArrayBuffer or a Blob.
                // [CN] 二进制应答保持为字节：页面把 `responseBase64` 转为 ArrayBuffer 或 Blob。
                responseText = ""
                responseBase64 = (responseData ?? Data()).base64EncodedString()
            } else {
                let responseString = NSString(data: responseData ?? Data(), encoding: stringEncoding)
                responseText = responseString as String?
            }
            returnReadySate(.done)
            notifyFetchComplete()
        }
    }

    // MARK: - js result handle

    // [EN] The event the page gets for a failed request, as the JavaScript hook names it (`errorType` of
    //      `setProperties`; the string changes on both sides together): `timeout`, `abort`, or `error`.
    // [CN] 请求失败时页面收到的事件，名称与 JavaScript hook 一致（`setProperties` 的 `errorType`；该字符串两端需同时修改）：
    //      `timeout`、`abort` 或 `error`。
    static func errorType(of error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            if nsError.code == NSURLErrorTimedOut {
                return "timeout"
            }
            if nsError.code == NSURLErrorCancelled {
                return "abort"
            }
        }
        return "error"
    }

    private func returnError(_ statusCode: Int, statusText: String, errorType: String) {
        var properties = [String: Any]()
        properties["id"] = objectId
        properties["readyState"] = CYLJSBridgeXMLHttpRequestState.done.rawValue
        properties["status"] = statusCode
        properties["statusText"] = statusText
        properties["errorType"] = errorType
        // [EN] The page passes a message on to its iframes only when it holds `ajaxType`: without it a failed request
        //      of an iframe never ended.
        // [CN] 页面只把含有 `ajaxType` 的消息转发给 iframe：缺少它时 iframe 内失败的请求永远不会结束。
        properties["ajaxType"] = 1

        state = .done

        // [EN] The properties go to the page once: in the callback of a synchronous request, or by script for an
        //      asynchronous one (the Objective-C code also sent them by script first, so an asynchronous failure
        //      reached the page twice).
        // [CN] 属性只发给页面一次：同步请求通过回调，异步请求通过脚本（Objective-C 代码还会先用脚本发送一次，
        //      异步请求失败时页面会收到两次）。
        if !async, let responseCallback = responseCallback {
            // [EN] The callback of a synchronous ajax.
            // [CN] 同步 ajax 回调
            responseCallback(properties)
            self.responseCallback = nil
        } else {
            // [EN] The callback of an asynchronous ajax.
            // [CN] 异步 ajax 回调
            CYLJSBridgeXMLHttpRequest.evaluateJSToSetAjaxProperties(properties, in: webView)
        }

        cancelTask()
    }

    @discardableResult
    private func returnReadySate(_ readyState: CYLJSBridgeXMLHttpRequestState) -> [String: Any]? {
        if aborted {
            return nil
        }

        var status = cylJSBridgeXMLHttpRequestStatusUnset
        var statusText = cylJSBridgeXMLHttpRequestStatusTextInit
        // [EN] Set the default state.
        // [CN] 设置默认状态
        switch readyState {
        case .unset:
            status = cylJSBridgeXMLHttpRequestStatusUnset
            statusText = cylJSBridgeXMLHttpRequestStatusTextInit
        case .opened:
            status = cylJSBridgeXMLHttpRequestStatusOpened
            statusText = cylJSBridgeXMLHttpRequestStatusTextInit
        case .headerReceived:
            status = cylJSBridgeXMLHttpRequestStatusHeaderReceived
            statusText = cylJSBridgeXMLHttpRequestStatusTextOK
        case .loading:
            status = cylJSBridgeXMLHttpRequestStatusLoading
            statusText = cylJSBridgeXMLHttpRequestStatusTextOK
        case .done:
            status = cylJSBridgeXMLHttpRequestStatusDone
            statusText = cylJSBridgeXMLHttpRequestStatusTextOK
        }

        var properties = [String: Any]()
        properties["id"] = objectId
        properties["readyState"] = readyState.rawValue
        properties["status"] = status
        properties["statusText"] = statusText
        properties["ajaxType"] = 1

        if readyState == .headerReceived && headerProperties == nil, let httpResponse = httpResponse {
            // [EN] The response headers were not saved yet: parse and save them.
            // [CN] 如果响应头没有保存过，那么需要解析响应头，并进行保存
            if let contentType = httpResponse.allHeaderFields["Content-Type"] as? String, !contentType.isEmpty {
                readCharset(contentType)
            }

            let status = httpResponse.statusCode
            let statusText = HTTPURLResponse.localizedString(forStatusCode: status)

            // [EN] The status is overridden by the response headers.
            // [CN] 状态会被响应头重写
            properties["status"] = status
            properties["statusText"] = statusText
            // [EN] `Set-Cookie` / `Set-Cookie2` are never shown to page scripts, as in a browser: they carry HttpOnly
            //      cookies. The cookies are stored natively below.
            // [CN] 与浏览器一样，`Set-Cookie` / `Set-Cookie2` 不提供给页面脚本：其中有 HttpOnly cookie。
            //      cookie 在下面由原生代码保存。
            var pageHeaders = [AnyHashable: Any]()
            for (key, value) in httpResponse.allHeaderFields {
                let name = (key as? String)?.lowercased()
                if name != "set-cookie" && name != "set-cookie2" {
                    pageHeaders[key] = value
                }
            }
            properties["headers"] = pageHeaders
            headerProperties = properties

            // [EN] NSURLSession saves Set-Cookie late, so the next request of the JS side may miss the latest Cookie
            // [EN] and fail; the AJAX Set-Cookie is therefore synced to NSHTTPCookieStorage here.
            // [CN] 因为 NSURLSession 会延迟保存 Set-Cookie，那么会造成 JS 侧的下一次请求可能带不上最新的 Cookie 而报错，所以这里需要主动同步 AJAX Set-Cookie 到 NSHTTPCookieStorage 里
            // [EN] Only where the request may carry cookies (same origin, or `withCredentials`), as a browser; kept in the
            //      web view's own store too, so the next page load sends them.
            // [CN] 只在请求可以携带 cookie 时保存（同源或 `withCredentials`），与浏览器一致；同时写入 WebView 自己的存储，
            //      下一次页面加载才会带上。
            if sendsCookies(to: httpResponse.url) {
                copyToWebViewStore(CYLWebViewCookieManager.storeCookies(of: httpResponse))
            }
        }

        if readyState == .done {
            // [EN] The status is overridden by the response headers.
            // [CN] 状态会被响应头重写
            properties["status"] = headerProperties?["status"] ?? properties["status"]
            properties["statusText"] = headerProperties?["statusText"] ?? properties["statusText"]
            properties["responseText"] = responseText
            // [EN] The URL after the redirects (the page's `responseURL`). [CN] 重定向之后的 URL（页面的 `responseURL`）。
            if let finalURL = httpResponse?.url ?? response?.url {
                properties["responseURL"] = finalURL.absoluteString
            }
            if let responseBase64 = responseBase64 {
                properties["responseBase64"] = responseBase64
            }
            properties["headers"] = headerProperties?["headers"]
            CYLJSBridgeLogger.log("Ajax Callback", module: "_XHR", method: "setProperties", data: properties)
        }

        state = readyState

        if !async, let responseCallback = responseCallback {
            // [EN] The callback of a synchronous ajax.
            // [CN] 同步 ajax 回调
            if readyState == .done {
                responseCallback(properties)
                self.responseCallback = nil
            }
        } else {
            // [EN] The callback of an asynchronous ajax.
            // [CN] 异步 ajax 回调
            CYLJSBridgeXMLHttpRequest.evaluateJSToSetAjaxProperties(properties, in: webView)
        }

        return properties
    }

    // MARK: - CYLJSBridgeModuleXMLHttpRequestDelegate [EN] Tells the ajax module dispatcher the state of this request [CN] 通知给 ajax 模块分发者，当前请求的状态

    private func notifyFetchComplete() {
        delegate?.notifyDispatcherFetchComplete(self)
    }

    private func notifyFetchFailed() {
        delegate?.notifyDispatcherFetchFailed(self)
    }

    // MARK: - [EN] Origin rules [CN] 源规则

    private func sendsCookies(to url: URL?) -> Bool {
        return withCredentials || CYLJSBridgeXMLHttpRequest.isSameOrigin(url, pageOrigin: pageOrigin)
    }

    private func prepareCookiesAndOrigin(of request: NSMutableURLRequest) {
        if sendsCookies(to: request.url) {
            request.httpShouldHandleCookies = true
            CYLWebViewCookieManager.syncRequestCookie(request)
        } else {
            request.httpShouldHandleCookies = false
            request.setValue(nil, forHTTPHeaderField: "Cookie")
        }
        // [EN] Another origin learns who asks. [CN] 让其他源知道请求来自哪个源。
        let crossOrigin = !CYLJSBridgeXMLHttpRequest.isSameOrigin(request.url, pageOrigin: pageOrigin)
        request.setValue(crossOrigin ? originHeader : nil, forHTTPHeaderField: "Origin")
    }

    /**
     [EN] The next hop of a redirect: the cookies the hop set are saved (also in the web view's store) where the request
     [EN] may carry cookies; `Authorization` is not sent on to another origin; the cookies and the `Origin` header are
     [EN] decided again for the new URL (a `Cookie` header written for the first URL would go to another host). A request handed to `CYLJSBridgeConfig.ajaxDelegateManager`
     [EN] follows that library's redirects: only the first hop and the CORS check of the answer apply there.
     [CN] 重定向的下一跳：请求可以携带 cookie 时保存本跳设置的 cookie（同时写入 WebView 的存储）；`Authorization` 不会被带到
     [CN] 其他源；Cookie 与 `Origin` 请求头按新 URL 重新决定（按第一个 URL 写入的 `Cookie` 头会被发往另一个主机）。交给
     [CN] `CYLJSBridgeConfig.ajaxDelegateManager` 的请求由该库处理重定向：那里只适用第一跳与应答的 CORS 检查。
     */
    @objc(URLSession:task:willPerformHTTPRedirection:newRequest:completionHandler:)
    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if sendsCookies(to: response.url) {
            copyToWebViewStore(CYLWebViewCookieManager.storeCookies(of: response))
        }
        guard let next = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
            completionHandler(request)
            return
        }
        if CYLJSBridgeXMLHttpRequest.originOf(response.url) != CYLJSBridgeXMLHttpRequest.originOf(request.url) {
            next.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        next.setValue(nil, forHTTPHeaderField: "Cookie")
        prepareCookiesAndOrigin(of: next)
        completionHandler(next as URLRequest)
    }

    // [EN] The OPTIONS preflight of `request`; the request itself starts only when the server allows it.
    // [CN] `request` 的 OPTIONS 预检；服务端允许时才发送请求本身。
    private func preflight(_ request: NSMutableURLRequest, method: String, unsafeHeaders: [String]) {
        guard let url = request.url else {
            return
        }
        var options = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: request.timeoutInterval)
        options.httpMethod = "OPTIONS"
        // [EN] No cookies and no page headers: only what the preflight asks for.
        // [CN] 不带 Cookie 和页面的请求头：只带预检所需的内容。
        options.httpShouldHandleCookies = false
        options.setValue(originHeader, forHTTPHeaderField: "Origin")
        options.setValue(method, forHTTPHeaderField: "Access-Control-Request-Method")
        if !unsafeHeaders.isEmpty {
            options.setValue(unsafeHeaders.joined(separator: ","), forHTTPHeaderField: "Access-Control-Request-Headers")
        }
        options.setValue(request.value(forHTTPHeaderField: "User-Agent"), forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral, delegate: CYLJSBridgePreflightDelegate(), delegateQueue: nil)
        let task = session.dataTask(with: options) { [weak self] _, response, error in
            guard let self = self else {
                return
            }
            self.preflightTask = nil
            if let error = error {
                self.returnError(0, statusText: error.localizedDescription, errorType: CYLJSBridgeXMLHttpRequest.errorType(of: error))
                self.notifyFetchFailed()
                return
            }
            if self.aborted {
                self.returnError(0, statusText: "aborted", errorType: "abort")
                self.notifyFetchFailed()
                return
            }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  CYLJSBridgeXMLHttpRequest.preflightAllows(http.allHeaderFields, pageOrigin: self.pageOrigin, withCredentials: self.withCredentials, method: method, unsafeHeaders: unsafeHeaders) else {
                self.returnError(0, statusText: "blocked by CORS preflight: \(url.absoluteString)", errorType: "error")
                self.notifyFetchFailed()
                return
            }
            self.start(request)
        }
        preflightTask = task
        session.finishTasksAndInvalidate()
        task.resume()
    }

    static let simpleMethods: Set<String> = ["GET", "HEAD", "POST"]
    static let simpleContentTypes: Set<String> = ["application/x-www-form-urlencoded", "multipart/form-data", "text/plain"]

    // [EN] "scheme://host:port" with the default port made explicit; nil for a URL without a host.
    // [CN] "scheme://host:port"，默认端口写明；没有主机的 URL 返回 nil。
    static func originOf(_ url: URL?) -> String? {
        guard let url = url, let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(), !host.isEmpty else {
            return nil
        }
        let port = url.port ?? (scheme == "http" ? 80 : (scheme == "https" ? 443 : -1))
        return "\(scheme)://\(host):\(port)"
    }

    // [EN] The origin as the `Origin` header writes it: the port only when it is not the default.
    // [CN] `Origin` 请求头的写法：端口仅在非默认时写出。
    static func originHeaderOf(_ url: URL?) -> String? {
        guard let url = url, let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(), !host.isEmpty else {
            return nil
        }
        if let port = url.port, !(scheme == "http" && port == 80), !(scheme == "https" && port == 443) {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    // [EN] No page origin is known: the request counts as same-origin, as before.
    // [CN] 不知道页面的源时按同源处理（与之前一致）。
    static func isSameOrigin(_ url: URL?, pageOrigin: String?) -> Bool {
        return pageOrigin == nil || originOf(url) == pageOrigin
    }

    private static func headerValues(_ name: String, in headers: [AnyHashable: Any]) -> [String] {
        var values = [String]()
        for (key, value) in headers {
            if let key = key as? String, key.caseInsensitiveCompare(name) == .orderedSame, let value = value as? String {
                values.append(value.trimmingCharacters(in: .whitespaces))
            }
        }
        return values
    }

    static func corsAllows(_ headers: [AnyHashable: Any], pageOrigin: String?, withCredentials: Bool) -> Bool {
        guard let allowed = headerValues("Access-Control-Allow-Origin", in: headers).first else {
            return false
        }
        if allowed == "*" {
            return !withCredentials
        }
        if originOf(URL(string: allowed)) != pageOrigin {
            return false
        }
        return !withCredentials || headerValues("Access-Control-Allow-Credentials", in: headers).first?.lowercased() == "true"
    }

    // [EN] The lowercase names of the request's headers that are not CORS-safelisted, sorted, as a browser lists them
    //      in `Access-Control-Request-Headers`. `User-Agent` and `Referer` are set by the bridge, not the page (a page
    //      cannot set them), so they never ask for a preflight.
    // [CN] 请求头中不在 CORS 安全名单内的名称（小写、排序），与浏览器在 `Access-Control-Request-Headers` 中的写法一致。
    //      `User-Agent` 与 `Referer` 由桥设置而非页面设置（页面不能设置它们），因此不会触发预检。
    static func unsafeHeaderNames(_ headers: [String: String]) -> [String] {
        var names = Set<String>()
        for (name, value) in headers {
            let lower = name.lowercased()
            switch lower {
            case "user-agent", "referer", "cookie", "origin", "host", "content-length", "connection":
                continue
            case "accept", "accept-language", "content-language":
                if value.count > 128 {
                    names.insert(lower)
                }
            case "content-type":
                let essence = (value.components(separatedBy: ";").first ?? "").trimmingCharacters(in: .whitespaces).lowercased()
                if !simpleContentTypes.contains(essence) {
                    names.insert(lower)
                }
            default:
                names.insert(lower)
            }
        }
        return names.sorted()
    }

    // [EN] The answer of a preflight allows the origin (as `corsAllows`), the method and every header; `*` never
    //      covers `Authorization`, nor anything of a credentialed request.
    // [CN] 预检的应答允许该源（同 `corsAllows`）、该方法和每一个请求头；`*` 不包括 `Authorization`，也不适用于携带凭据的请求。
    static func preflightAllows(_ headers: [AnyHashable: Any], pageOrigin: String?, withCredentials: Bool, method: String, unsafeHeaders: [String]) -> Bool {
        if !corsAllows(headers, pageOrigin: pageOrigin, withCredentials: withCredentials) {
            return false
        }
        func list(_ name: String) -> [String] {
            return headerValues(name, in: headers).flatMap { $0.components(separatedBy: ",") }
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        let methods = list("Access-Control-Allow-Methods")
        if !(simpleMethods.contains(method) || methods.contains(method) || (!withCredentials && methods.contains("*"))) {
            return false
        }
        let allowedHeaders = Set(list("Access-Control-Allow-Headers").map { $0.lowercased() })
        return unsafeHeaders.allSatisfy { allowedHeaders.contains($0) || (!withCredentials && allowedHeaders.contains("*") && $0 != "authorization") }
    }

    // MARK: - util

    // [EN] In this mode the web view loads pages itself, with its own cookie store: a cookie that a native request
    //      received (a login sent by XMLHttpRequest) must be put there too, or the next page load goes out without it.
    // [CN] 此模式下页面由 WebView 自己加载，使用它自己的 cookie 存储：原生请求收到的 cookie（例如用 XMLHttpRequest
    //      发送的登录）也必须写入其中，否则下一次页面加载不会带上它。
    private func copyToWebViewStore(_ cookies: [HTTPCookie]) {
        guard !cookies.isEmpty else {
            return
        }
        DispatchQueue.main.async { [weak webView] in
            guard let store = webView?.configuration.websiteDataStore.httpCookieStore else {
                return
            }
            for cookie in cookies {
                store.setCookie(cookie, completionHandler: nil)
            }
        }
    }

    /**
     [EN] Deletes the JavaScript cache of the object `objectId` in `webView`.
     [CN] 删除 `webView` 中 id 为 `objectId` 的对象在 JavaScript 侧的缓存。
     */
    @objc(evaluateJSToDeleteAjaxCache:inWebView:)
    public class func evaluateJSToDeleteAjaxCache(_ objectId: NSNumber, in webView: WKWebView?) {
        guard let webView = webView else {
            return
        }
        CYLJSBridgeJSExecutor.evaluateJavaScriptFunction("window._CYLJSBridgeXHR.deleteObject", with: objectId, in: webView, completionHandler: nil)
    }

    /**
     [EN] Sets the properties `json` on the JavaScript XMLHttpRequest object in `webView`.
     [CN] 把 `json` 中的属性设置到 `webView` 中的 JavaScript XMLHttpRequest 对象上。
     */
    @objc(evaluateJSToSetAjaxProperties:inWebView:)
    public class func evaluateJSToSetAjaxProperties(_ json: [String: Any], in webView: WKWebView?) {
        guard let webView = webView else {
            return
        }
        CYLJSBridgeJSExecutor.evaluateJavaScriptFunction("window._CYLJSBridgeXHR.setProperties", withJson: json, in: webView, completionHandler: nil)
    }
}

extension CYLJSBridgeXMLHttpRequest: CYLJSBridgeAjaxSessionTarget {}

/**
 [EN] The delegate of a preflight session: a preflight does not follow redirects (a browser fails it), so the 3xx
 [EN] answer itself refuses the request.
 [CN] 预检 session 的代理：预检不跟随重定向（浏览器会使其失败），因此 3xx 应答本身即拒绝该请求。
 */
private final class CYLJSBridgePreflightDelegate: NSObject, URLSessionTaskDelegate {
    @objc(URLSession:task:willPerformHTTPRedirection:newRequest:completionHandler:)
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
