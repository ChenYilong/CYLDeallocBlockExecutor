//
//  CYLJSBridgeStreamingMultipartFormData.swift
//  CYLWebViewController
//
//  Created by karos li on 2019/9/24.
//  Copyright © 2019 karosli. All rights reserved.
//
//  [EN] Derived from AFNetworking's `AFStreamingMultipartFormData`, `AFMultipartBodyStream` and `AFHTTPBodyPart`
//       (AFURLRequestSerialization.m, Copyright (c) 2011–2016 Alamofire Software Foundation, MIT License).
//  [CN] 源自 AFNetworking 的 `AFStreamingMultipartFormData`、`AFMultipartBodyStream` 与 `AFHTTPBodyPart`
//       （AFURLRequestSerialization.m，Copyright (c) 2011–2016 Alamofire Software Foundation，MIT 许可）。
//

import Foundation
import UniformTypeIdentifiers

let cylJSBridgeURLRequestSerializationErrorDomain = "com.CYLJSBridge.error.serialization.request"
let cylJSBridgeNetworkingOperationFailingURLRequestErrorKey = "com.CYLJSBridge.serialization.request.error.response"

private func cylJSBridgeCreateMultipartFormBoundary() -> String {
    return String(format: "Boundary+%08X%08X", arc4random(), arc4random())
}

private let cylJSBridgeMultipartFormCRLF = "\r\n"

private func cylJSBridgeMultipartFormInitialBoundary(_ boundary: String) -> String {
    return "--\(boundary)\(cylJSBridgeMultipartFormCRLF)"
}

private func cylJSBridgeMultipartFormEncapsulationBoundary(_ boundary: String) -> String {
    return "\(cylJSBridgeMultipartFormCRLF)--\(boundary)\(cylJSBridgeMultipartFormCRLF)"
}

private func cylJSBridgeMultipartFormFinalBoundary(_ boundary: String) -> String {
    return "\(cylJSBridgeMultipartFormCRLF)--\(boundary)--\(cylJSBridgeMultipartFormCRLF)"
}

private func cylJSBridgeContentTypeForPathExtension(_ pathExtension: String) -> String {
    // [EN] UTType replaces the Core Services functions deprecated in iOS 15.
    // [CN] 使用 UTType 取代 iOS 15 起废弃的 Core Services 函数。
    let contentType = !pathExtension.isEmpty ? UTType(filenameExtension: pathExtension)?.preferredMIMEType : nil
    if let contentType = contentType {
        return contentType
    } else {
        return "application/octet-stream"
    }
}

// [EN] `-[NSString dataUsingEncoding:]` with a raw `NSStringEncoding`; empty data when the string cannot be encoded
//      (Objective-C got nil there, whose length is 0).
// [CN] 使用原始 `NSStringEncoding` 的 `-[NSString dataUsingEncoding:]`；无法编码时返回空数据
//      （Objective-C 得到 nil，其长度为 0）。
private func cylJSBridgeData(from string: String, encoding: UInt) -> Data {
    return (string as NSString).data(using: encoding) ?? Data()
}

let cylJSBridgeUploadStream3GSuggestedPacketSize: UInt = 1024 * 16
let cylJSBridgeUploadStream3GSuggestedDelay: TimeInterval = 0.2

// MARK: -

@objc(CYLJSBridgeStreamingMultipartFormData)
public class CYLJSBridgeStreamingMultipartFormData: NSObject, CYLJSBridgeMultipartFormData {

    private var request: NSMutableURLRequest
    private var stringEncoding: UInt
    private var boundary: String
    private var bodyStream: CYLJSBridgeMultipartBodyStream

    @objc(initWithURLRequest:stringEncoding:)
    public init(urlRequest: NSMutableURLRequest, stringEncoding encoding: UInt) {
        self.request = urlRequest
        self.stringEncoding = encoding
        self.boundary = cylJSBridgeCreateMultipartFormBoundary()
        self.bodyStream = CYLJSBridgeMultipartBodyStream(stringEncoding: encoding)
        super.init()
    }

