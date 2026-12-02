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
# CYLTabBarController is read-only here (another repository): consumed by commit. CYLAnimatedItem is its sibling pod in
# the same repository, as are CYLBadge and CYLUtils, so all four take that commit. It is the one the owner's cylbadge
# rule names (branch feat/harmony-animated-item-engines, CYLTabBarController PR #824, not merged on 2026-11-30). CollectionViewClassifyMenu comes from feat/harmony (not on its master
# on 2026-11-30; the earlier pin does not compile with that CYLTabBarController commit), pinned by commit.
# Owner decision 2026-11-30: pin both unmerged commits. Once they merge, move to the merged commits.
# Owner, 2026-12-02: the CYLTabBarController pin moves to the newest commit of that branch (09e923ae). The branch was
# rewritten upstream, so the earlier pin (e7bb672e) is no longer on it.
# Owner, 2026-12-02 (CI): CollectionViewClassifyMenu was rewritten upstream too, so 317247e1 could no longer be checked out
# (`unable to read tree`). b2e6449e is the same commit on the rewritten feat/harmony (same message, parent rewritten).
CYL_CLASSIFY_MENU = { :git => 'https://github.com/ChenYilong/CollectionViewClassifyMenu.git',
                      :commit => 'b2e6449ef3e3c884931d675f2cbed504721c999d' }
CYL_TAB_BAR = { :git => 'https://github.com/ChenYilong/CYLTabBarController.git',
                :commit => '09e923ae40b684ad41b21622d07c9f3ace01a705' }

target 'CYLDeallocBlockExecutor' do
  # With static libraries the pods at the pins above fail to build: the Clang modules of CYLBadge and CYLAnimatedItem
  # form a cycle. Frameworks, as in CYLTabBarControllerTestDemo.
  use_frameworks!
  pod 'CYLDeallocBlockExecutor', :path => '.'
  # CYLFlatDesignTabBar is the flat tab bar of the Example's style switch ("example" rule of instructions.md). Without
  # this subspec, `.flatDesign` falls back to the default style, which iOS 26 and later draw as Liquid Glass. It brings
  # in Lottie.
  pod 'CYLTabBarController', CYL_TAB_BAR.merge(:subspecs => ['Core', 'CYLFlatDesignTabBar'])
  pod 'CYLAnimatedItem', CYL_TAB_BAR
  pod 'CYLBadge', CYL_TAB_BAR
  pod 'CYLUtils', CYL_TAB_BAR
  pod 'CollectionViewClassifyMenu', CYL_CLASSIFY_MENU
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings["IPHONEOS_DEPLOYMENT_TARGET"] = "15.0"
    end
  end
end
