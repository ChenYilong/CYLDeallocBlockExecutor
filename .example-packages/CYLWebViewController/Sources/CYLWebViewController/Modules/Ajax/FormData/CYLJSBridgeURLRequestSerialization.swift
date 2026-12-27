//
//  CYLJSBridgeURLRequestSerialization.swift
//  CYLWebViewController
//
//  Created by karos li on 2019/9/24.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

// [EN] `-description` of a value as Objective-C sees it (a Swift `Bool` bridges to `NSNumber`, so it prints "1", not "true").
// [CN] 按 Objective-C 的方式取值的 `-description`（Swift `Bool` 会桥接为 `NSNumber`，输出 "1" 而不是 "true"）。
func cylJSBridgeDescription(_ value: Any?) -> String? {
    guard let value = value else {
        return nil
    }
    if let string = value as? String {
        return string
    }
    if let object = value as? NSObject {
        return object.description
    }
    return String(describing: value)
}

/**
 Returns a percent-escaped string following RFC 3986 for a query string key or value.
 RFC 3986 states that the following characters are "reserved" characters.
 - General Delimiters: ":", "#", "[", "]", "@", "?", "/"
 - Sub-Delimiters: "!", "$", "&", "'", "(", ")", "*", "+", ",", ";", "="

 In RFC 3986 - Section 3.4, it states that the "?" and "/" characters should not be escaped to allow
 query strings to include a URL. Therefore, all "reserved" characters with the exception of "?" and "/"
 should be percent-escaped in the query string.
 - parameter string: The string to be percent-escaped.
 - returns: The percent-escaped string.
 */
func cylJSBridgePercentEscapedStringFromString(_ string: String?) -> String {
    let charactersGeneralDelimitersToEncode = ":#[]@" // does not include "?" or "/" due to RFC 3986 - Section 3.4
    let charactersSubDelimitersToEncode = "!$&'()*+,;="

    var allowedCharacterSet = CharacterSet.urlQueryAllowed
    allowedCharacterSet.remove(charactersIn: charactersGeneralDelimitersToEncode + charactersSubDelimitersToEncode)

    // FIXME: https://github.com/AFNetworking/AFNetworking/pull/3028
    // return [string stringByAddingPercentEncodingWithAllowedCharacters:allowedCharacterSet];

    let batchSize = 50

    // [EN] A nil string gives "" (messaging nil in Objective-C left the loop untouched).
    // [CN] string 为 nil 时返回 ""（Objective-C 中向 nil 发消息，循环不会执行）。
    let source = (string ?? "") as NSString
    var index = 0
    var escaped = ""

    while index < source.length {
        let length = min(source.length - index, batchSize)
        var range = NSRange(location: index, length: length)

        // To avoid breaking up character sequences such as 👴🏻👮🏽
        range = source.rangeOfComposedCharacterSequences(for: range)

        let substring = source.substring(with: range)
        // [EN] `addingPercentEncoding` returns nil for a broken surrogate pair; Objective-C raised on appending nil, here the batch is skipped.
        // [CN] 遇到损坏的代理对时 `addingPercentEncoding` 返回 nil；Objective-C 追加 nil 会抛异常，这里跳过该批次。
        if let encoded = substring.addingPercentEncoding(withAllowedCharacters: allowedCharacterSet) {
            escaped += encoded
        }

        index += range.length
    }

    return escaped
}

final class CYLJSBridgeQueryStringPair: NSObject {
    var field: Any?
    var value: Any?

    init(field: Any?, value: Any?) {
        self.field = field
        self.value = value
        super.init()
    }

    func urlEncodedStringValue() -> String {
        if value == nil || value is NSNull {
            return cylJSBridgePercentEscapedStringFromString(cylJSBridgeDescription(field))
        } else {
            return "\(cylJSBridgePercentEscapedStringFromString(cylJSBridgeDescription(field)))=\(cylJSBridgePercentEscapedStringFromString(cylJSBridgeDescription(value)))"
        }
    }
}