    //- (void)setRequest:(NSMutableURLRequest *)request
    //{
    //    _request = [request mutableCopy];
    //}

    @objc(appendPartWithFileURL:name:error:)
    public func appendPart(withFileURL fileURL: URL, name: String) throws {
        let fileName = fileURL.lastPathComponent
        let mimeType = cylJSBridgeContentTypeForPathExtension(fileURL.pathExtension)

        try appendPart(withFileURL: fileURL, name: name, fileName: fileName, mimeType: mimeType)
    }

    @objc(appendPartWithFileURL:name:fileName:mimeType:error:)
    public func appendPart(withFileURL fileURL: URL, name: String, fileName: String, mimeType: String) throws {
        if !fileURL.isFileURL {
            let userInfo = [NSLocalizedFailureReasonErrorKey: NSLocalizedString("Expected URL to be a file URL", tableName: "CYLJSBridgeNetworking", comment: "")]
            throw NSError(domain: cylJSBridgeURLRequestSerializationErrorDomain, code: NSURLErrorBadURL, userInfo: userInfo)
        } else if (try? fileURL.checkResourceIsReachable()) != true {
            let userInfo = [NSLocalizedFailureReasonErrorKey: NSLocalizedString("File URL not reachable.", tableName: "CYLJSBridgeNetworking", comment: "")]
            throw NSError(domain: cylJSBridgeURLRequestSerializationErrorDomain, code: NSURLErrorBadURL, userInfo: userInfo)
        }

        let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)

        let mutableHeaders = NSMutableDictionary()
        mutableHeaders.setValue("form-data; name=\"\(name)\"; filename=\"\(fileName)\"", forKey: "Content-Disposition")
        // [EN] A file without a type has no Content-Type header, as in the Objective-C version (a nil value was skipped).
        // [CN] 没有类型的文件不带 Content-Type 头，与 Objective-C 版本一致（nil 值被跳过）。
        if !mimeType.isEmpty {
            mutableHeaders.setValue(mimeType, forKey: "Content-Type")
        }

