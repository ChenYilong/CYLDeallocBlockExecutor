//
//  CYLJSBridgeMessageDispatcher.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/22.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import ObjectiveC

// [EN] The Objective-C block `void (^)(NSDictionary *responseData)` handed to a module method.
// [CN] 传给模块方法的 Objective-C block `void (^)(NSDictionary *responseData)`。
private typealias CYLJSBridgeMessageCallback = @convention(block) (NSDictionary?) -> Void

/**
 [EN] The unified message dispatcher: dispatches every message coming from H5 and handles the message callbacks.
 [CN] 统一消息分发者，分发所有来自 H5 的消息，并处理消息回调
 */
@objc(CYLJSBridgeMessageDispatcher)
public class CYLJSBridgeMessageDispatcher: NSObject {

    private weak var engine: CYLJSBridgeEngine?
    private let dispatchQueue: OperationQueue

    @objc(initWithEngine:)
    public init(engine: CYLJSBridgeEngine) {
        self.engine = engine
        dispatchQueue = OperationQueue()
        dispatchQueue.maxConcurrentOperationCount = 1
        super.init()
    }

    /**
     [EN] Converts json into a message object.
     [CN] 转换 json 到 message 对象

     - Parameter json: message json
     - Returns: [EN] the message object [CN] message 对象
     */
    @objc(convertMessageFromMessageJson:)
    public func convertMessage(fromMessageJson json: [String: Any]) -> CYLJSBridgeMessage {
        let message = CYLJSBridgeMessage()
        message.module = json["module"] as? String
        message.method = json["method"] as? String
        message.data = json["data"] as? [String: Any]
        message.callbackId = json["callbackId"] as? String
        // [EN] A message that comes from H5 as JSON never carries a native callback; a native call sets `callback`
        //      on the message directly (CYLJSBridgeEngine.dispatchCall).
        // [CN] 来自 H5 的 JSON 消息不会带本地回调；本地调用会直接给 message 设置 `callback`
        //      （CYLJSBridgeEngine.dispatchCall）。
        message.callback = json["callback"] as? (([String: Any]?) -> Void)

        return message
    }

    /**
     [EN] Dispatches a callback message.
     [CN] 分发回调消息消息

     - Parameter message: [EN] the message [CN] 消息
     */
    @objc(dispatchCallbackMessage:)
    public func dispatchCallbackMessage(_ message: CYLJSBridgeMessage) {
        dispatchQueue.addOperation { [weak self] in
            self?.dispatchCallbackMessageInQueue(message)
        }
    }

    /// [EN] A message that the page posted (`WKScriptMessageHandler`). Only a message of the page means the bridge is
    ///      ready: a native call (`CYLJSBridgeEngine.dispatchCall`) may come before the page's script has run, and must
    ///      not fire `bridgeReadyCallback` or switch `CYLJSBridgeConfig` to evaluating scripts in a page without the bridge.
    /// [CN] 页面通过 `WKScriptMessageHandler` 发来的消息。只有页面的消息才表示桥已就绪：原生调用
    ///      （`CYLJSBridgeEngine.dispatchCall`）可能早于页面脚本执行，不能触发 `bridgeReadyCallback`，
    ///      也不能让 `CYLJSBridgeConfig` 改为向尚无桥的页面执行脚本。
    func dispatchPageMessage(_ message: CYLJSBridgeMessage) {
        if let engine = engine, !engine.bridgeReady {
            engine.bridgeReady = true
            engine.bridgeReadyCallback?(engine)
        }
        dispatchCallbackMessage(message)
    }

