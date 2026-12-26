import UIKit
import CYLDeallocBlockExecutor

public enum Consumer {
    /// Returns true when the dealloc block ran after the object was released.
    public static func deallocBlockRuns() -> Bool {
        var ran = false
        autoreleasepool {
            let object = NSObject()
            object.cylWillDealloc(callback: { _, identifier, info in
                ran = identifier != cylDeallocCallbackIllegalIdentifier && info.isDealloc
            })
        }
        return ran
    }
    public static func weakObjectApiCompiles(_ owner: NSObject) -> Bool {
        let box = CYLWeakObjectContainer(owner)
        owner.cylSetWeakObject(owner, forKey: "self")
        return box.isAlive && box.refersTo(owner.cylWeakObject(forKey: "self"))
    }
    public static func lifecycleApiCompiles(_ viewController: UIViewController) -> UInt {
        viewController.cylAddLifecycleCallback(for: .viewDidLoad) { _, _, _ in /* compiling the call is the test */ }
    }
}
