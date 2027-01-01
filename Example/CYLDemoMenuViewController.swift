//
//  CYLDemoMenuViewController.swift
//  The Home tab of the Example: a sectioned menu built with CollectionViewClassifyMenu's tag list, as the
//  "Example demo" rule of instructions.md asks (sections with titled headers, three rows and then the default tail fold control, tap, a
//  long-press subtitle popover with an arrow, wrapping titles, adaptive tag width).
//

import UIKit
import CollectionViewClassifyMenu
import CYLDeallocBlockExecutor

/// One row of the demo menu: the main title and icon become the tag, the subtitle is shown by a long press.
struct CYLDemoMenuItem {
    let title: String
    let subtitle: String
    let symbol: String
}

/// One titled section of the demo menu.
struct CYLDemoMenuSection {
    let title: String
    let symbol: String
    let items: [CYLDemoMenuItem]
    /// A tap on a row pushes the web screen; the other sections toggle the theme.
    var opensWebPage = false
}

final class CYLDemoMenuViewController: UIViewController {

    /// The rows a collapsed section shows; the rest fold behind the tail control (the Example's maximum).
    static let maximumRows = 3

    static let sections: [CYLDemoMenuSection] = [
        CYLDemoMenuSection(title: "Lifecycle events", symbol: "arrow.triangle.2.circlepath", items: [
            CYLDemoMenuItem(title: "viewWillAppear log", subtitle: "A block added with cylAddLifecycleCallback(for: .viewWillAppear) logs each appearance.", symbol: "eye"),
            CYLDemoMenuItem(title: "One-time layout block, run once at the end of the first layout pass", subtitle: "invokeOnce: true with timing .end, like CYLTabBarController's one-time layout block.", symbol: "rectangle.split.3x1"),
            CYLDemoMenuItem(title: "Re-skin on appearance change", subtitle: "traitCollectionDidChange re-applies the theme when light or dark mode changes.", symbol: "circle.lefthalf.filled"),
            CYLDemoMenuItem(title: "Scroll begin and end", subtitle: "scrollWillBeginDragging, scrollDidEndDragging and scrollDidEndScrolling, also after a flick.", symbol: "hand.draw"),
            CYLDemoMenuItem(title: "Global observers", subtitle: "One block that observes an event on every object, for example pause animations while scrolling.", symbol: "dot.radiowaves.left.and.right"),
            CYLDemoMenuItem(title: "Event forwarding", subtitle: "An object that is not a view receives the events of the view that shows it.", symbol: "arrowshape.turn.up.right")
        ]),
        CYLDemoMenuSection(title: "Dealloc blocks", symbol: "trash", items: [
            CYLDemoMenuItem(title: "Several blocks per object", subtitle: "Each object holds any number of dealloc blocks; they run in the order they were added.", symbol: "square.stack.3d.up"),
            CYLDemoMenuItem(title: "Owner and identifier in every block", subtitle: "Every block receives the owner and its own identifier.", symbol: "number"),
            CYLDemoMenuItem(title: "Cancel one or all", subtitle: "cylCancelDeallocCallback(identifier:) and cylCancelAllDeallocCallbacks().", symbol: "xmark.circle")
        ]),
        CYLDemoMenuSection(title: "Theme", symbol: "paintpalette", items: [
            CYLDemoMenuItem(title: "Random background", subtitle: "Tapping toggles between the setter and the notification that apply a random color to the title capsule of the Log screen.", symbol: "dice"),
            CYLDemoMenuItem(title: "Observer removed on dealloc", subtitle: "The theme observer is removed by a keyed dealloc block, so it never leaks.", symbol: "link.badge.plus")
        ]),
        CYLDemoMenuSection(title: "Web page", symbol: "globe", items: [
            CYLDemoMenuItem(title: "Web page in CYLWebViewController", subtitle: "A bundled page in CYLWebView: web page, lifecycle and dealloc blocks, shown in the page.", symbol: "safari")
        ], opensWebPage: true)
    ]

