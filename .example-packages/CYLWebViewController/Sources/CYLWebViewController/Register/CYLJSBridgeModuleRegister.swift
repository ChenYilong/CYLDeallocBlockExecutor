//
//  CYLJSBridgeModuleRegister.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/22.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import ObjectiveC

@objc public protocol CYLJSBridgeModule: NSObjectProtocol {

    // [EN] The module name.
    // [CN] 配置模块名
    static func moduleName() -> String

    // [EN] Whether the module is a singleton.
    // [CN] 是否是单例模块
    @objc optional static func isSingleton() -> Bool

    /**
     [EN] Method call mapping. Only one level is mapped, never recursively: a method of module a is mapped to module b,
     and is not mapped again to module c.
     Use cases:
     1. Only one module was defined at first, and it is split into modules later.
     2. The modules were planned badly at first, and are put in order later.

     Example: this module's `method` is mapped to module b's `method`
     @objc class func methodInvokeMapper() -> [String: String] {
        return ["method": "b.method"]
     }

     - Returns: the mapping dictionary

     [CN] 方法调用映射。只做一层映射，不会递归处理。即只会把 a 模块的方法映射到 b 模块里，不会又继续映射到 c 模块里。
     适用场景：
     1、前期只定义了一个模块，后期想要分模块
     2、前期模块规划混乱，后期想要治理模块

     例子：本模块的 method 方法，会被映射到 b 模块的 method 方法
     @objc class func methodInvokeMapper() -> [String: String] {
        return ["method": "b.method"]
     }
     */
    @objc optional static func methodInvokeMapper() -> [String: String]

    // [EN] Module initialization, for APIs that need the outside environment. Objective-C declared the optional
    //      `- (instancetype)initWithEngine:(CYLJSBridgeEngine *)engine context:(id)context;` here. A Swift `@objc`
    //      protocol cannot have an optional initializer, so a module declares it itself with the same selector:
    //      `@objc(initWithEngine:context:) public required init(engine: CYLJSBridgeEngine, context: Any?)`;
    //      CYLJSBridgeModuleRegister finds it by selector at run time.
    // [CN] 模块初始化，适合用于需要借助外部环境才能调用 API 的场景。Objective-C 在此声明了可选的
    //      `- (instancetype)initWithEngine:(CYLJSBridgeEngine *)engine context:(id)context;`。Swift 的 `@objc`
    //      协议不能声明可选的初始化方法，因此由模块自己用相同的 selector 声明：
    //      `@objc(initWithEngine:context:) public required init(engine: CYLJSBridgeEngine, context: Any?)`；
    //      CYLJSBridgeModuleRegister 在运行时按 selector 查找。

    // [EN] The method call queue. The default is the main queue; for performance a module can return its own queue.
    // [CN] 方法调用 queue。默认是 mainQueue，当考虑性能原因时，外部可以指定方法调用的自定义 queue。
    @objc optional func methodInvokeQueue() -> OperationQueue?
}

/**
 [EN] The module register. Every JSBridge has its own register, kept independent.
 [CN] 模块注册者，每个 JSBridge 有自己单独的注册者，保持独立
 */
@objc(CYLJSBridgeModuleRegister)
public class CYLJSBridgeModuleRegister: NSObject {

    private weak var engine: CYLJSBridgeEngine?
    private let moduleMetaClassMap = CYLJSBridgeSafeDictionary()
    private let singletonMetaClassMap = CYLJSBridgeSafeDictionary()

    @objc(initWithEngine:)
    public init(engine: CYLJSBridgeEngine) {
        self.engine = engine
        super.init()
    }

    /**
     [EN] Registers a module.
     [CN] 注册模块

     - Parameter moduleClass: [EN] the module class [CN] 模块类
     - Returns: [EN] the module meta class [CN] 模块元类
     */
    @objc(registerModuleClass:)
    @discardableResult
    public func registerModuleClass(_ moduleClass: AnyClass?) -> CYLJSBridgeModuleMetaClass? {
        return registerModuleClass(moduleClass, withContext: nil)
    }

    /**
     [EN] Registers a module with a context.
     [CN] 注册模块并带上上下文

     - Parameter moduleClass: [EN] the module class [CN] 模块类
     - Parameter context: [EN] the context [CN] 上下文
     - Returns: [EN] the module meta class [CN] 模块元类
     */
    @objc(registerModuleClass:withContext:)
    @discardableResult
    public func registerModuleClass(_ moduleClass: AnyClass?, withContext context: Any?) -> CYLJSBridgeModuleMetaClass? {
        return registerModuleClass(moduleClass, withContext: context, initialize: false)
    }

