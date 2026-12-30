//
//  SceneDelegate.swift
//  CYLDeallocBlockExecutor
//  Created by ChenYilong on 2026-11-22.
//

import UIKit

/// The scene life cycle the Example needs: iOS 27 stops launching apps without `UIApplicationSceneManifest`.
@objc(CYLExampleSceneDelegate)
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo _: UISceneSession,
               options _: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        let tabBarController = CYLDemoTabBarFactory.makeTabBarController()
        // The CI screenshots open a tab by launch argument (`-cylDemoTab 1`); without it this is 0, the first tab.
        tabBarController.selectedIndex = UserDefaults.standard.integer(forKey: "cylDemoTab")
        window.rootViewController = tabBarController
        window.backgroundColor = .white
        window.makeKeyAndVisible()
        self.window = window
    }
}
