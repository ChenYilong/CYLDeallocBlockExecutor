//
//  ViewController.swift
//  v1.2.0
//  Created by 微博@iOS程序犭袁 ( http://weibo.com/luohanchenyilong/ ) on 15/12/27.
//  Copyright © 2015年 https://github.com/ChenYilong . All rights reserved.
//

import UIKit
import CYLDeallocBlockExecutor

class ViewController: UITableViewController {

    /// The view the theme demo colors. The screen itself keeps the gradient of the other tab.
    private let themeSwatch = CYLDemoThemeSwatchView(title: "CYLDeallocExecutor")
    private var _number: NSNumber?
    private var bySetter = false
    private var aNumber: NSNumber?
    // Not lazy: appending through a lazy getter copies the array, which made the 600 000 rows below quadratic.
    private var dataSource: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "CYLDeallocExecutor"
        navigationItem.titleView = themeSwatch
        // The same moving gradient as Home; the cells are clear so that it shows through.
        tableView.backgroundView = CYLDemoWaveBackdropView()
        themeSwatch.themeMap = ["BackgroundColor": "randomColor"]
        bySetter = true
        _number = 5
        aNumber = 6

        // Capture what the block needs before dealloc: the owner's stored properties must not be read during it.
        let capturedNumber = aNumber
        cylWillDealloc { [weak self] _, identifier in
            // During dealloc a weak reference is already nil.
            let n1 = self?.aNumber
            NSLog("🔴类名与方法名：\(#function)（在第\(#line)行），tag：\(arc4random_uniform(UInt32.max)), 描述：顺序执行：\(identifier), \(String(describing: n1))")
            NSLog("🔴类名与方法名：\(#function)（在第\(#line)行），tag：\(arc4random_uniform(UInt32.max)), 描述：顺序执行：\(identifier) \(String(describing: capturedNumber))")
        }

        tableView.delegate = self

        // Lifecycle blocks: the owner arrives typed, so no capture of self is needed.
        cylAddLifecycleCallback(for: .viewWillAppear) { owner, identifier, info in
            owner.showInfo("viewWillAppear (animated: \(info.animated ?? false)). Task: \(identifier)")
        }
        // Once, at the end of the first layout pass (like CYLTabBarController's one-time layout block).
        cylAddLifecycleCallback(for: .viewDidLayoutSubviews, timing: .end, invokeOnce: true) { owner, _, _ in
            owner.tableViewScrollToBottom(animated: false)
        }
        // Re-apply the skin when the appearance (light / dark) changes.
        cylAddLifecycleCallback(for: .traitCollectionDidChange) { owner, _, info in
            guard owner.traitCollection.hasDifferentColorAppearance(comparedTo: info.previousTraitCollection) else { return }
            owner.themeSwatch.themeMap = ["BackgroundColor": "randomColor"]
        }

        // Force object release
        autoreleasepool {
            let object = NSObject()
            for _ in 0..<100000 {
                for _ in 0..<3 {
                    // Add task
                    let identifier = object.cylWillDealloc { [weak self] object, identifier in
                        self?.showInfo("Object: \(object.takeUnretainedValue()) dealloc. Task: \(identifier)")
                    }
                    showInfo("Object: \(object) created. Task: \(identifier)")
                }
            }
        }

        tableView.reloadData()
        tableViewScrollToBottom(animated: true)
        tableView.tableFooterView = UIView()
    }

    private func tableViewScrollToBottom(animated: Bool) {
        let numberOfRows = tableView.numberOfRows(inSection: 0)
        if numberOfRows > 0 {
            tableView.scrollToRow(at: IndexPath(row: numberOfRows - 1, section: 0), at: .bottom, animated: animated)
        }
    }

    private func showInfo(_ info: String) {
        dataSource.append(info)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // 模拟对self多次执行 `cylWillDealloc` 方法
        cylWillDealloc { _, identifier in
            NSLog("🔴类名与方法名：\(#function)（在第\(#line)行），描述：顺序执行：\(identifier)")
        }
    }

    deinit {
        NSLog("🔴类名与方法名：\(#function)（在第\(#line)行），tag：\(arc4random_uniform(UInt32.max)), 描述：")
    }

    // MARK: - UITableViewDelegate

    private static var pushed = false

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        bySetter.toggle()
        if bySetter {
            themeSwatch.themeMap = ["BackgroundColor": "randomColor"]
        } else {
            NotificationCenter.default.post(name: kThemeDidChangeNotification, object: nil,
                                            userInfo: ["BackgroundColor": "randomColor"])
        }
        if !ViewController.pushed {
            navigationController?.pushViewController(ViewController(), animated: true)
            ViewController.pushed = true
        }
    }

    // MARK: - UITableViewDataSource

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        dataSource.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell")
            ?? UITableViewCell(style: .default, reuseIdentifier: "cell")
        cell.backgroundColor = .clear
        cell.textLabel?.numberOfLines = 0
        cell.textLabel?.font = .systemFont(ofSize: 14)
        cell.textLabel?.text = dataSource[indexPath.row]
        return cell
    }
}

/// The title of the Log screen on a colored capsule: what the "Random background" demo repaints. The text has its own
/// dark capsule, so it stays readable on any random color.
final class CYLDemoThemeSwatchView: UIView {

    init(title: String) {
        super.init(frame: .zero)
        layer.cornerRadius = 17
        let label = UILabel()
        label.text = title
        label.font = .preferredFont(forTextStyle: .headline)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.heightAnchor.constraint(equalToConstant: 24),
            label.widthAnchor.constraint(equalToConstant: ceil(label.intrinsicContentSize.width) + 20)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
