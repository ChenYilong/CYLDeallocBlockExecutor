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

    /// The page gradient, top and bottom, with a light base in light mode and a dark base in dark mode ("example" rule).
    /// Dark: the custom background (#00033F) and foreground (#00FFBC) colors of the terminal profile in use on the
    /// development Mac; the bottom is one third #00FFBC over #00033F (#005769), so the base stays dark.
    /// Light: the two largest color areas of the app icon, the pale (#FDD394) and orange (#F69448) rays, each mixed
    /// 60 percent toward white (#FEEDD4, #FBD4B6). The cyl-example-demo skill says how to read both again.
    static let gradientTop = adaptive(light: rgb(0xFEEDD4), dark: rgb(0x00033F))
    static let gradientBottom = adaptive(light: rgb(0xFBD4B6), dark: rgb(0x005769))

    /// The moving waves over the lower part of the gradient: the unmixed accent of each mode.
    static let wave = adaptive(light: rgb(0xF69448), dark: rgb(0x00FFBC))

    /// Text and icons on the gradient.
    static let text = adaptive(light: rgb(0x1C1C1E), dark: .white)

    /// A color that follows the light or dark appearance.
    static func adaptive(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    static func rgb(_ value: Int) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

enum CYLDemoTabBarFactory {

    static func makeTabBarController() -> CYLTabBarController {
        let home = UINavigationController(rootViewController: CYLDemoMenuViewController())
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
