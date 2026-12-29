//
//  CYLJSBridgeLogger.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/24.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

@objc(CYLJSBridgeLogger)
public class CYLJSBridgeLogger: NSObject {

    @objc(log:module:method:data:)
    public class func log(_ prefix: String?, module: String?, method: String?, data: Any?) {
        #if DEBUG
        let str: String
        if let string = data as? String {
            str = string
        } else {
            str = CYLJSBridgeJSExecutor.serialize(withJsonObject: data, pretty: true)
        }

        let prefixText = prefix ?? "(null)"
        let moduleText = module ?? "(null)"
        let methodText = method ?? "(null)"
        let nsString = str as NSString
        if nsString.length > 500 {
            NSLog("CYLJSBridge %@ %@.%@: %@ [...]", prefixText, moduleText, methodText, nsString.substring(to: 500))
        } else {
            NSLog("CYLJSBridge %@ %@.%@: %@", prefixText, moduleText, methodText, str)
        }
        #endif
    }
}
