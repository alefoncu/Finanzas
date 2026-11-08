import AppKit
import SwiftUI

// Real AppKit items retain system sizing, compression, customization and Control Strip behavior.
struct TouchBarButton {
    let id: String
    let title: String
    var symbol: String? = nil
    var label: String? = nil
    var enabled = true
    var prominent = false
    let action: () -> Void
}

struct TouchBarSegment {
    let title: String
    var symbol: String? = nil
}

struct TouchBarSegments {
    let id: String
    let label: String
    let options: [TouchBarSegment]
    let selected: Int
    var enabled = true
    let select: (Int) -> Void
}

indirect enum TouchBarItem {
    case button(TouchBarButton)
    case segments(TouchBarSegments)
    case scrubber(TouchBarSegments)
    case popover(id: String, title: String, symbol: String, label: String, items: [TouchBarItem])
    case group(id: String, label: String, items: [TouchBarItem], alertStyle: Bool)

    var id: String {
        switch self {
        case .button(let button): return button.id
        case .segments(let segments), .scrubber(let segments): return segments.id
        case .popover(let id, _, _, _, _), .group(let id, _, _, _): return id
        }
    }

    var children: [TouchBarItem] {
        switch self {
        case .popover(_, _, _, _, let items), .group(_, _, let items, _): return items
        default: return []
        }
    }

    var structure: String {
        switch self {
        case .button: return "button:\(id)"
        case .scrubber(let value): return "scrubber:\(id):\(value.options.map(\.title))"
        case .segments(let value): return "segments:\(id):\(value.options.count)"
        case .popover: return "popover:\(id):\(children.map(\.structure))"
        case .group(_, _, _, let alert): return "group:\(id):\(alert):\(children.map(\.structure))"
        }
    }
}

struct TouchBarConfiguration {
    let id: String
    var priority = 0
    var items: [TouchBarItem]
    let defaults: [String]
    var principal: String? = nil
    var customizable = false
    var enabled = true
    var suppressesTyping = false
    var canPerform: () -> Bool = { true }

    var structure: String {
        "\(id):\(customizable):\(defaults):\(principal ?? ""):\(items.map(\.structure))"
    }
}

/// Keeps action targets alive and updates existing controls without replacing the bar on every keystroke.
@MainActor
final class NativeTouchBarController: NSObject, NSTouchBarDelegate, NSScrubberDataSource, NSScrubberDelegate {
    private(set) var configuration: TouchBarConfiguration
    private(set) var bar = NSTouchBar()
    private var definitions: [String: TouchBarItem] = [:]
    private var nativeItems: [String: NSTouchBarItem] = [:]
    private var targets: [String: Target] = [:]
    var isCurrent: () -> Bool = { true }

    init(_ configuration: TouchBarConfiguration) {
        self.configuration = configuration
        super.init()
        rebuild()
    }

    func update(_ configuration: TouchBarConfiguration) {
        let rebuildNeeded = self.configuration.structure != configuration.structure
        self.configuration = configuration
        if rebuildNeeded { rebuild() }
        else {
            index(configuration.items)
            for (id, item) in nativeItems { apply(definitions[id], to: item) }
        }
    }

    private func identifier(_ id: String) -> NSTouchBarItem.Identifier {
        if id == "space" { return .flexibleSpace }
        if id == "typing" { return .otherItemsProxy }
        return NSTouchBarItem.Identifier("com.finanzas.touchbar.\(configuration.id).\(id)")
    }

    private func index(_ items: [TouchBarItem]) {
        for item in items {
            definitions[item.id] = item
            index(item.children)
        }
    }

    private func rebuild() {
        dismissPopovers()
        definitions = [:]; nativeItems = [:]; targets = [:]
        index(configuration.items)
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = configuration.defaults.map(identifier)
        if let principal = configuration.principal { bar.principalItemIdentifier = identifier(principal) }
        if configuration.customizable {
            bar.customizationIdentifier = NSTouchBar.CustomizationIdentifier("com.finanzas.touchbar.\(configuration.id)")
            bar.customizationAllowedItemIdentifiers = configuration.items.map { identifier($0.id) } + [.flexibleSpace]
        }
        self.bar = bar
    }

