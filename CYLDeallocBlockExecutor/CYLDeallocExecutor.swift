//
//  CYLDeallocExecutor.swift
//  v1.2.0
//  Created by 微博@iOS程序犭袁 ( http://weibo.com/luohanchenyilong/ ) on 15/12/27.
//  Copyright © 2015年 https://github.com/ChenYilong . All rights reserved.
//

import Foundation

public typealias CYLDeallocExecutorBlock = () -> Void

/// Executes its block when it is deallocated.
public final class CYLDeallocExecutor: NSObject {

    private var deallocExecutorBlock: CYLDeallocExecutorBlock?

    /// `-initWithBlock:` in Objective-C, which may pass `nil`, as in 1.3.0.
    @objc(initWithBlock:)
    public init(block: CYLDeallocExecutorBlock?) {
        deallocExecutorBlock = block
        super.init()
    }

    /// The block will not run.
    func discard() {
        deallocExecutorBlock = nil
    }

    deinit {
        deallocExecutorBlock?()
    }
}