    private let tagList = CYLTagListView(frame: .zero)
    private var bySetter = false
    private var popover: CYLDemoSubtitleViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Home"
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: makeStyleSwitch())
        edgesForExtendedLayout = .all
        extendedLayoutIncludesOpaqueBars = true
        // A transparent bar lets the glass backdrop run up under the title.
        let barAppearance = UINavigationBarAppearance()
        barAppearance.configureWithTransparentBackground()
        barAppearance.titleTextAttributes = [.foregroundColor: UIColor.label]
        navigationItem.standardAppearance = barAppearance
        navigationItem.scrollEdgeAppearance = barAppearance
        view.backgroundColor = .systemBackground
        view.themeMap = ["BackgroundColor": "randomColor"]
        // Liquid Glass needs something behind it to refract: a colorful backdrop under the clear tag list.
        let backdrop = CYLDemoWaveBackdropView()
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backdrop)
        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        tagList.translatesAutoresizingMaskIntoConstraints = false
        tagList.menuDataSource = self
        tagList.menuDelegate = self
        tagList.showsSectionHeaders = true
        // A collapsed section shows three rows; past that, the library's default tail control (the chevron circle after
        // the tags) expands and collapses it.
        tagList.defaultVisibleRows = CYLDemoMenuViewController.maximumRows
        tagList.foldControl = CYLMenuFoldControl(position: .tail)
        // Titles wrap to as many lines as they need; the tag width follows the title, so a row holds as many tags as fit.
        let style = CYLMenuStyle()
        style.titleWraps = true
        CYLDemoMenuViewController.applyStyle(to: style, liquidGlass: CYLDemoStyle.usesLiquidGlass)
        tagList.style = style
        view.addSubview(tagList)
        NSLayoutConstraint.activate([
            tagList.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            // The safe area, so that in landscape the sensor housing covers no tag.
            tagList.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            tagList.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            tagList.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        tagList.reloadMenuData()
    }

    /// The two looks of the "example" rule, through the public style API. Liquid Glass is the library's default glass: no
    /// fill, border, corner radius or elevation is set on it, because each would cover the glass. Flat sets opaque tags.
    /// Every color follows the appearance: dark text on the light gradient, light text on the dark one.
    static func applyStyle(to style: CYLMenuStyle, liquidGlass: Bool) {
        let adaptive = CYLDemoStyle.adaptive
        let white = { (alpha: CGFloat) in UIColor(white: 1, alpha: alpha) }
        let appearances = [style.normalAppearance, style.selectedAppearance, style.disabledAppearance]
        style.backgroundStyle = liquidGlass ? .liquidGlass : .flat
        style.sectionBackgroundStyle = liquidGlass ? .liquidGlass : .flat
        style.backgroundColor = .clear
        style.headerTextColor = CYLDemoStyle.text
        style.foldControlColor = CYLDemoStyle.text
        style.moreButtonColor = CYLDemoStyle.text
        for appearance in appearances {
            appearance.textColor = CYLDemoStyle.text
            appearance.iconColor = CYLDemoStyle.text
        }
        guard !liquidGlass else { return }
        // Flat: a translucent panel lets the gradient through (the default card is opaque), with opaque tags on it.
        style.sectionBackgroundColor = adaptive(white(0.55), white(0.08))
        let fill = adaptive(white(1), CYLDemoStyle.rgb(0x00033F))
        // A thin edge: faint in light mode, the bright accent in dark mode.
        let edge = adaptive(UIColor(white: 0, alpha: 0.12), CYLDemoStyle.rgb(0x00FFBC))
        for appearance in appearances {
            appearance.backgroundColor = fill
            appearance.borderColor = edge
            appearance.borderWidth = 1
            appearance.cornerRadius = 6
        }
    }

    /// The labeled switch in the navigation bar: on is Liquid Glass (the default), off is flat.
    private func makeStyleSwitch() -> UIView {
        let label = UILabel()
        label.text = "Liquid Glass"
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = CYLDemoStyle.text
        label.isAccessibilityElement = false
        let toggle = UISwitch()
        toggle.isOn = CYLDemoStyle.usesLiquidGlass
        toggle.onTintColor = .systemTeal
        toggle.accessibilityLabel = "Liquid Glass"
        toggle.addTarget(self, action: #selector(styleSwitchChanged(_:)), for: .valueChanged)
        let stack = UIStackView(arrangedSubviews: [label, toggle])
        stack.spacing = 8
        stack.alignment = .center
        return stack
    }

    /// The tab bar style is fixed at creation, so a change builds a new root with the new style.
    @objc private func styleSwitchChanged(_ sender: UISwitch) {
        CYLDemoStyle.usesLiquidGlass = sender.isOn
        // A short delay lets the switch finish its animation before its screen is replaced.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.view.window?.rootViewController = CYLDemoTabBarFactory.makeTabBarController()
        }
    }

    /// Tapping a tag does what tapping the old log cell did: toggle the theme, then show the log (the Log tab).
    private func tapItem() {
        bySetter.toggle()
        if bySetter {
            view.themeMap = ["BackgroundColor": "randomColor"]
        } else {
            NotificationCenter.default.post(name: kThemeDidChangeNotification, object: nil,
                                            userInfo: ["BackgroundColor": "randomColor"])
        }
        tabBarController?.selectedIndex = CYLDemoTabs.logIndex
    }

    /// The row of the web section pushes the web screen.
    private func showWebPage() {
        navigationController?.pushViewController(CYLDemoWebViewController(), animated: true)
    }

    /// A long press shows the subtitle in a small popover with an arrow pointing at the tag.
    private func showSubtitle(at indexPath: IndexPath) {
        guard popover == nil, presentedViewController == nil,
              let button = tagList.tagButton(at: indexPath) else { return }
        let item = CYLDemoMenuViewController.sections[indexPath.section].items[indexPath.item]
        let content = CYLDemoSubtitleViewController(text: item.subtitle)
        content.modalPresentationStyle = .popover
        if let controller = content.popoverPresentationController {
            controller.sourceView = button
            controller.sourceRect = button.bounds
            controller.permittedArrowDirections = [.up, .down]
            controller.delegate = content
        }
        popover = content
        present(content, animated: true)
    }

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        popover = nil
        super.dismiss(animated: flag, completion: completion)
    }
}

