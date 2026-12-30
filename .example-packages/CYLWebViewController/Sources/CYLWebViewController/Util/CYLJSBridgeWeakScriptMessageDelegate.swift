//
//  CYLJSBridgeWeakScriptMessageDelegate.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/23.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import WebKit

@objc(CYLJSBridgeWeakScriptMessageDelegate)
public class CYLJSBridgeWeakScriptMessageDelegate: NSObject, WKScriptMessageHandler {

    @objc public private(set) weak var scriptDelegate: WKScriptMessageHandler?

    @objc(initWithDelegate:)
    public init(delegate scriptDelegate: WKScriptMessageHandler) {
        self.scriptDelegate = scriptDelegate
        super.init()
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        scriptDelegate?.userContentController(userContentController, didReceive: message)
    }
}
