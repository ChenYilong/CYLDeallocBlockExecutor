//
//  CYLDemoWebViewController.swift
//  The web screen of the Example: a bundled page in CYLWebViewController's CYLWebView. It shows the lifecycle and dealloc
//  blocks of the controller, and the web page blocks of the web view, in the page and in the console ("[Web]" lines).
//

import UIKit
import WebKit
import CYLDeallocBlockExecutor
import CYLWebViewController

final class CYLDemoWebViewController: UIViewController, WKNavigationDelegate {

    private let webView = CYLWebView(frame: .zero, configuration: WKWebViewConfiguration())
    /// The web view holds its engine weakly, so the controller keeps it.
    private var engine: CYLJSBridgeEngine?
    /// The web page lifecycle of CYLDeallocBlockExecutor; the navigation callbacks below feed it.
    private var pages: CYLWebViewPageBinding?
    private var lines: [String] = []

    deinit {
        // The web view is still alive here, so its blocks hear that the page is left.
        pages?.onDestroy()
    }

    override func viewDidLoad() {
        // Blocks for events from viewDidLoad on are added before super.viewDidLoad().
        addLifecycleBlocks()
        super.viewDidLoad()
        navigationItem.title = "Web page"
        // As on Home: a transparent bar lets the gradient run up under the title.
        edgesForExtendedLayout = .all
        extendedLayoutIncludesOpaqueBars = true
        let barAppearance = UINavigationBarAppearance()
        barAppearance.configureWithTransparentBackground()
        barAppearance.titleTextAttributes = [.foregroundColor: UIColor.label]
        navigationItem.standardAppearance = barAppearance
        navigationItem.scrollEdgeAppearance = barAppearance
        view.backgroundColor = .systemBackground
        // The same moving gradient as the other screens; the page and the web view are clear so that it shows through.
        let backdrop = CYLDemoWaveBackdropView()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        for subview in [backdrop, webView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        // The gradient fills the screen; the page stays between the bars.
        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        addWebPageBlocks()
        webView.navigationDelegate = self
        pages = webView.cylObserveWebPages(owner: self)

        let engine = CYLJSBridgeEngine.bridge(for: webView)
        // Only the bundled page may use the bridge.
        engine.allowedOriginRules = ["file://"]
        // No context: the register keeps it strongly, so a controller passed here would never deallocate.
        engine.moduleRegister.registerModuleClass(CYLDemoWebModule.self)
        self.engine = engine

        if let url = Bundle.main.url(forResource: "CYLDemoWeb", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url)
        }
    }

    private func addLifecycleBlocks() {
        let events: [(CYLLifecycleEvent, String)] = [
            (.viewDidLoad, "viewDidLoad"), (.viewWillAppear, "viewWillAppear"), (.viewDidAppear, "viewDidAppear"),
            (.viewWillDisappear, "viewWillDisappear"), (.viewDidDisappear, "viewDidDisappear")
        ]
        for (event, name) in events {
            cylAddLifecycleCallback(for: event, key: "cyl.example.web.\(name)") { controller, _, _ in
                controller.record("controller \(name)")
            }
        }
        // Dealloc blocks run when the controller and its web view are released after a pop.
        cylWillDealloc(key: "cyl.example.web.dealloc") { _, _, _ in NSLog("[Web] controller dealloc block") }
        webView.cylWillDealloc(key: "cyl.example.web.dealloc") { _, _, _ in NSLog("[Web] web view dealloc block") }
    }

    private func addWebPageBlocks() {
        let events: [(CYLLifecycleEvent, String)] = [
            (.webPageDidStart, "webPageDidStart"), (.webPageDidCommit, "webPageDidCommit"),
            (.webPageDidFinish, "webPageDidFinish"), (.webPageDidFail, "webPageDidFail"),
            (.webPageDidLeave, "webPageDidLeave")
        ]
        for (event, name) in events {
            // The web view is a property of the controller: a strong capture of self would be a cycle.
            webView.cylAddLifecycleCallback(for: event, key: "cyl.example.web.\(name)") { [weak self] _, _, info in
                let line = "\(name) (page \(info.webPage?.index ?? -1))"
                if let self {
                    self.record(line)
                } else {
                    NSLog("[Web] %@", line)
                }
            }
        }
    }

    /// Logs a line and sends every line so far to the page, which shows them.
    private func record(_ line: String) {
        NSLog("[Web] %@", line)
        lines.append(line)
        engine?.dispatchEvent("nativeLifecycle", data: ["lines": lines])
    }

    // MARK: - WKNavigationDelegate

    /// Only the bundled page loads here: any other address is refused.
    func webView(_: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        let page = Bundle.main.url(forResource: "CYLDemoWeb", withExtension: "html")
        decisionHandler(navigationAction.request.url == page ? .allow : .cancel)
    }

    func webView(_: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        pages?.didStartProvisionalNavigation(navigation)
    }

    func webView(_: WKWebView, didCommit navigation: WKNavigation!) {
        pages?.didCommit(navigation)
    }

    func webView(_: WKWebView, didFinish navigation: WKNavigation!) {
        pages?.didFinish(navigation)
    }

    func webView(_: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        pages?.didFailProvisionalNavigation(navigation, withError: error)
    }

    func webView(_: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        pages?.didFail(navigation, withError: error)
    }
}

/// The native side of the page's `CYLJSBridge.call('demo', 'greet', …)`.
@objc(CYLDemoWebModule)
final class CYLDemoWebModule: NSObject, CYLJSBridgeModule {

    static func moduleName() -> String { "demo" }
    static func isSingleton() -> Bool { true }

    @objc(initWithEngine:context:)
    init(engine _: CYLJSBridgeEngine, context _: Any?) {
        super.init()
    }

    @objc(greet:params:responseCallback:)
    func greet(_: CYLJSBridgeEngine, params: [String: Any]?, responseCallback: (([String: Any]?) -> Void)?) {
        NSLog("[Web] bridge call demo.greet from the page")
        responseCallback?(["message": "Hello \(params?["from"] as? String ?? "page"), this is native code"])
    }
}