        let bodyPart = CYLJSBridgeHTTPBodyPart()
        bodyPart.stringEncoding = stringEncoding
        bodyPart.headers = mutableHeaders
        bodyPart.boundary = boundary
        bodyPart.body = fileURL
        bodyPart.bodyContentLength = (fileAttributes[.size] as? NSNumber)?.uint64Value ?? 0
        bodyStream.appendHTTPBodyPart(bodyPart)
    }

    @objc(appendPartWithInputStream:name:fileName:length:mimeType:)
    public func appendPart(with inputStream: InputStream?, name: String, fileName: String, length: Int64, mimeType: String) {
        let mutableHeaders = NSMutableDictionary()
        mutableHeaders.setValue("form-data; name=\"\(name)\"; filename=\"\(fileName)\"", forKey: "Content-Disposition")
        // [EN] A file without a type has no Content-Type header, as in the Objective-C version (a nil value was skipped).
        // [CN] 没有类型的文件不带 Content-Type 头，与 Objective-C 版本一致（nil 值被跳过）。
        if !mimeType.isEmpty {
            mutableHeaders.setValue(mimeType, forKey: "Content-Type")
        }

        let bodyPart = CYLJSBridgeHTTPBodyPart()
        bodyPart.stringEncoding = stringEncoding
        bodyPart.headers = mutableHeaders
        bodyPart.boundary = boundary
        bodyPart.body = inputStream

        bodyPart.bodyContentLength = UInt64(bitPattern: length)

        bodyStream.appendHTTPBodyPart(bodyPart)
    }

    @objc(appendPartWithFileData:name:fileName:mimeType:)
    public func appendPart(withFileData data: Data, name: String, fileName: String, mimeType: String) {
        let mutableHeaders = NSMutableDictionary()
        mutableHeaders.setValue("form-data; name=\"\(name)\"; filename=\"\(fileName)\"", forKey: "Content-Disposition")
        // [EN] A file without a type has no Content-Type header, as in the Objective-C version (a nil value was skipped).
        // [CN] 没有类型的文件不带 Content-Type 头，与 Objective-C 版本一致（nil 值被跳过）。
        if !mimeType.isEmpty {
            mutableHeaders.setValue(mimeType, forKey: "Content-Type")
        }

        appendPart(headers: mutableHeaders, body: data)
    }

    @objc(appendPartWithFormData:name:)
    public func appendPart(withForm data: Data, name: String) {
        let mutableHeaders = NSMutableDictionary()
        mutableHeaders.setValue("form-data; name=\"\(name)\"", forKey: "Content-Disposition")

        appendPart(headers: mutableHeaders, body: data)
    }

    @objc(appendPartWithHeaders:body:)
    public func appendPart(withHeaders headers: [String: String]?, body: Data) {
        appendPart(headers: headers.map { $0 as NSDictionary }, body: body)
    }

    // [EN] The headers stay an `NSDictionary` so the header order in the body (the order of `allKeys`) is the same as
    //      in the Objective-C implementation; a Swift `Dictionary` has a different order on every launch.
    // [CN] headers 保持为 `NSDictionary`，使 body 中 header 的顺序（即 `allKeys` 的顺序）与 Objective-C 实现一致；
    //      Swift `Dictionary` 每次启动的顺序都不同。
    private func appendPart(headers: NSDictionary?, body: Data) {
        let bodyPart = CYLJSBridgeHTTPBodyPart()
        bodyPart.stringEncoding = stringEncoding
        bodyPart.headers = headers
        bodyPart.boundary = boundary
        bodyPart.bodyContentLength = UInt64(body.count)
        bodyPart.body = body

        bodyStream.appendHTTPBodyPart(bodyPart)
    }

    @objc(throttleBandwidthWithPacketSize:delay:)
    public func throttleBandwidth(withPacketSize numberOfBytes: UInt, delay: TimeInterval) {
        bodyStream.numberOfBytesInPacket = numberOfBytes
        bodyStream.delay = delay
    }

    @objc(requestByFinalizingMultipartFormData)
    public func requestByFinalizingMultipartFormData() -> NSMutableURLRequest {
        if bodyStream.isEmpty {
            return request
        }

        // Reset the initial and final boundaries to ensure correct Content-Length
        bodyStream.setInitialAndFinalBoundaries()
        request.httpBodyStream = bodyStream

        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("\(bodyStream.contentLength)", forHTTPHeaderField: "Content-Length")

        return request
    }
}

// MARK: -

@objc(CYLJSBridgeMultipartBodyStream)
class CYLJSBridgeMultipartBodyStream: InputStream, StreamDelegate, NSCopying {

    var numberOfBytesInPacket: UInt = UInt(Int.max)
    var delay: TimeInterval = 0
    var inputStream: InputStream?

    private var stringEncoding: UInt
    private var httpBodyParts: [CYLJSBridgeHTTPBodyPart] = []
    private var httpBodyPartEnumerator: IndexingIterator<[CYLJSBridgeHTTPBodyPart]>?
    private var currentHTTPBodyPart: CYLJSBridgeHTTPBodyPart?
    private var outputStream: OutputStream?
    private var buffer: NSMutableData?

    // [EN] Storage for the `Stream` properties that Objective-C redeclared as readwrite and synthesized.
    // [CN] Objective-C 中重新声明为 readwrite 并 @synthesize 的 `Stream` 属性的存储。
    private weak var storedDelegate: StreamDelegate?
    private var storedStreamStatus: Stream.Status = .notOpen
    private var storedStreamError: Error?

    // [EN] `InputStream` has no plain `init()` in Swift; the abstract class ignores the empty data.
    // [CN] Swift 中 `InputStream` 没有无参 `init()`；抽象类会忽略这里的空数据。
    required init(stringEncoding encoding: UInt) {
        self.stringEncoding = encoding
        super.init(data: Data())
    }

