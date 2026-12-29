//
//  CYLOfflinePackage.swift
//  CYLWebViewController
//
//  [EN] Offline packages on iOS 17+: the web view answers a custom scheme from local files. The local proxy
//       (CYLWebHostMapping) tunnels https through CONNECT and cannot answer it, and WebKit refuses a
//       WKURLSchemeHandler for http/https without a private API, so a package is served under its own scheme.
//  [CN] iOS 17+ 的离线包：WebView 用自定义 scheme 从本地文件作答。本地代理（CYLWebHostMapping）对 https 走
//       CONNECT 隧道，无法应答；WebKit 不允许在不用私有 API 的情况下给 http/https 注册 WKURLSchemeHandler，
//       因此离线包使用自己的 scheme。
//

import Foundation
import UniformTypeIdentifiers
import WebKit

/**
 [EN] One answer of an offline package. [CN] 离线包的一次应答。
 */
@objc public final class CYLOfflineResource: NSObject {
    @objc public let data: Data
    @objc public let mimeType: String
    @objc public init(data: Data, mimeType: String) {
        self.data = data
        self.mimeType = mimeType
    }
}

/**
 [EN] Serves `scheme://host/path` from a folder (`directory/host/path`), or from `resolver`. A URL that is not in the
      package is loaded from `https://host/path` when `fallsBackToNetwork` is on, else the load fails with 404.
      Pages must use this scheme (or relative URLs): the origin is `scheme://host`, not https.
 [CN] 从目录（`directory/host/path`）或 `resolver` 提供 `scheme://host/path`。包里没有的 URL，
      `fallsBackToNetwork` 开启时改从 `https://host/path` 加载，否则返回 404。页面须使用该 scheme（或相对 URL）：
      源是 `scheme://host` 而不是 https。
 */
@objc public final class CYLOfflinePackage: NSObject, WKURLSchemeHandler {
    /// [EN] The custom scheme. [CN] 自定义 scheme。
    @objc public let scheme: String
    /// [EN] The folder of the package, `directory/host/path`. [CN] 离线包目录：`directory/host/path`。
    @objc public var directory: URL?
    /// [EN] Looks a URL up first when set. [CN] 设置后优先用它查找 URL。
    @objc public var resolver: ((URL) -> CYLOfflineResource?)?
    /// [EN] Loads what the package lacks from `https`. Default on. [CN] 包里没有的内容改走 https，默认开启。
    @objc public var fallsBackToNetwork = true

    private let session = URLSession(configuration: .default)
    private let lock = NSLock()
    private var tasks: [ObjectIdentifier: URLSessionDataTask] = [:]

    /// [EN] Packages that every web view of the library gets. [CN] 本库每个 WebView 都会注册的离线包。
    @objc public static var registered: [CYLOfflinePackage] = []

    @objc public init(scheme: String = "cyl-offline", directory: URL? = nil) {
        self.scheme = scheme
        self.directory = directory
    }

    /// [EN] Registers the package in a configuration. [CN] 把离线包注册到 configuration。
    @objc public func install(in configuration: WKWebViewConfiguration) {
        if configuration.urlSchemeHandler(forURLScheme: scheme) == nil {
            configuration.setURLSchemeHandler(self, forURLScheme: scheme)
        }
    }

    /// [EN] Registers every package of `registered`. [CN] 注册 `registered` 中的全部离线包。
    @objc public static func installRegistered(in configuration: WKWebViewConfiguration) {
        registered.forEach { $0.install(in: configuration) }
    }

    // MARK: - WKURLSchemeHandler

    public func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        if let resource = resolver?(url) ?? fileResource(for: url) {
            finish(urlSchemeTask, url: url, status: 200, mimeType: resource.mimeType, data: resource.data)
        } else if fallsBackToNetwork, let network = networkRequest(for: urlSchemeTask.request) {
            let key = ObjectIdentifier(urlSchemeTask)
            let task = session.dataTask(with: network) { [weak self] data, response, error in
                self?.lock.lock(); self?.tasks[key] = nil; self?.lock.unlock()
                if let error {
                    urlSchemeTask.didFailWithError(error)
                } else if let http = response as? HTTPURLResponse {
                    finishNetwork(urlSchemeTask, url: url, http: http, data: data ?? Data())
                }
            }
            lock.lock(); tasks[key] = task; lock.unlock()
            task.resume()
        } else {
            finish(urlSchemeTask, url: url, status: 404, mimeType: "text/plain", data: Data("Not in the offline package".utf8))
        }
    }

    public func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        let key = ObjectIdentifier(urlSchemeTask)
        lock.lock(); let task = tasks.removeValue(forKey: key); lock.unlock()
        task?.cancel()
    }

    // MARK: - Helpers

    private func fileResource(for url: URL) -> CYLOfflineResource? {
        guard let directory, let host = url.host else { return nil }
        var path = url.path
        if path.isEmpty || path.hasSuffix("/") { path += "index.html" }
        let file = directory.appendingPathComponent(host).appendingPathComponent(path)
        // [EN] No `..` out of the package folder. [CN] 不允许用 `..` 跳出离线包目录。
        guard file.standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path),
              let data = try? Data(contentsOf: file) else { return nil }
        let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return CYLOfflineResource(data: data, mimeType: type)
    }

    private func networkRequest(for request: URLRequest) -> URLRequest? {
        guard let url = request.url, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "https"
        guard let target = parts.url else { return nil }
        var copy = request
        copy.url = target
        return copy
    }

    private func finish(_ task: WKURLSchemeTask, url: URL, status: Int, mimeType: String, data: Data) {
        let headers = ["Content-Type": mimeType, "Content-Length": String(data.count), "Access-Control-Allow-Origin": "*"]
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }
}

private func finishNetwork(_ task: WKURLSchemeTask, url: URL, http: HTTPURLResponse, data: Data) {
    var headers: [String: String] = [:]
    for (key, value) in http.allHeaderFields {
        if let key = key as? String, let value = value as? String { headers[key] = value }
    }
    headers["Access-Control-Allow-Origin"] = "*"
    guard let response = HTTPURLResponse(url: url, statusCode: http.statusCode, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
    task.didReceive(response)
    task.didReceive(data)
    task.didFinish()
}
