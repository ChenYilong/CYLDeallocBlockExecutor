//
//  CYLWebViewPreloader.swift
//  CYLWebViewController
//
//  [EN] Two things the note "off-screen preloading" asks for: filling the HTTP cache before the first H5 page is
//  [EN] opened, and rendering a page off screen before it is shown.
//  [CN] 笔记“离屏预加载技术”要求的两件事：在打开首个 H5 页面之前填充 HTTP 缓存；在展示之前离屏渲染页面。
//

import UIKit
import WebKit

@objc(CYLWebViewPreloader)
public class CYLWebViewPreloader: NSObject, WKNavigationDelegate {

    @objc public static let shared = CYLWebViewPreloader()

    /// [EN] How long one URL of `preload` may take, in seconds. Default 30.
    /// [CN] `preload` 中单个 URL 的最长耗时（秒）。默认 30。
    @objc public var preloadTimeout: TimeInterval = 30

    /// [EN] How long a prerendered web view waits to be taken, in seconds; then it goes back to the pool. Default 60.
    /// [CN] 预渲染的 WebView 等待被取走的最长时间（秒），之后归还复用池。默认 60。
    @objc public var prerenderLifetime: TimeInterval = 60

    // MARK: - [EN] HTTP cache [CN] HTTP 缓存

    private final class PreloadJob {
        var urls: [URL]
        var loaded: [URL] = []
        var current: URL?
        // [EN] The navigation of `current`: a callback of an older navigation is not counted for it.
        // [CN] `current` 对应的导航：更早导航的回调不计入它。
        var navigation: WKNavigation?
        var generation = 0
        let completion: (([URL]) -> Void)?
        init(urls: [URL], completion: (([URL]) -> Void)?) {
            self.urls = urls
            self.completion = completion
        }
    }

    private var preloadJobs: [ObjectIdentifier: (webView: WKWebView, job: PreloadJob)] = [:]

    /**
     [EN] Loads each URL (a preloader page that names the resources of the first H5 page, or the page itself) in a
     [EN] hidden web view, one after the other, and releases the web view when the last one finished: the responses
     [EN] the server allows to be cached are then in the HTTP cache of the default website data store, and the first
     [EN] real page gets them without a request. `completion` gets the URLs that finished loading. An app decides
     [EN] with its own switch and URL list (for example sent by its server) whether and what to call this with.
     [EN] It helps only for responses with caching headers and for web views that use the default data store; requests
     [EN] with a body and API calls are not cached. Main thread.
     [CN] 在隐藏的 WebView 中依次加载每个 URL（列出首个 H5 页面资源的预加载页，或页面本身），最后一个完成后释放该 WebView：
     [CN] 服务端允许缓存的响应此时已在默认网站数据存储的 HTTP 缓存中，首个真实页面无需请求即可得到它们。
     [CN] `completion` 收到加载完成的 URL。是否调用、用哪些 URL，由 App 用自己的开关与 URL 列表（例如服务端下发）决定。
     [CN] 仅对带缓存头的响应、且使用默认数据存储的 WebView 有效；带 body 的请求与接口调用不会被缓存。主线程调用。
     */
    @objc(preloadURLs:completion:)
    public func preload(_ urls: [URL], completion: (([URL]) -> Void)?) {
        guard !urls.isEmpty else {
            completion?([])
            return
        }
        let configuration = WKWebViewConfiguration()
        CYLOfflinePackage.installRegistered(in: configuration)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        let job = PreloadJob(urls: urls, completion: completion)
        preloadJobs[ObjectIdentifier(webView)] = (webView, job)
        loadNext(of: webView)
    }

    private func loadNext(of webView: WKWebView) {
        guard let job = preloadJobs[ObjectIdentifier(webView)]?.job else {
            return
        }
        guard !job.urls.isEmpty else {
            preloadJobs[ObjectIdentifier(webView)] = nil
            webView.navigationDelegate = nil
            job.completion?(job.loaded)
            return
        }
        let url = job.urls.removeFirst()
        job.current = url
        job.generation += 1
        let generation = job.generation
        job.navigation = webView.load(URLRequest(url: url))
        DispatchQueue.main.asyncAfter(deadline: .now() + preloadTimeout) { [weak self, weak webView] in
            guard let self = self, let webView = webView, job.generation == generation, job.current == url else {
                return
            }
            webView.stopLoading()
            job.current = nil
            self.loadNext(of: webView)
        }
    }