extension CYLDemoMenuViewController: CYLMenuDataSource {

    func numberOfSectionsInMenu() -> Int {
        CYLDemoMenuViewController.sections.count
    }

    func menuNumberOfItems(inSection section: Int) -> Int {
        CYLDemoMenuViewController.sections[section].items.count
    }

    func menuTitle(forSection section: Int) -> String {
        CYLDemoMenuViewController.sections[section].title
    }

    func menuImage(forSection section: Int) -> UIImage? {
        UIImage(systemName: CYLDemoMenuViewController.sections[section].symbol)
    }

    func menuTitleForItem(at indexPath: IndexPath) -> String {
        CYLDemoMenuViewController.sections[indexPath.section].items[indexPath.item].title
    }

    func menuImageForItem(at indexPath: IndexPath) -> UIImage? {
        UIImage(systemName: CYLDemoMenuViewController.sections[indexPath.section].items[indexPath.item].symbol)
    }

    func menuItemIsSelectable(at _: IndexPath) -> Bool {
        false
    }

    func menuAccessibilityHintForItem(at indexPath: IndexPath) -> String? {
        CYLDemoMenuViewController.sections[indexPath.section].items[indexPath.item].subtitle
    }
}

extension CYLDemoMenuViewController: CYLMenuDelegate {

    func menu(_: Any, didSelectItemAt indexPath: IndexPath) {
        if CYLDemoMenuViewController.sections[indexPath.section].opensWebPage {
            showWebPage()
        } else {
            tapItem()
        }
    }

    func menu(_: Any, didLongPressItemAt indexPath: IndexPath) {
        showSubtitle(at: indexPath)
    }
}

/// The small floating box: a label with the subtitle. `.none` keeps it a popover with an arrow on iPhone.
final class CYLDemoSubtitleViewController: UIViewController, UIPopoverPresentationControllerDelegate {

    private let text: String

    init(text: String) {
        self.text = text
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.text = text
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14)
        ])
        let width: CGFloat = 240
        let height = label.sizeThatFits(CGSize(width: width - 28, height: .greatestFiniteMagnitude)).height + 24
        preferredContentSize = CGSize(width: width, height: height)
    }

    func adaptivePresentationStyle(for _: UIPresentationController,
                                   traitCollection _: UITraitCollection) -> UIModalPresentationStyle {
        .none
    }
}