    func setInitialAndFinalBoundaries() {
        if !httpBodyParts.isEmpty {
            for bodyPart in httpBodyParts {
                bodyPart.hasInitialBoundary = false
                bodyPart.hasFinalBoundary = false
            }

            httpBodyParts.first?.hasInitialBoundary = true
            httpBodyParts.last?.hasFinalBoundary = true
        }
    }

    func appendHTTPBodyPart(_ bodyPart: CYLJSBridgeHTTPBodyPart) {
        httpBodyParts.append(bodyPart)
    }

    var isEmpty: Bool {
        return httpBodyParts.isEmpty
    }

    // MARK: - NSInputStream

    override func read(_ buffer: UnsafeMutablePointer<UInt8>, maxLength length: Int) -> Int {
        if streamStatus == .closed {
            return 0
        }

        var totalNumberOfBytesRead = 0
        let packetLength = min(UInt(bitPattern: length), numberOfBytesInPacket)

        while UInt(bitPattern: totalNumberOfBytesRead) < packetLength {
            if let bodyPart = currentHTTPBodyPart, bodyPart.hasBytesAvailable {
                let maxLength = packetLength - UInt(bitPattern: totalNumberOfBytesRead)
                let numberOfBytesRead = bodyPart.read(buffer + totalNumberOfBytesRead, maxLength: Int(bitPattern: maxLength))
                if numberOfBytesRead == -1 {
                    storedStreamError = bodyPart.inputStream.streamError
                    break
                } else {
                    totalNumberOfBytesRead += numberOfBytesRead

                    if delay > 0.0 {
                        Thread.sleep(forTimeInterval: delay)
                    }
                }
            } else {
                currentHTTPBodyPart = httpBodyPartEnumerator?.next()
                if currentHTTPBodyPart == nil {
                    break
                }
            }
        }

        return totalNumberOfBytesRead
    }

    override func getBuffer(_ buffer: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>, length len: UnsafeMutablePointer<Int>) -> Bool {
        return false
    }

    override var hasBytesAvailable: Bool {
        return streamStatus == .open
    }

    // MARK: - NSStream

    override func open() {
        if streamStatus == .open {
            return
        }

        storedStreamStatus = .open

        setInitialAndFinalBoundaries()
        httpBodyPartEnumerator = httpBodyParts.makeIterator()
    }

    override func close() {
        storedStreamStatus = .closed
    }

    override var streamStatus: Stream.Status {
        return storedStreamStatus
    }

    override var streamError: Error? {
        return storedStreamError
    }

    override var delegate: StreamDelegate? {
        get { return storedDelegate }
        set { storedDelegate = newValue }
    }

    override func property(forKey key: Stream.PropertyKey) -> Any? {
        return nil
    }

    override func setProperty(_ property: Any?, forKey key: Stream.PropertyKey) -> Bool {
        return false
    }

    override func schedule(in aRunLoop: RunLoop, forMode mode: RunLoop.Mode) {}

    override func remove(from aRunLoop: RunLoop, forMode mode: RunLoop.Mode) {}

    var contentLength: UInt64 {
        var length: UInt64 = 0
        for bodyPart in httpBodyParts {
            length += bodyPart.contentLength
        }

        return length
    }

    // MARK: - Undocumented CFReadStream Bridged Methods

    @objc(_scheduleInCFRunLoop:forMode:)
    func cylScheduleInCFRunLoop(_ aRunLoop: CFRunLoop, forMode aMode: CFString) {}

    @objc(_unscheduleFromCFRunLoop:forMode:)
    func cylUnscheduleFromCFRunLoop(_ aRunLoop: CFRunLoop, forMode aMode: CFString) {}

    @objc(_setCFClientFlags:callback:context:)
    func cylSetCFClientFlags(_ inFlags: CFOptionFlags,
                             callback inCallback: CFReadStreamClientCallBack?,
                             context inContext: UnsafeMutablePointer<CFStreamClientContext>?) -> Bool {
        return false
    }

    // MARK: - NSCopying

