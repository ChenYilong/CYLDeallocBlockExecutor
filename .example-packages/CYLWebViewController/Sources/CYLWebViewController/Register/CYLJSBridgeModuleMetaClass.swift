//
//  CYLJSBridgeModuleMetaClass.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/22.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

/**
 [EN] Creates a one-to-one meta class for a registered module; the meta class describes the module's properties and
 behaviour.
 [CN] 用于为注册的模块创建一对一的元类，元类用于描述模块的属性和行为
 */
@objc(CYLJSBridgeModuleMetaClass)
public class CYLJSBridgeModuleMetaClass: NSObject {

    @objc public private(set) var moduleName: String
    @objc public private(set) var moduleClass: AnyClass
    @objc public private(set) var isSingleton: Bool
    @objc public private(set) var context: Any?

    @objc(initWithModuleName:moduleClass:isSingleton:)
    public convenience init(moduleName: String, moduleClass: AnyClass, isSingleton: Bool) {
        self.init(moduleName: moduleName, moduleClass: moduleClass, isSingleton: isSingleton, context: nil)
    }

    @objc(initWithModuleName:moduleClass:isSingleton:context:)
    public init(moduleName: String, moduleClass: AnyClass, isSingleton: Bool, context: Any?) {
        self.moduleName = moduleName
        self.moduleClass = moduleClass
        self.isSingleton = isSingleton
        self.context = context
        super.init()
    }
}