    private func dispatchCallbackMessageInQueue(_ message: CYLJSBridgeMessage) {
        let params = message.data
        guard var moduleName = message.module, var methodName = message.method else {
            #if DEBUG
            NSLog("CYLJSBridge Error: module or method is not found")
            #endif
            // [EN] A native caller (the sync call of a prompt) waits for an answer: every way out answers, with nil.
            // [CN] 原生调用方（prompt 的同步调用）在等待应答：每个出口都要应答，应答 nil。
            message.callback?(nil)
            return
        }

        guard var metaClass = engine?.moduleRegister.getModuleMetaClass(byModuleName: moduleName) else {
            #if DEBUG
            NSLog("CYLJSBridge Error: module %@ is not registered", moduleName)
            #endif
            message.callback?(nil)
            return
        }

        let nativeClass: AnyClass = metaClass.moduleClass
        let moduleClass: AnyObject = nativeClass
        /**
         [EN] Method call mapping: only one level is mapped, never recursively.
         [CN] 方法调用映射，只做一层映射，不会递归处理
         */
        let methodInvokeMapperSEL = NSSelectorFromString("methodInvokeMapper")
        if moduleClass.responds(to: methodInvokeMapperSEL) {
            let methodMapper = moduleClass.perform(methodInvokeMapperSEL)?.takeUnretainedValue() as? [String: Any]
            if let value = methodMapper?[methodName] as? String, value.contains(".") {
                let components = value.components(separatedBy: ".")
                if components.count == 2 {
                    moduleName = components[0]
                    methodName = components[1]

                    guard let mappedMetaClass = engine?.moduleRegister.getModuleMetaClass(byModuleName: moduleName) else {
                        #if DEBUG
                        NSLog("CYLJSBridge Error: module %@ is not registered", moduleName)
                        #endif
                        message.callback?(nil)
                        return
                    }
                    metaClass = mappedMetaClass
                }
            }
        }

        /**
         [EN] Module initialization.
         [CN] 模块初始化
         */
        guard let generatedInstance = engine?.moduleRegister.generateInstance(from: metaClass) else {
            message.callback?(nil)
            return
        }
        let instance = generatedInstance as AnyObject

        /**
         [EN] Gets the method call queue.
         [CN] 获取方法调用 Queue
         */
        var methodInvokeQueue: OperationQueue?
        let methodInvokeQueueSEL = NSSelectorFromString("methodInvokeQueue")
        if instance.responds(to: methodInvokeQueueSEL) {
            methodInvokeQueue = instance.perform(methodInvokeQueueSEL)?.takeUnretainedValue() as? OperationQueue
        }
        let invokeQueue = methodInvokeQueue ?? OperationQueue.main

        /**
         [EN] Module method call and callback handling.
         [CN] 模块方法调用与回调处理
         */
        let apiMethodName = "\(methodName):params:responseCallback:"
        let apiMethodNameSEL = NSSelectorFromString(apiMethodName)

        // [EN] The actual API is called here.
        // [CN] 在调用实际 API
        if instance.responds(to: apiMethodNameSEL), let apiMethod = class_getInstanceMethod(type(of: instance), apiMethodNameSEL) {
            var callback: CYLJSBridgeMessageCallback?
            let resolvedModuleName = moduleName
            let resolvedMethodName = methodName
            if let callbackId = message.callbackId {
                // [EN] Only when a callback exists does the result need to be handed to H5.
                // [CN] 当存在 callback 时，才需要把处理结果交给 H5
                callback = { responseData in
                    let response = responseData as? [String: Any]
                    let callbackMessageResponse = CYLJSBridgeMessage()
                    callbackMessageResponse.messageType = .callback
                    callbackMessageResponse.callbackId = callbackId
                    callbackMessageResponse.data = response
                    CYLJSBridgeLogger.log("Send out", module: resolvedModuleName, method: resolvedMethodName, data: response)
                    self.dispatchMessageResponse(callbackMessageResponse)
                }
            } else if let messageCallback = message.callback {
                callback = { responseData in
                    messageCallback(responseData as? [String: Any])
                }
            }

            CYLJSBridgeLogger.log("Receive", module: moduleName, method: methodName, data: params)
            invokeQueue.addOperation {
                // [EN] Objective-C passed a nil engine on to the module; a Swift module method takes a non-optional
                //      engine, so the call is skipped once the engine is gone.
                // [CN] Objective-C 会把 nil engine 传给模块；Swift 模块方法的 engine 参数非可选，因此 engine 释放后跳过调用。
                guard let engine = self.engine else {
                    message.callback?(nil)
                    return
                }
                #if DEBUG
                let start = CFAbsoluteTimeGetCurrent()
                #endif
                typealias APIFunction = @convention(c) (AnyObject, Selector, CYLJSBridgeEngine, NSDictionary?, CYLJSBridgeMessageCallback?) -> Void
                let function = unsafeBitCast(method_getImplementation(apiMethod), to: APIFunction.self)
                function(instance, apiMethodNameSEL, engine, params as NSDictionary?, callback)
                #if DEBUG
                let end = CFAbsoluteTimeGetCurrent()
                let duration = (end - start) * 1000.0
                if duration > 16 {
                    NSLog("CYLJSBridge Warnning: %@:%@ took '%f' ms.", resolvedModuleName, resolvedMethodName, duration)
                }
                #endif
            }
        } else {
            #if DEBUG
            NSLog("CYLJSBridge Error: method %@ is not defined in module %@", methodName, moduleName)
            #endif
            message.callback?(nil)
        }
    }

    /**
     [EN] Dispatches an event message.
     [CN] 分发事件消息

     - Parameter eventName: [EN] the event name [CN] 事件名称
     - Parameter data: [EN] the actual data [CN] 实际数据
     */
    @objc(dispatchEventMessage:data:)
    public func dispatchEventMessage(_ eventName: String, data: [String: Any]?) {
        dispatchQueue.addOperation { [weak self] in
            let eventMessageResponse = CYLJSBridgeMessage()
            eventMessageResponse.messageType = .event
            eventMessageResponse.eventName = eventName
            eventMessageResponse.data = data
            CYLJSBridgeLogger.log("dispatch event", module: nil, method: eventName, data: data)
            self?.dispatchMessageResponse(eventMessageResponse)
        }
    }

    private func dispatchMessageResponse(_ message: CYLJSBridgeMessage) {
        var messageJson = [String: Any]()
        messageJson["messageType"] = message.messageType == .callback ? "callback" : "event"
        messageJson["callbackId"] = message.callbackId
        messageJson["eventName"] = message.eventName
        messageJson["data"] = message.data

        CYLJSBridgeJSExecutor.evaluateJavaScriptFunction("window.CYLJSBridge._handleMessageFromNative", withJson: messageJson, in: engine?.webView) { _, error in
            #if DEBUG
            if let error = error {
                NSLog("CYLJSBridge Error: evaluate JavaScript error %@", error as NSError)
            }
            #endif
        }
    }
}