    func copy(with zone: NSZone? = nil) -> Any {
        let bodyStreamCopy = type(of: self).init(stringEncoding: stringEncoding)

        for bodyPart in httpBodyParts {
            if let bodyPartCopy = bodyPart.copy() as? CYLJSBridgeHTTPBodyPart {
                bodyStreamCopy.appendHTTPBodyPart(bodyPartCopy)
            }
        }

        bodyStreamCopy.setInitialAndFinalBoundaries()

        return bodyStreamCopy
    }
}

// MARK: -

private enum CYLJSBridgeHTTPBodyPartReadPhase: Int {
    case encapsulationBoundaryPhase = 1
    case headerPhase = 2
    case bodyPhase = 3
    case finalBoundaryPhase = 4
}

@objc(CYLJSBridgeHTTPBodyPart)
class CYLJSBridgeHTTPBodyPart: NSObject, NSCopying {

    var stringEncoding: UInt = 0
    var headers: NSDictionary?
    var boundary: String = ""
    var body: Any?
    var bodyContentLength: UInt64 = 0

    var hasInitialBoundary = false
    var hasFinalBoundary = false

    // [EN] nil is the zero value the Objective-C ivar started with: the first transition (in `init`) then enters
    //      the encapsulation boundary phase.
    // [CN] nil 对应 Objective-C ivar 的初始值 0：`init` 中的第一次状态迁移由此进入 encapsulation boundary 阶段。
    private var phase: CYLJSBridgeHTTPBodyPartReadPhase?
    private var storedInputStream: InputStream?
    private var phaseReadOffset: UInt64 = 0

    required override init() {
        super.init()

        transitionToNextPhase()
    }

    deinit {
        if let stream = storedInputStream {
            stream.close()
            storedInputStream = nil
        }
    }

    var inputStream: InputStream {
        get {
            if let stream = storedInputStream {
                return stream
            }

            let stream: InputStream
            if let data = body as? Data {
                stream = InputStream(data: data)
            } else if let url = body as? URL, let urlStream = InputStream(url: url) {
                stream = urlStream
            } else if let bodyStream = body as? InputStream {
                stream = bodyStream
            } else {
                stream = InputStream(data: Data())
            }
            storedInputStream = stream

            return stream
        }
        set {
            storedInputStream = newValue
        }
    }

    private func stringForHeaders() -> String {
        var headerString = ""
        if let headers = headers {
            for field in headers.allKeys {
                headerString += "\(cylJSBridgeDescription(field) ?? "(null)"): \(cylJSBridgeDescription(headers.object(forKey: field)) ?? "(null)")\(cylJSBridgeMultipartFormCRLF)"
            }
        }
        headerString += cylJSBridgeMultipartFormCRLF

        return headerString
    }

    var contentLength: UInt64 {
        var length: UInt64 = 0

        let encapsulationBoundaryData = cylJSBridgeData(from: hasInitialBoundary ? cylJSBridgeMultipartFormInitialBoundary(boundary) : cylJSBridgeMultipartFormEncapsulationBoundary(boundary), encoding: stringEncoding)
        length += UInt64(encapsulationBoundaryData.count)

        let headersData = cylJSBridgeData(from: stringForHeaders(), encoding: stringEncoding)
        length += UInt64(headersData.count)

        length += bodyContentLength

        let closingBoundaryData = hasFinalBoundary ? cylJSBridgeData(from: cylJSBridgeMultipartFormFinalBoundary(boundary), encoding: stringEncoding) : Data()
        length += UInt64(closingBoundaryData.count)

        return length
    }

    var hasBytesAvailable: Bool {
        // Allows `read:maxLength:` to be called again if `CYLJSBridgeMultipartFormFinalBoundary` doesn't fit into the available buffer
        if phase == .finalBoundaryPhase {
            return true
        }

        switch inputStream.streamStatus {
        case .notOpen, .opening, .open, .reading, .writing:
            return true
        case .atEnd, .closed, .error:
            return false
        @unknown default:
            return false
        }
    }