    func dismissPopovers() {
        for item in nativeItems.values { (item as? NSPopoverTouchBarItem)?.dismissPopover(nil) }
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let definition = definitions.values.first(where: { self.identifier($0.id) == identifier }) else { return nil }
        if let existing = nativeItems[definition.id] { return existing }
        let item: NSTouchBarItem
        switch definition {
        case .button(let value):
            let target = Target(owner: self, id: value.id)
            targets[value.id] = target
            item = NSButtonTouchBarItem(identifier: identifier, title: value.title, target: target, action: #selector(Target.invoke(_:)))
        case .scrubber(let value):
            let scrubber = NSScrubber(frame: NSRect(x: 0, y: 0, width: 480, height: 30))
            scrubber.identifier = NSUserInterfaceItemIdentifier(value.id)
            let layout = NSScrubberFlowLayout()
            layout.itemSize = NSSize(width: 130, height: 30)
            layout.itemSpacing = 4
            scrubber.scrubberLayout = layout
            scrubber.translatesAutoresizingMaskIntoConstraints = false
            scrubber.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true
            let preferredWidth = scrubber.widthAnchor.constraint(equalToConstant: 480)
            preferredWidth.priority = .defaultHigh
            preferredWidth.isActive = true
            scrubber.heightAnchor.constraint(equalToConstant: 30).isActive = true
            scrubber.mode = .free
            scrubber.isContinuous = false
            scrubber.showsAdditionalContentIndicators = true
            scrubber.selectionBackgroundStyle = .roundedBackground
            scrubber.register(NSScrubberTextItemView.self, forItemIdentifier: NSUserInterfaceItemIdentifier("choice"))
            scrubber.dataSource = self
            scrubber.delegate = self
            scrubber.reloadData()
            let custom = NSCustomTouchBarItem(identifier: identifier)
            custom.view = scrubber
            item = custom
        case .segments(let value):
            let target = Target(owner: self, id: value.id)
            targets[value.id] = target
            let control = NSSegmentedControl(labels: value.options.map(\.title), trackingMode: .selectOne,
                                             target: target, action: #selector(Target.invoke(_:)))
            control.segmentStyle = .rounded
            control.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            let custom = NSCustomTouchBarItem(identifier: identifier)
            custom.view = control
            item = custom
        case .popover(_, _, _, _, let children):
            let popover = NSPopoverTouchBarItem(identifier: identifier)
            popover.showsCloseButton = true
            popover.popoverTouchBar = childBar(children)
            popover.pressAndHoldTouchBar = popover.popoverTouchBar
            item = popover
        case .group(_, let label, let children, let alertStyle):
            let group = alertStyle ? NSGroupTouchBarItem(alertStyleWithIdentifier: identifier) : NSGroupTouchBarItem(identifier: identifier)
            group.customizationLabel = label
            group.groupTouchBar = childBar(children)
            item = group
        }
        nativeItems[definition.id] = item
        apply(definition, to: item)
        return item
    }

    private func childBar(_ children: [TouchBarItem]) -> NSTouchBar {
        let result = NSTouchBar()
        result.delegate = self
        result.defaultItemIdentifiers = children.map { identifier($0.id) }
        return result
    }

    private func symbol(_ name: String?, label: String) -> NSImage? {
        guard let name else { return nil }
        return NSImage(systemSymbolName: name, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
    }

    private func apply(_ definition: TouchBarItem?, to item: NSTouchBarItem) {
        guard let definition else { return }
        switch definition {
        case .button(let value):
            guard let button = item as? NSButtonTouchBarItem else { return }
            button.title = value.title
            button.image = symbol(value.symbol, label: value.label ?? value.title)
            button.customizationLabel = value.label ?? value.title
            button.isEnabled = configuration.enabled && value.enabled
            button.bezelColor = value.prominent ? .controlAccentColor : nil
            button.view?.setAccessibilityLabel(value.label ?? value.title)
        case .segments(let value):
            guard let custom = item as? NSCustomTouchBarItem, let control = custom.view as? NSSegmentedControl else { return }
            custom.customizationLabel = value.label
            control.setAccessibilityLabel(value.label)
            control.isEnabled = configuration.enabled && value.enabled
            control.trackingMode = value.selected < 0 ? .momentary : .selectOne
            control.selectedSegment = value.selected
            for (index, option) in value.options.enumerated() {
                control.setImage(symbol(option.symbol, label: option.title), forSegment: index)
                control.setLabel(option.symbol == nil ? option.title : "", forSegment: index)
                control.setToolTip(option.title, forSegment: index)
                control.setWidth(option.symbol == nil ? 0 : (option.symbol?.hasPrefix("chevron.") == true ? 36 : 52), forSegment: index)
                control.setEnabled(configuration.enabled && value.enabled, forSegment: index)
            }
        case .scrubber(let value):
            guard let custom = item as? NSCustomTouchBarItem, let scrubber = custom.view as? NSScrubber else { return }
            custom.customizationLabel = value.label
            scrubber.setAccessibilityLabel(value.label)
            scrubber.selectedIndex = value.selected
            scrubber.alphaValue = configuration.enabled && value.enabled ? 1 : 0.4
        case .popover(_, let title, let name, let label, _):
            guard let popover = item as? NSPopoverTouchBarItem else { return }
            popover.collapsedRepresentationLabel = title
            popover.collapsedRepresentationImage = symbol(name, label: label)
            popover.customizationLabel = label
            popover.collapsedRepresentation.setAccessibilityLabel(label)
            (popover.collapsedRepresentation as? NSControl)?.isEnabled = configuration.enabled
        case .group: break
        }
    }

    func numberOfItems(for scrubber: NSScrubber) -> Int { scrubberDefinition(scrubber)?.options.count ?? 0 }

    func scrubber(_ scrubber: NSScrubber, viewForItemAt index: Int) -> NSScrubberItemView {
        let view = scrubber.makeItem(withIdentifier: NSUserInterfaceItemIdentifier("choice"), owner: nil) as! NSScrubberTextItemView
        if let value = scrubberDefinition(scrubber), value.options.indices.contains(index) {
            view.title = value.options[index].title
        } else { view.title = "" }
        return view
    }

    func scrubber(_ scrubber: NSScrubber, didSelectItemAt selectedIndex: Int) {
        guard let value = scrubberDefinition(scrubber),
              (nativeItems[value.id] as? NSCustomTouchBarItem)?.view === scrubber else { return }
        guard isCurrent(), configuration.enabled, configuration.canPerform(), value.enabled,
              value.options.indices.contains(selectedIndex) else { scrubber.selectedIndex = value.selected; return }
        dismissPopovers()
        value.select(selectedIndex)
    }

    private func scrubberDefinition(_ scrubber: NSScrubber) -> TouchBarSegments? {
        guard let id = scrubber.identifier?.rawValue, case .scrubber(let value) = definitions[id] else { return nil }
        return value
    }

    private func invoke(_ id: String, sender: Any?) {
        guard isCurrent(), configuration.enabled, configuration.canPerform(), let definition = definitions[id] else { return }
        switch definition {
        case .button(let value) where value.enabled:
            dismissPopovers()
            value.action()
        case .segments(let value) where value.enabled:
            guard let control = sender as? NSSegmentedControl, value.options.indices.contains(control.selectedSegment) else { return }
            dismissPopovers()
            value.select(control.selectedSegment)
        default: break
        }
    }

    @MainActor
    private final class Target: NSObject {
        weak var owner: NativeTouchBarController?
        let id: String
        init(owner: NativeTouchBarController, id: String) { self.owner = owner; self.id = id }
        @objc func invoke(_ sender: Any?) { owner?.invoke(id, sender: sender) }
    }
}

/// One owner per actual NSWindow: sheets and Settings cannot accidentally inherit main-window actions.
@MainActor
final class NativeTouchBarRegistry {
    private static let registries = NSMapTable<NSWindow, RegistryBox>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    private final class RegistryBox: NSObject { let value: NativeTouchBarRegistry; init(_ value: NativeTouchBarRegistry) { self.value = value } }
    private weak var window: NSWindow?
    private let previousBar: NSTouchBar?
    private var entries: [ObjectIdentifier: (controller: NativeTouchBarController, order: Int)] = [:]
    private var sequence = 0
    private weak var active: NativeTouchBarController?
    private var wasSuppressingTyping = false

    static func forWindow(_ window: NSWindow) -> NativeTouchBarRegistry {
        if let registry = registries.object(forKey: window) { return registry.value }
        let registry = NativeTouchBarRegistry(window)
        registries.setObject(RegistryBox(registry), forKey: window)
        return registry
    }

    private init(_ window: NSWindow) { self.window = window; previousBar = window.touchBar }

    func register(_ controller: NativeTouchBarController) {
        let key = ObjectIdentifier(controller)
        if entries[key] == nil { sequence += 1; entries[key] = (controller, sequence) }
        controller.isCurrent = { [weak self, weak controller] in
            guard let self, let controller else { return false }
            return self.active === controller && self.window?.attachedSheet == nil
        }
        refresh()
    }

    func unregister(_ controller: NativeTouchBarController) {
        entries.removeValue(forKey: ObjectIdentifier(controller))
        controller.dismissPopovers()
        controller.isCurrent = { false }
        refresh()
    }

    func refresh() {
        let selected = entries.values.max {
            if $0.controller.configuration.priority == $1.controller.configuration.priority { return $0.order < $1.order }
            return $0.controller.configuration.priority < $1.controller.configuration.priority
        }?.controller
        if active !== selected { active?.dismissPopovers() }
        active = selected
        let suppressesTyping = selected?.configuration.suppressesTyping == true
        if suppressesTyping && !wasSuppressingTyping { window?.makeFirstResponder(nil) }
        wasSuppressingTyping = suppressesTyping
        if let selected {
            if window?.touchBar !== selected.bar { window?.touchBar = selected.bar }
        } else if let window {
            window.touchBar = previousBar
            Self.registries.removeObject(forKey: window)
        }
    }
}

struct NativeTouchBarHost: NSViewRepresentable {
    let configuration: TouchBarConfiguration
    var isActive = true

    func makeNSView(context: Context) -> AttachmentView { AttachmentView(configuration, isActive: isActive) }
    func updateNSView(_ view: AttachmentView, context: Context) {
        view.controller.update(configuration)
        view.setActive(isActive)
        view.registry?.refresh()
    }
    static func dismantleNSView(_ view: AttachmentView, coordinator: ()) { view.detach() }

    final class AttachmentView: NSView {
        let controller: NativeTouchBarController
        var registry: NativeTouchBarRegistry?
        private var isActive: Bool
        init(_ configuration: TouchBarConfiguration, isActive: Bool) {
            self.isActive = isActive
            controller = NativeTouchBarController(configuration)
            super.init(frame: .zero)
            setAccessibilityElement(false)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard isActive, let window else { return }
            let registry = NativeTouchBarRegistry.forWindow(window)
            self.registry = registry
            registry.register(controller)
        }
        func setActive(_ active: Bool) {
            isActive = active
            if active, registry == nil, let window {
                let registry = NativeTouchBarRegistry.forWindow(window)
                self.registry = registry
                registry.register(controller)
            } else if !active { detach() }
        }
        func detach() { registry?.unregister(controller); registry = nil }
    }
}
