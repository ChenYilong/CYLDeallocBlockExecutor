platform :ios, '15.0'

ENV['SWIFT_VERSION'] = '5'

project 'CYLDeallocBlockExecutor.xcodeproj'

# Example app only (instructions.md, "Example demo: sectioned lists use the ClassifyMenu tag list"). The library's
# podspec and Package.swift never depend on the menu or on CYLTabBarController: they reach this library the other way
# round (CYLTabBarController depends on CYLDeallocBlockExecutor ~> 1.4), so a dependency in the library would be a cycle.
#
# One copy of this library: CYLTabBarController/Core asks for CYLDeallocBlockExecutor ~> 1.4, and the `:path` line
# below resolves it to this checkout (version 1.4.0). The Example target therefore does not compile the library
# sources itself; it imports the pod's module.
#
# Owner, 2026-12-03: the Example's pods are NOT referenced by commit, tag or branch. Every dependency below is unversioned, so
# CocoaPods takes the newest published version; the owner's default is that all of them are published. CYLTabBarController is
# read-only here (another repository). The library itself (podspec, Package.swift) has no dependencies at all.

target 'CYLDeallocBlockExecutor' do
  # With static libraries the pods at the pins above fail to build: the Clang modules of CYLBadge and CYLAnimatedItem
  # form a cycle. Frameworks, as in CYLTabBarControllerTestDemo.
  use_frameworks!
  pod 'CYLDeallocBlockExecutor', :path => '.'
  # CYLFlatDesignTabBar is the flat tab bar of the Example's style switch ("example" rule of instructions.md). Without
  # this subspec, `.flatDesign` falls back to the default style, which iOS 26 and later draw as Liquid Glass. It brings
  # in Lottie.
  pod 'CYLTabBarController', :subspecs => ['Core', 'CYLFlatDesignTabBar']
  pod 'CYLAnimatedItem'
  pod 'CYLBadge'
  pod 'CYLUtils'
  pod 'CollectionViewClassifyMenu'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings["IPHONEOS_DEPLOYMENT_TARGET"] = "15.0"
    end
  end
end