    func read(_ buffer: UnsafeMutablePointer<UInt8>, maxLength length: Int) -> Int {
        var totalNumberOfBytesRead = 0

        if phase == .encapsulationBoundaryPhase {
            let encapsulationBoundaryData = cylJSBridgeData(from: hasInitialBoundary ? cylJSBridgeMultipartFormInitialBoundary(boundary) : cylJSBridgeMultipartFormEncapsulationBoundary(boundary), encoding: stringEncoding)
            totalNumberOfBytesRead += readData(encapsulationBoundaryData, into: buffer + totalNumberOfBytesRead, maxLength: length - totalNumberOfBytesRead)
        }

        if phase == .headerPhase {
            let headersData = cylJSBridgeData(from: stringForHeaders(), encoding: stringEncoding)
            totalNumberOfBytesRead += readData(headersData, into: buffer + totalNumberOfBytesRead, maxLength: length - totalNumberOfBytesRead)
        }

        if phase == .bodyPhase {
            var numberOfBytesRead = 0

            numberOfBytesRead = inputStream.read(buffer + totalNumberOfBytesRead, maxLength: length - totalNumberOfBytesRead)
            if numberOfBytesRead == -1 {
                return -1
            } else {
                totalNumberOfBytesRead += numberOfBytesRead

                if inputStream.streamStatus.rawValue >= Stream.Status.atEnd.rawValue {
                    transitionToNextPhase()
                }
            }
        }

        if phase == .finalBoundaryPhase {
            let closingBoundaryData = hasFinalBoundary ? cylJSBridgeData(from: cylJSBridgeMultipartFormFinalBoundary(boundary), encoding: stringEncoding) : Data()
            totalNumberOfBytesRead += readData(closingBoundaryData, into: buffer + totalNumberOfBytesRead, maxLength: length - totalNumberOfBytesRead)
        }

        return totalNumberOfBytesRead
    }

    private func readData(_ data: Data, into buffer: UnsafeMutablePointer<UInt8>, maxLength length: Int) -> Int {
        let location = Int(phaseReadOffset)
        let rangeLength = min(data.count - location, length)
        if rangeLength > 0 {
            (data as NSData).getBytes(buffer, range: NSRange(location: location, length: rangeLength))
        }

        phaseReadOffset += UInt64(max(rangeLength, 0))

        if Int(phaseReadOffset) >= data.count {
            transitionToNextPhase()
        }

        return max(rangeLength, 0)
    }

    @discardableResult
    private func transitionToNextPhase() -> Bool {
        // [EN] The phase changes on the thread that reads the stream (URLSession reads a body stream from one thread
        //      at a time). Before, a background reader hopped to the main thread with `main.sync` here (inherited
        //      from AFNetworking): with the main thread waiting for that reader, both stopped for ever. The part's
        //      input stream is only read with `read`, which needs no run loop, so it is not scheduled either.
        // [CN] 阶段切换在读取流的线程上进行（URLSession 同一时刻只在一个线程上读取 body 流）。此前后台读取线程在此处用
        //      `main.sync` 切到主线程（沿袭自 AFNetworking）：若主线程正在等待该读取线程，两者会永久停住。
        //      分段的输入流只通过 `read` 读取，不需要 run loop，因此也不再 schedule。
        switch phase {
        case .encapsulationBoundaryPhase?:
            phase = .headerPhase
        case .headerPhase?:
            inputStream.open()
            phase = .bodyPhase
        case .bodyPhase?:
            inputStream.close()
            phase = .finalBoundaryPhase
        case .finalBoundaryPhase?, nil:
            phase = .encapsulationBoundaryPhase
        }
        phaseReadOffset = 0

        return true
    }

    // MARK: - NSCopying

    func copy(with zone: NSZone? = nil) -> Any {
        let bodyPart = type(of: self).init()

        bodyPart.stringEncoding = stringEncoding
        bodyPart.headers = headers
        bodyPart.bodyContentLength = bodyContentLength
        bodyPart.body = body
        bodyPart.boundary = boundary

        return bodyPart
    }
}