func cylJSBridgeQueryStringFromParameters(_ parameters: [AnyHashable: Any]) -> String {
    var mutablePairs: [String] = []
    for pair in cylJSBridgeQueryStringPairsFromDictionary(parameters) {
        mutablePairs.append(pair.urlEncodedStringValue())
    }

    return mutablePairs.joined(separator: "&")
}

func cylJSBridgeQueryStringPairsFromDictionary(_ dictionary: [AnyHashable: Any]) -> [CYLJSBridgeQueryStringPair] {
    return cylJSBridgeQueryStringPairsFromKeyAndValue(nil, dictionary as NSDictionary)
}

func cylJSBridgeQueryStringPairsFromKeyAndValue(_ key: Any?, _ value: Any?) -> [CYLJSBridgeQueryStringPair] {
    var mutableQueryStringComponents: [CYLJSBridgeQueryStringPair] = []

    let sortDescriptor = NSSortDescriptor(key: "description", ascending: true, selector: #selector(NSString.compare(_:)))

    // [EN] `%@` prints "(null)" for nil, as `+[NSString stringWithFormat:]` did.
    // [CN] 与 `+[NSString stringWithFormat:]` 一致，nil 用 `%@` 输出 "(null)"。
    func format(_ object: Any?) -> String {
        return cylJSBridgeDescription(object) ?? "(null)"
    }

    if let dictionary = value as? NSDictionary {
        // Sort dictionary keys to ensure consistent ordering in query string, which is important when deserializing potentially ambiguous sequences, such as an array of dictionaries
        for nestedKey in (dictionary.allKeys as NSArray).sortedArray(using: [sortDescriptor]) {
            if let nestedValue = dictionary.object(forKey: nestedKey) {
                let nextKey: Any = key != nil ? "\(format(key))[\(format(nestedKey))]" : nestedKey
                mutableQueryStringComponents.append(contentsOf: cylJSBridgeQueryStringPairsFromKeyAndValue(nextKey, nestedValue))
            }
        }
    } else if let array = value as? NSArray {
        for nestedValue in array {
            mutableQueryStringComponents.append(contentsOf: cylJSBridgeQueryStringPairsFromKeyAndValue("\(format(key))[]", nestedValue))
        }
    } else if let set = value as? NSSet {
        for obj in set.sortedArray(using: [sortDescriptor]) {
            mutableQueryStringComponents.append(contentsOf: cylJSBridgeQueryStringPairsFromKeyAndValue(key, obj))
        }
    } else {
        mutableQueryStringComponents.append(CYLJSBridgeQueryStringPair(field: key, value: value))
    }

    return mutableQueryStringComponents
}

@objc(CYLJSBridgeURLRequestSerialization)
public class CYLJSBridgeURLRequestSerialization: NSObject {

    @objc(multipartFormRequestWithRequest:parameters:constructingBodyWithBlock:error:)
    public func multipartFormRequest(with mutableRequest: NSMutableURLRequest,
                                     parameters: [AnyHashable: Any]?,
                                     constructingBodyWith block: ((CYLJSBridgeMultipartFormData) -> Void)?,
                                     error: NSErrorPointer) {
        assert(mutableRequest.httpMethod != "GET" && mutableRequest.httpMethod != "HEAD")

        let formData = CYLJSBridgeStreamingMultipartFormData(urlRequest: mutableRequest, stringEncoding: String.Encoding.utf8.rawValue)

        if let parameters = parameters {
            for pair in cylJSBridgeQueryStringPairsFromDictionary(parameters) {
                var data: Data?
                if let value = pair.value as? Data {
                    data = value
                } else if pair.value is NSNull {
                    data = Data()
                } else {
                    data = cylJSBridgeDescription(pair.value)?.data(using: .utf8)
                }

                if let data = data {
                    formData.appendPart(withForm: data, name: cylJSBridgeDescription(pair.field) ?? "")
                }
            }
        }

        if let block = block {
            block(formData)
        }

        _ = formData.requestByFinalizingMultipartFormData()
    }
}