    private func preloadEnded(_ webView: WKWebView, navigation: WKNavigation?, finished: Bool) -> Bool {
        guard let job = preloadJobs[ObjectIdentifier(webView)]?.job else {
            return false
        }
        if let url = job.current, navigation === job.navigation {
            if finished {
                job.loaded.append(url)
            }
            job.current = nil
            loadNext(of: webView)
        }
        return true
    }

    // MARK: - [EN] prerender [CN] 预渲染

    private final class Prerendered {
        let webView: WKWebView
        var finished = false
        var generation = 0
        init(webView: WKWebView) {
            self.webView = webView
        }
    }

    private var prerendered: [String: Prerendered] = [:]

    /**
     [EN] Renders a page off screen: takes a web view of `webViewClass` from the pool, calls `configure` (make the
     [EN] bridge, turn the hook on) and loads `request`. `takePrerenderedWebView(for:holder:)` hands the web view out
     [EN] once; a web view that is not taken within `prerenderLifetime` goes back to the pool. One page per URL.
     [EN] The page runs its scripts while it is hidden: use it for pages that may start before the user sees them.
     [CN] 离屏渲染页面：从复用池取出 `webViewClass` 的 WebView，调用 `configure`（创建 bridge、开启 hook），然后加载
     [CN] `request`。`takePrerenderedWebView(for:holder:)` 只发放一次；超过 `prerenderLifetime` 未被取走的 WebView
     [CN] 归还复用池。每个 URL 一个页面。页面在隐藏期间就会执行脚本：只用于可以在用户看到之前启动的页面。
     */
    @objc(prerenderRequest:webViewClass:configure:)
    public func prerender(_ request: URLRequest, webViewClass: AnyClass, configure: ((WKWebView) -> Void)?) {
        guard let key = request.url?.absoluteString, prerendered[key] == nil,
              let webView = CYLWebViewPool.sharedInstance().dequeueWebView(with: webViewClass, webViewHolder: self) else {
            return
        }
        let entry = Prerendered(webView: webView)
        prerendered[key] = entry
        configure?(webView)
        webView.navigationDelegate = self
        webView.load(request)
        DispatchQueue.main.asyncAfter(deadline: .now() + prerenderLifetime) { [weak self] in
            guard let self = self, let current = self.prerendered[key], current === entry else {
                return
            }
            self.prerendered[key] = nil
            entry.webView.navigationDelegate = nil
            CYLWebViewPool.sharedInstance().enqueueWebView(entry.webView)
        }
    }

    /// [EN] Whether the page of `url` is prerendered and has finished loading.
    /// [CN] `url` 对应的页面是否已预渲染并加载完成。
    @objc(hasFinishedPrerenderingURL:)
    public func hasFinishedPrerendering(_ url: URL) -> Bool {
        return prerendered[url.absoluteString]?.finished ?? false
    }

    /**
     [EN] The prerendered web view of `url`, or nil. It is handed out once, finished or still loading (`isLoading`
     [EN] tells which); its navigation delegate is nil, so set your own. `holder` is the pool's holder object.
     [CN] `url` 对应的预渲染 WebView，没有则为 nil。只发放一次，可能已加载完成，也可能仍在加载（由 `isLoading` 区分）；
     [CN] 其 navigation delegate 为 nil，请设置自己的。`holder` 即复用池的持有者对象。
     */
    @objc(takePrerenderedWebViewForURL:holder:)
    public func takePrerenderedWebView(for url: URL, holder: NSObject?) -> WKWebView? {
        guard let entry = prerendered.removeValue(forKey: url.absoluteString) else {
            return nil
        }
        entry.webView.navigationDelegate = nil
        entry.webView.cylHolderObject = holder
        return entry.webView
    }

    // MARK: - WKNavigationDelegate

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if preloadEnded(webView, navigation: navigation, finished: true) {
            return
        }
        prerendered.values.first { $0.webView === webView }?.finished = true
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        _ = preloadEnded(webView, navigation: navigation, finished: false)
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled {
            return
        }
        _ = preloadEnded(webView, navigation: navigation, finished: false)
    }
}
