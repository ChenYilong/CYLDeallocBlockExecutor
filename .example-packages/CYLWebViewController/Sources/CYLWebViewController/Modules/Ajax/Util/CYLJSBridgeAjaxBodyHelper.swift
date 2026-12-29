//
//  CYLJSBridgeAjaxBodyHelper.swift
//  CYLWebViewController
//
//  Created by karos li on 2020/7/9.
//  Copyright © 2020 karosli. All rights reserved.
//

import Foundation

@objc(CYLJSBridgeAjaxBodyHelper)
public class CYLJSBridgeAjaxBodyHelper: NSObject {

    /**

     type BodyType = "String" | "Blob" | "FormData" | "ArrayBuffer";
     type FormEnctype = "application/x-www-form-urlencoded" | "text/plain" | "multipart/form-data" | string;

     {
        // [EN] unique id of the request
        // [CN] 请求唯一id
        requestId,
        // [EN] the current href url
        // [CN] 当前 href url
        requestHref,
        // [EN] the request url
        // [CN] 请求 Url
        requestUrl,
        // [EN] the body type
        // [CN] body 类型
        bodyType
        // [EN] the form encoding type
        // [CN] 表单编码类型
        formEnctype
        // [EN] the body value
        // [CN] body 具体值
        value
    }
    */
    @objc(setBodyRequest:toRequest:)
    public class func setBodyRequest(_ bodyRequest: [String: Any], to request: NSMutableURLRequest) {
        var data: Data?
        let bodyType = bodyRequest["bodyType"] as? String
        let formEnctype = bodyRequest["formEnctype"] as? String
        guard let value = bodyRequest["value"] else {
            return
        }

        if bodyType == "Blob" {
            data = dataFromBase64(value)
        } else if bodyType == "ArrayBuffer" {
            data = dataFromBase64(value)
        } else if bodyType == "FormData" {
            setFormData(value, formEnctype: formEnctype, to: request)
            return
        } else { // String
            // FIX: issue #81
            // [EN] The body may also be a JSON array or a number; assigning it as NSData crashed (-[__NSArrayM bytes]).
            // [CN] body 也可能是 JSON 数组或数字，不能直接当作 NSData 赋值（-[__NSArrayM bytes] 崩溃）。
            if value is NSDictionary || value is NSArray {
                // application/json
                data = JSONSerialization.isValidJSONObject(value) ? (try? JSONSerialization.data(withJSONObject: value, options: [])) : nil
            } else if let string = value as? String {
                // application/x-www-form-urlencoded
                // name1=value1&name2=value2
                data = string.data(using: .utf8)
            } else if let number = value as? NSNumber {
                data = number.stringValue.data(using: .utf8)
            } else if let bodyData = value as? Data {
                data = bodyData
            }
        }

        request.httpBody = data
    }

    private class func dataFromBase64(_ base64Value: Any?) -> Data? {
        guard let base64 = base64Value as? String else {
            return Data()
        }

        // data:image/png;base64,iVBORw0...
        let components = base64.components(separatedBy: ",")

        let splitBase64: NSString
        if components.count == 2 {
            splitBase64 = components[1] as NSString
        } else {
            splitBase64 = base64 as NSString
        }

        // [EN] Pad to a multiple of 4 (the old code padded wrongly when length % 4 was 1 or 3).
        // [CN] 补齐到 4 的倍数（原实现对长度余 1、3 的字符串补错）。
        let paddedLength = splitBase64.length + (4 - splitBase64.length % 4) % 4
        let fixBase64 = splitBase64.padding(toLength: paddedLength, withPad: "=", startingAt: 0)
        let data = Data(base64Encoded: fixBase64, options: .ignoreUnknownCharacters)

        return data
    }

    private class func setFormData(_ formDataValue: Any, formEnctype: String?, to request: NSMutableURLRequest) {
        //     type FormEnctype = "application/x-www-form-urlencoded" | "text/plain" | "multipart/form-data" | string;