    /**
     [EN] Registers a module with a context, and decides whether to initialize it once in advance.
     [CN] 注册模块并带上上下文，并决定是否提前初始化一次

     - Parameter moduleClass: [EN] the module class [CN] 模块类
     - Parameter context: [EN] the context [CN] 上下文
     - Parameter initialize: [EN] whether to initialize [CN] 是否需要初始化
     - Returns: [EN] the module meta class [CN] 模块元类
     */
    @objc(registerModuleClass:withContext:initialize:)
    @discardableResult
    public func registerModuleClass(_ moduleClass: AnyClass?, withContext context: Any?, initialize: Bool) -> CYLJSBridgeModuleMetaClass? {
        guard let moduleClass = moduleClass else {
            return nil
        }

        // [EN] As in Objective-C, the class methods are found with `respondsToSelector:` at run time, so a class that
        //      implements them without declaring the protocol still registers.
        // [CN] 与 Objective-C 一致，在运行时用 `respondsToSelector:` 查找类方法，因此实现了这些方法但未声明协议的类
        //      同样可以注册。
        let classObject: AnyObject = moduleClass
        var moduleName: String?
        let moduleNameSEL = NSSelectorFromString("moduleName")
        if classObject.responds(to: moduleNameSEL) {
            moduleName = classObject.perform(moduleNameSEL)?.takeUnretainedValue() as? String
        }

        guard let moduleName = moduleName else {
            return nil
        }

        var isSingleton = false
        let isSingletonSEL = NSSelectorFromString("isSingleton")
        if classObject.responds(to: isSingletonSEL), let method = class_getClassMethod(moduleClass, isSingletonSEL) {
            typealias IsSingletonFunction = @convention(c) (AnyObject, Selector) -> Bool
            let function = unsafeBitCast(method_getImplementation(method), to: IsSingletonFunction.self)
            isSingleton = function(classObject, isSingletonSEL)
        }

        let moduleMetaClass = CYLJSBridgeModuleMetaClass(moduleName: moduleName, moduleClass: moduleClass, isSingleton: isSingleton, context: context)
        moduleMetaClassMap.setObject(moduleMetaClass, forKey: moduleName as NSString)
        // [EN] A new registration replaces the cached singleton too, or the old instance (with the old context and
        //      class) would keep answering.
        // [CN] 重新注册时同时移除缓存的单例，否则旧实例（带着旧的 context 与类）会继续响应。
        singletonMetaClassMap.removeObject(forKey: moduleName as NSString)

        if initialize {
            _ = generateInstance(from: moduleMetaClass)
        }

        return moduleMetaClass
    }

    /**
     [EN] Gets the module meta class by module name.
     [CN] 根据模块名称获取模块元类

     - Parameter moduleName: [EN] the module name [CN] 模块名称
     - Returns: [EN] the module meta class [CN] 模块元类
     */
    @objc(getModuleMetaClassByModuleName:)
    public func getModuleMetaClass(byModuleName moduleName: String?) -> CYLJSBridgeModuleMetaClass? {
        guard let moduleName = moduleName else {
            return nil
        }
        return moduleMetaClassMap.object(forKey: moduleName) as? CYLJSBridgeModuleMetaClass
    }

    /**
     [EN] Creates the module instance.
     [CN] 生成模块实例

     - Parameter metaClass: [EN] the module meta class [CN] 模块类
     - Returns: [EN] the module instance [CN] 模块实例
     */
    @objc(generateInstanceFromMetaClass:)
    public func generateInstance(from metaClass: CYLJSBridgeModuleMetaClass) -> Any? {
        let nativeClass: AnyClass = metaClass.moduleClass
        let moduleName = metaClass.moduleName

        let context = metaClass.context

        /**
         [EN] Module initialization.
         [CN] 模块初始化
         */
        let instance: Any?
        if metaClass.isSingleton {
            // [EN] A singleton module is taken from the cache first; when missing it is created and saved to the cache.
            // [CN] 单例模块需要先从缓存里取，如果不存在则需要创建，并保存到缓存里
            var cacheInstance = singletonMetaClassMap.object(forKey: moduleName)
            if cacheInstance == nil {
                cacheInstance = createInstance(of: nativeClass, context: context)

                if let cacheInstance = cacheInstance {
                    singletonMetaClassMap.setObject(cacheInstance, forKey: moduleName as NSString)
                }
            }

            instance = cacheInstance
        } else {
            instance = createInstance(of: nativeClass, context: context)
        }

        return instance
    }

    // [EN] `[nativeClass alloc]` followed by `initWithEngine:context:` when the class has it (the context is handled
    //      first), otherwise by `init`. Objective-C sent the initializer with a cast `objc_msgSend`; here its IMP is
    //      called with the initializer's ownership rules spelled out (`self` is consumed, the result is returned +1).
    // [CN] `[nativeClass alloc]` 之后，类实现了 `initWithEngine:context:` 时调用它（先处理上下文），否则调用 `init`。
    //      Objective-C 用强转的 `objc_msgSend` 发送初始化消息；这里直接调用其 IMP，并显式写出初始化方法的所有权规则
    //      （消耗 `self`，返回值为 +1）。
    private func createInstance(of nativeClass: AnyClass, context: Any?) -> Any? {
        let initContextMethodName = "initWithEngine:context:"
        let initContextMethodSEL = NSSelectorFromString(initContextMethodName)

        if class_respondsToSelector(nativeClass, initContextMethodSEL),
           let initMethod = class_getInstanceMethod(nativeClass, initContextMethodSEL) {
            let classObject: AnyObject = nativeClass
            guard let allocClass = classObject.perform(NSSelectorFromString("alloc")) else {
                return nil
            }
            typealias InitFunction = @convention(c) (Unmanaged<AnyObject>, Selector, CYLJSBridgeEngine?, AnyObject?) -> Unmanaged<AnyObject>?
            let function = unsafeBitCast(method_getImplementation(initMethod), to: InitFunction.self)
            return function(allocClass, initContextMethodSEL, engine, context.map { $0 as AnyObject })?.takeRetainedValue()
        }

        return (nativeClass as? NSObject.Type)?.init()
    }
}