/// The backdrop of the "example" rule: a two-color gradient that follows light and dark mode, with waves moving
/// across its lower part. The upper part stays still, so the contrast of the text above does not change.
/// With Reduce Motion on, the waves stay still.
final class CYLDemoWaveBackdropView: UIView {

    private struct Wave {
        /// The middle line of the wave, as a share of the height.
        let baseline: CGFloat
        let amplitude: CGFloat
        /// The wavelength, as a share of the width.
        let length: CGFloat
        /// The seconds the wave takes to travel one wavelength.
        let period: CFTimeInterval
        let phase: CGFloat
        let alpha: CGFloat
    }

    private static let waves = [
        Wave(baseline: 0.68, amplitude: 18, length: 1.2, period: 9, phase: 0, alpha: 0.08),
        Wave(baseline: 0.75, amplitude: 24, length: 0.9, period: 6, phase: .pi * 0.7, alpha: 0.09),
        Wave(baseline: 0.83, amplitude: 16, length: 0.7, period: 4.5, phase: .pi * 1.4, alpha: 0.10)
    ]
    private static let animationKey = "cylDemoWave"

    private let waveLayers = CYLDemoWaveBackdropView.waves.map { _ in CAShapeLayer() }

    override class var layerClass: AnyClass { CAGradientLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        waveLayers.forEach(layer.addSublayer)
        updateColors()
        // Core Animation drops animations in the background, so they start again on the way back.
        NotificationCenter.default.addObserver(self, selector: #selector(restartWaves),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(restartWaves),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                               object: nil)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        restartWaves()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        updateColors()
        restartWaves()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateColors()
    }

    /// Layers take CGColor, which does not follow the appearance: resolve the colors again when it changes. Both
    /// appearances run diagonally, as in the reference image.
    private func updateColors() {
        guard let gradient = layer as? CAGradientLayer else { return }
        let resolve = { (color: UIColor) in color.resolvedColor(with: self.traitCollection) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let isDark = traitCollection.userInterfaceStyle == .dark
        gradient.locations = [0, 1]
        gradient.startPoint = .zero
        gradient.endPoint = CGPoint(x: 1, y: 1)
        // Slightly stronger in light mode so the white waves show; more would wash out the reference colors.
        let waveStrength: CGFloat = isDark ? 1 : 1.2
        gradient.colors = [resolve(CYLDemoStyle.gradientTop).cgColor, resolve(CYLDemoStyle.gradientBottom).cgColor]
        for (shape, wave) in zip(waveLayers, CYLDemoWaveBackdropView.waves) {
            shape.fillColor = resolve(CYLDemoStyle.wave).withAlphaComponent(wave.alpha * waveStrength).cgColor
        }
        CATransaction.commit()
    }

    /// Draws each wave one wavelength wider than the view and slides it by one wavelength, so the loop has no seam.
    @objc private func restartWaves() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (shape, wave) in zip(waveLayers, CYLDemoWaveBackdropView.waves) {
            let length = bounds.width * wave.length
            let middle = bounds.height * wave.baseline
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: bounds.height))
            for x in stride(from: 0, through: bounds.width + length + 4, by: 4) {
                let y = middle + wave.amplitude * sin(2 * .pi * x / length + wave.phase)
                path.addLine(to: CGPoint(x: x, y: y))
            }
            path.addLine(to: CGPoint(x: bounds.width + length + 4, y: bounds.height))
            path.close()
            shape.frame = bounds
            shape.path = path.cgPath
            shape.removeAnimation(forKey: CYLDemoWaveBackdropView.animationKey)
            guard !UIAccessibility.isReduceMotionEnabled else { continue }
            let slide = CABasicAnimation(keyPath: "transform.translation.x")
            slide.fromValue = 0
            slide.toValue = -length
            slide.duration = wave.period
            slide.repeatCount = .infinity
            slide.isRemovedOnCompletion = false
            shape.add(slide, forKey: CYLDemoWaveBackdropView.animationKey)
        }
        CATransaction.commit()
    }
}