        // [EN] A value that is not a dictionary is handled as an empty form (Objective-C raised an exception there).
        // [CN] value 不是字典时按空表单处理（Objective-C 在此处会抛异常）。
        let formDataJson = formDataValue as? NSDictionary
        let fileKeys = formDataJson?["fileKeys"] as? NSArray
        let formData = formDataJson?["formData"] as? NSArray
        // [EN] An `NSMutableDictionary`, so `allKeys` has the same order as in the Objective-C implementation.
        // [CN] 使用 `NSMutableDictionary`，使 `allKeys` 的顺序与 Objective-C 实现一致。
        let params = NSMutableDictionary()
        // [EN] The fields in the page's order, repeated names included (`params` keeps only the last value of a name).
        // [CN] 按页面顺序保存的字段，包括重复的名称（`params` 对同名字段只保留最后一个值）。
        var orderedFields: [(String, Any)] = []
        var fileDatas: [CYLJSBridgeFormDataFile] = []

        for item in formData ?? [] {
            guard let pair = item as? NSArray, pair.count >= 2 else {
                continue
            }

            guard let key = pair[0] as? String else {
                continue
            }
            // [EN] true means a file is stored under this key
            // [CN] 说明存储的是个文件数据
            if fileKeys?.contains(key) == true {
                let fileJson = pair[1] as? NSDictionary
                let fileData = CYLJSBridgeFormDataFile()
                fileData.key = key
                fileData.size = (fileJson?["size"] as? NSNumber)?.uintValue ?? 0
                fileData.type = (fileJson?["type"] as? String) ?? ""

                if let name = fileJson?["name"] as? String, (name as NSString).length > 0 {
                    fileData.fileName = name
                } else {
                    fileData.fileName = fileData.key
                }
                if let lastModified = fileJson?["lastModified"] as? NSNumber, lastModified.uintValue > 0 {
                    fileData.lastModified = lastModified.uintValue
                }

                if formEnctype == "multipart/form-data" {
                    if let base64 = fileJson?["data"] as? String {
                        if let byteData = dataFromBase64(base64) {
                            fileData.data = byteData
                        }
                    }

                    fileDatas.append(fileData)
                } else {
                    params[key] = fileData.fileName
                    orderedFields.append((key, fileData.fileName))
                }
            } else {
                params[key] = pair[1]
                orderedFields.append((key, pair[1]))
            }
        }

        if formEnctype == "multipart/form-data" {
            let serializer = urlRequestSerialization
            serializer.multipartFormRequest(with: request, parameters: params as? [AnyHashable: Any], constructingBodyWith: { formData in
                for fileData in fileDatas {
                    formData.appendPart(withFileData: fileData.data, name: fileData.key, fileName: fileData.fileName, mimeType: fileData.type)
                }
            }, error: nil)
        } else if formEnctype == "text/plain" {
            let string = orderedFields
                .map { "\(percentEscapedString(from: $0.0))=\(percentEscapedString(from: cylJSBridgeDescription($0.1)))" }
                .joined(separator: "\r\n")

            let data = string.data(using: .utf8)
            request.httpBody = data
        } else { // application/x-www-form-urlencoded
            let string = orderedFields
                .map { "\(percentEscapedString(from: $0.0))=\(percentEscapedString(from: cylJSBridgeDescription($0.1)))" }
                .joined(separator: "&")

            let data = string.data(using: .utf8)
            request.httpBody = data
        }
    }

    /**
     [EN] Modelled on AFNetworking.
     [CN] 参考AFN

     Returns a percent-escaped string following RFC 3986 for a query string key or value.
     RFC 3986 states that the following characters are "reserved" characters.
        - General Delimiters: ":", "#", "[", "]", "@", "?", "/"
        - Sub-Delimiters: "!", "$", "&", "'", "(", ")", "*", "+", ",", ";", "="

     In RFC 3986 - Section 3.4, it states that the "?" and "/" characters should not be escaped to allow
     query strings to include a URL. Therefore, all "reserved" characters with the exception of "?" and "/"
     should be percent-escaped in the query string.
        - parameter string: The string to be percent-escaped.
        - returns: The percent-escaped string.

     [EN] The body of this method was a second copy of `CYLJSBridgePercentEscapedStringFromString`; it now calls
          that one function (CYLJSBridgeURLRequestSerialization.swift).
     [CN] 此方法原先是 `CYLJSBridgePercentEscapedStringFromString` 的另一份拷贝；现在直接调用该函数
          （CYLJSBridgeURLRequestSerialization.swift）。
     */
    private class func percentEscapedString(from string: String?) -> String {
        return cylJSBridgePercentEscapedStringFromString(string)
    }

    // MARK: - CYLJSBridgeURLRequestSerialization

    private static let urlRequestSerialization = CYLJSBridgeURLRequestSerialization()
}
