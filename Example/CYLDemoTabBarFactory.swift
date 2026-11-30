//
//  CYLDemoTabBarFactory.swift
//  The Example's root: a CYLTabBarController. Home (the first tab) is the tag-list demo menu; the old log list
//  (ViewController) is assigned to the second tab, Log. CYLTabBarController is consumed as a pod pin only.
//

import UIKit
import CYLTabBarController

/// The tab positions of the Example.
enum CYLDemoTabs {
    /// The Log tab: the old log list, no longer the root screen.
    static let logIndex = 1
}

/// The look of the Example ("example" rule of instructions.md): Liquid Glass first, flat on the switch.
enum CYLDemoStyle {
    /// Whether the tag list and the tab bar show Liquid Glass. True at every launch; the Home switch changes it.
    static var usesLiquidGlass = true

    /// The two gradient colors: the custom background (#00033F) and foreground (#00FFBC) colors of the iTerm2 profile
    /// in use on the development Mac, in sRGB. The cyl-example-demo skill says how to read them again.
    static let gradientTop = UIColor(red: 0x00 / 255.0, green: 0x03 / 255.0, blue: 0x3F / 255.0, alpha: 1)
    static let gradientBottom = UIColor(red: 0x00 / 255.0, green: 0xFF / 255.0, blue: 0xBC / 255.0, alpha: 1)
}

enum CYLDemoTabBarFactory {

    static func makeTabBarController() -> CYLTabBarController {
        let home = UINavigationController(rootViewController: CYLDemoMenuViewController())
        // Home sits on the dark gradient in both appearances, so its text and bars always use the dark variants.
        home.overrideUserInterfaceStyle = .dark
        let log = UINavigationController(rootViewController: ViewController())
        // Two tabs, no plus button, so the even-count rule of the plus button does not apply.
        let attributes: [[AnyHashable: Any]] = [
            [cylTabBarItemTitle: "Home",
             cylTabBarItemImage: UIImage(systemName: "house") as Any,
             cylTabBarItemSelectedImage: UIImage(systemName: "house.fill") as Any],
            [cylTabBarItemTitle: "Log",
             cylTabBarItemImage: UIImage(systemName: "list.bullet.rectangle") as Any,
             cylTabBarItemSelectedImage: UIImage(systemName: "list.bullet.rectangle.fill") as Any]
        ]
        // The style is fixed when the controller is created: the switch builds a new controller.
        return CYLTabBarController(viewControllers: [home, log], tabBarItemsAttributes: attributes,
                                   styleType: CYLDemoStyle.usesLiquidGlass ? .liquidGlass : .flatDesign, context: nil)
    }
}
