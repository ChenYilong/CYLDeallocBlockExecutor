//
//  CYLJSBridgeFormDataFile.swift
//  CYLWebViewController
//
//  Created by karos li on 2020/6/20.
//

import Foundation

// [EN] One file entry of a JavaScript `FormData` object, as sent over the bridge.
// [CN] JavaScript `FormData` 对象中的一个文件条目（经由 bridge 传递）。
@objc(CYLJSBridgeFormDataFile)
public class CYLJSBridgeFormDataFile: NSObject {

    @objc public var key: String = ""
    @objc public var fileName: String = ""
    @objc public var lastModified: UInt = 0
    @objc public var size: UInt = 0
    @objc public var type: String = ""
    @objc public var data: Data = Data()
}
