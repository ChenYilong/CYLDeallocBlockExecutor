//
//  WKWebView+CYLWebViewExtension.swift
//  CYLJSBridge
//
//  [EN] Based on HybridPageKit; uses HybridPageKit/WKWebView + WKWebView + HPKExtension directly.
//  [CN] 参考的是 HybridPageKit；直接使用的是 HybridPageKit/WKWebView + WKWebView + HPKExtension
//
//  Created by karos li on 2019/7/29.
//  Copyright © 2019 karosli. All rights reserved.
//

import WebKit

@objc public enum CYLWebViewConfigUAType: Int {
    /// replace all UA string
    case replace
    /// append to original UA string
    case append
}

extension WKWebView {

    // MARK: - UA

    @objc(cyl_configCustomUAWithType:UAString:)
    public class func cylConfigCustomUA(withType type: CYLWebViewConfigUAType, uaString customString: String?) {
        cylConfigCustomUA(withType: type, uaString: customString, completion: nil)
    }

    // [EN] The web view that reads `navigator.userAgent`; kept until its answer arrives.
    // [CN] 用于读取 `navigator.userAgent` 的 WebView；在得到结果前保持存活。
    private static var cylUserAgentReaders: [WKWebView] = []

    /// [EN] Registers the user agent of the web views made after `completion` ran. `.replace` registers at once.
    /// [EN] `.append` needs the system's user agent first: with `cylAllowsPrivateWebKitAPI` on it is read at once
    /// [EN] through WebKit's private `_userAgent`; otherwise (the default) it is read with JavaScript from a web
    /// [EN] view made for it, so the registration happens a little later, on the main thread. `completion` gets the
    /// [EN] registered string, or nil when nothing was registered (no string given, or the system's user agent could
    /// [EN] not be read: before, " <custom>" alone was then registered as the whole user agent).
    /// [CN] 为 `completion` 执行之后创建的 WebView 注册 user agent。`.replace` 立即注册。`.append` 需要先取得系统的
    /// [CN] user agent：开启 `cylAllowsPrivateWebKitAPI` 时通过 WebKit 私有的 `_userAgent` 立即读取；否则（默认）
    /// [CN] 用专门创建的 WebView 通过 JavaScript 读取，注册会稍晚在主线程完成。`completion` 收到已注册的字符串；
    /// [CN] 未注册时为 nil（未提供字符串，或无法读取系统 user agent：此前这种情况会把 " <自定义串>" 注册成完整的 user agent）。
    @objc(cyl_configCustomUAWithType:UAString:completion:)
    public class func cylConfigCustomUA(withType type: CYLWebViewConfigUAType, uaString customString: String?, completion: ((String?) -> Void)?) {
        guard let customString = customString, !customString.isEmpty else {
            NSLog("WKWebView (SyncConfigUA) config with invalid string")
            completion?(nil)
            return
        }
        func register(_ original: String?) {
            guard let original = original, !original.isEmpty else {
                NSLog("WKWebView (SyncConfigUA) the system user agent could not be read; nothing registered")
                completion?(nil)
                return
            }
            let appUserAgent = "\(original) \(customString)"
            UserDefaults.standard.register(defaults: ["UserAgent": appUserAgent])
            completion?(appUserAgent)
        }
        if type == .replace {
            let dictionary = ["UserAgent": customString]
            UserDefaults.standard.register(defaults: dictionary)
            completion?(customString)
        } else if type == .append {
            let webView = WKWebView(frame: .zero)
            let privateUASel = NSSelectorFromString("_" + "user" + "Agent")
            if WKWebView.cylAllowsPrivateWebKitAPI, webView.responds(to: privateUASel) {
                // [EN] Read the web view's UserAgent synchronously (private API, behind the switch).
                // [CN] 同步获取 webview UserAgent（私有 API，受开关控制）。
                register(webView.perform(privateUASel)?.takeUnretainedValue() as? String)
                return
            }
            cylUserAgentReaders.append(webView)
            webView.evaluateJavaScript("navigator.userAgent") { result, _ in
                cylUserAgentReaders.removeAll { $0 === webView }
                register(result as? String)
            }
        } else {
            // [EN] Reachable only when Objective-C passes a raw value that is not a case.
            // [CN] 只有 Objective-C 传入不属于任何 case 的原始值时才会走到这里。
            NSLog("WKWebView (SyncConfigUA) config with invalid type :%ld", type.rawValue)
            completion?(nil)
        }
    }

    // MARK: - clear webview cache

    /// [EN] Removes all website data. The package supports iOS 15+, so the iOS 8 branch (deleting the cache folders by
    /// [EN] hand) is gone and `includeiOS8` is ignored; the parameter stays so the selector does not change.
    /// [CN] 清除全部网站数据。本包只支持 iOS 15+，因此 iOS 8 的分支（手动删除缓存目录）已移除，`includeiOS8` 被忽略；
    /// [CN] 保留该参数是为了不改变 selector。
    @objc(cyl_safeClearAllCacheIncludeiOS8:)
    public class func cylSafeClearAllCache(includeiOS8: Bool) {
        let websiteDataTypes: Set<String> = [
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeSessionStorage,
            WKWebsiteDataTypeDiskCache,
            // [EN] Deprecated since iOS 26.2 without a replacement; kept so the same data types are removed.
            // [CN] 自 iOS 26.2 起被废弃且没有替代；为了清除相同的数据类型而保留。
            WKWebsiteDataTypeOfflineWebApplicationCache,
            WKWebsiteDataTypeCookies,
            WKWebsiteDataTypeLocalStorage,
            WKWebsiteDataTypeIndexedDBDatabases,
            WKWebsiteDataTypeWebSQLDatabases,
        ]

        let date = Date(timeIntervalSince1970: 0)
        WKWebsiteDataStore.default().removeData(ofTypes: websiteDataTypes, modifiedSince: date) {
            NSLog("Clear All Cache Done")
        }
    }
}
