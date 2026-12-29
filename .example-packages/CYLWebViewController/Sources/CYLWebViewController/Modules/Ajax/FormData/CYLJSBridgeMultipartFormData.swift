//
//  CYLJSBridgeMultipartFormData.swift
//  CYLWebViewController
//
//  Created by karos li on 2019/9/24.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

/**
 The `AFMultipartFormData` protocol defines the methods supported by the parameter in the block argument of `AFHTTPRequestSerializer -multipartFormRequestWithMethod:URLString:parameters:constructingBodyWithBlock:`.
 */
@objc public protocol CYLJSBridgeMultipartFormData {

    /**
     Appends the HTTP header `Content-Disposition: file; filename=#{generated filename}; name=#{name}"` and `Content-Type: #{generated mimeType}`, followed by the encoded file data and the multipart form boundary.

     The filename and MIME type for this data in the form will be automatically generated, using the last path component of the `fileURL` and system associated MIME type for the `fileURL` extension, respectively.

     - Parameter fileURL: The URL corresponding to the file whose content will be appended to the form.
     - Parameter name: The name to be associated with the specified data.
     - Throws: An `NSError` object that describes the problem if the file data could not be appended
       (Objective-C: returns `NO` and fills `error`).
     */
    @objc(appendPartWithFileURL:name:error:)
    func appendPart(withFileURL fileURL: URL, name: String) throws

    /**
     Appends the HTTP header `Content-Disposition: file; filename=#{filename}; name=#{name}"` and `Content-Type: #{mimeType}`, followed by the encoded file data and the multipart form boundary.

     - Parameter fileURL: The URL corresponding to the file whose content will be appended to the form.
     - Parameter name: The name to be associated with the specified data.
     - Parameter fileName: The file name to be used in the `Content-Disposition` header.
     - Parameter mimeType: The declared MIME type of the file data.
     - Throws: An `NSError` object that describes the problem if the file data could not be appended
       (Objective-C: returns `NO` and fills `error`).
     */
    @objc(appendPartWithFileURL:name:fileName:mimeType:error:)
    func appendPart(withFileURL fileURL: URL, name: String, fileName: String, mimeType: String) throws

    /**
     Appends the HTTP header `Content-Disposition: file; filename=#{filename}; name=#{name}"` and `Content-Type: #{mimeType}`, followed by the data from the input stream and the multipart form boundary.

     - Parameter inputStream: The input stream to be appended to the form data
     - Parameter name: The name to be associated with the specified input stream.
     - Parameter fileName: The filename to be associated with the specified input stream.
     - Parameter length: The length of the specified input stream in bytes.
     - Parameter mimeType: The MIME type of the specified data. (For example, the MIME type for a JPEG image is image/jpeg.) For a list of valid MIME types, see http://www.iana.org/assignments/media-types/.
     */
    @objc(appendPartWithInputStream:name:fileName:length:mimeType:)
    func appendPart(with inputStream: InputStream?, name: String, fileName: String, length: Int64, mimeType: String)

    /**
     Appends the HTTP header `Content-Disposition: file; filename=#{filename}; name=#{name}"` and `Content-Type: #{mimeType}`, followed by the encoded file data and the multipart form boundary.

     - Parameter data: The data to be encoded and appended to the form data.
     - Parameter name: The name to be associated with the specified data.
     - Parameter fileName: The filename to be associated with the specified data.
     - Parameter mimeType: The MIME type of the specified data. (For example, the MIME type for a JPEG image is image/jpeg.) For a list of valid MIME types, see http://www.iana.org/assignments/media-types/.
     */
    @objc(appendPartWithFileData:name:fileName:mimeType:)
    func appendPart(withFileData data: Data, name: String, fileName: String, mimeType: String)

    /**
     Appends the HTTP headers `Content-Disposition: form-data; name=#{name}"`, followed by the encoded data and the multipart form boundary.

     - Parameter data: The data to be encoded and appended to the form data.
     - Parameter name: The name to be associated with the specified data.
     */
    @objc(appendPartWithFormData:name:)
    func appendPart(withForm data: Data, name: String)

    /**
     Appends HTTP headers, followed by the encoded data and the multipart form boundary.

     - Parameter headers: The HTTP headers to be appended to the form data.
     - Parameter body: The data to be encoded and appended to the form data.
     */
    @objc(appendPartWithHeaders:body:)
    func appendPart(withHeaders headers: [String: String]?, body: Data)

    /**
     Throttles request bandwidth by limiting the packet size and adding a delay for each chunk read from the upload stream.

     When uploading over a 3G or EDGE connection, requests may fail with "request body stream exhausted". Setting a maximum packet size and delay according to the recommended values (`kAFUploadStream3GSuggestedPacketSize` and `kAFUploadStream3GSuggestedDelay`) lowers the risk of the input stream exceeding its allocated bandwidth. Unfortunately, there is no definite way to distinguish between a 3G, EDGE, or LTE connection over `NSURLConnection`. As such, it is not recommended that you throttle bandwidth based solely on network reachability. Instead, you should consider checking for the "request body stream exhausted" in a failure block, and then retrying the request with throttled bandwidth.

     - Parameter numberOfBytes: Maximum packet size, in number of bytes. The default packet size for an input stream is 16kb.
     - Parameter delay: Duration of delay each time a packet is read. By default, no delay is set.
     */
    @objc(throttleBandwidthWithPacketSize:delay:)
    func throttleBandwidth(withPacketSize numberOfBytes: UInt, delay: TimeInterval)
}
