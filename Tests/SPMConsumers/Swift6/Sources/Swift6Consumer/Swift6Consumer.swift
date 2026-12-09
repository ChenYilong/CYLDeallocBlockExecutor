import UIKit
import CYLDeallocBlockExecutor

@MainActor
public enum Swift6Consumer {
    /// Adds a dealloc block and a lifecycle block from main-actor code, in the Swift 6 language mode.
    public static func useTheApi(_ viewController: UIViewController) -> UInt {
        let object = NSObject()
        object.cylWillDealloc(callback: { _, identifier, info in
            _ = identifier != cylDeallocCallbackIllegalIdentifier && info.isDealloc
        })
        return viewController.cylAddLifecycleCallback(for: .viewDidLoad) { _, _, _ in /* compiling the call is the test */ }
    }
}
