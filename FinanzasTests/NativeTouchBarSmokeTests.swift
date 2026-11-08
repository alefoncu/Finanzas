#if TOUCH_BAR_SMOKE_TEST
import AppKit

/// Runs in a standalone AppKit process with synthetic controls; never opens Finanzas or its store.
@main
@MainActor
struct NativeTouchBarSmokeTests {
    static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        precondition(condition(), message)
    }

    static func item(_ controller: NativeTouchBarController, _ id: String) -> NSTouchBarItem {
        controller.bar.item(forIdentifier: NSTouchBarItem.Identifier("com.finanzas.touchbar.\(controller.configuration.id).\(id)"))!
    }

    static func click(_ button: NSButtonTouchBarItem) {
        _ = NSApp.sendAction(button.action!, to: button.target, from: button)
    }

    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        var oldCalls = 0
        var newCalls = 0
        var permitted = true
        var configuration = TouchBarConfiguration(id: "test", items: [
            .button(TouchBarButton(id: "save", title: "Save", prominent: true, action: { oldCalls += 1 }))
        ], defaults: ["save", "typing"], principal: "save", customizable: true, canPerform: { permitted })
        let controller = NativeTouchBarController(configuration)
        let save = item(controller, "save") as! NSButtonTouchBarItem
        click(save)
        expect(oldCalls == 1, "Buttons dispatch their real action")
        expect(save.bezelColor == .controlAccentColor, "Only the primary action receives the native accent bezel")
        expect(controller.bar.customizationIdentifier != nil, "Main bars support system customization")
        expect(controller.bar.defaultItemIdentifiers.contains(.otherItemsProxy), "Typing controls have a responder-chain slot")
        let originalBar = controller.bar
        configuration.items = [.button(TouchBarButton(id: "save", title: "Updated", action: { newCalls += 1 }))]
        controller.update(configuration)
        expect(controller.bar === originalBar, "State updates must preserve bar identity and customization")
        expect(save.title == "Updated", "Native items update in place")
        click(save)
        expect(newCalls == 1 && oldCalls == 1, "Retained targets must use the latest action closure")
        permitted = false
        click(save)
        expect(newCalls == 1, "Execution checks live lock/modal state, not only visual disabled state")
        permitted = true
        configuration.items = [.button(TouchBarButton(id: "save", title: "Updated", enabled: false, action: { newCalls += 1 }))]
        controller.update(configuration)
        click(save)
        expect(newCalls == 1 && !save.isEnabled, "An invalid form disables its confirm action without disabling Cancel")
        configuration.items = [.button(TouchBarButton(id: "save", title: "Updated", action: { newCalls += 1 }))]
        configuration.enabled = false
        controller.update(configuration)
        expect(!save.isEnabled, "Disabled state reaches the native control")
        click(save)
        expect(newCalls == 1, "Disabled targets cannot save")

        var selected = -1
        let choices = NativeTouchBarController(TouchBarConfiguration(id: "choices", items: [
            .popover(id: "navigation", title: "", symbol: "sidebar.left", label: "Sections", items: [
                .segments(TouchBarSegments(id: "sections", label: "Sections", options: [
                    TouchBarSegment(title: "Dashboard", symbol: "house"), TouchBarSegment(title: "Transactions", symbol: "list.bullet")
                ], selected: 0, select: { selected = $0 }))
            ]),
            .group(id: "actions", label: "Save", items: [
                .button(TouchBarButton(id: "cancel", title: "Cancel", action: {})),
                .button(TouchBarButton(id: "confirm", title: "Save", enabled: false, prominent: true, action: {}))
            ], alertStyle: true),
            .scrubber(TouchBarSegments(id: "categories", label: "Category", options: [
                TouchBarSegment(title: "Housing"), TouchBarSegment(title: "Transport")
            ], selected: 0, select: { selected = $0 }))
        ], defaults: ["navigation", "categories"]))
        let group = item(choices, "actions") as! NSGroupTouchBarItem
        expect(group.groupTouchBar.defaultItemIdentifiers.count == 2, "Sheet actions use a native alert-style group")
        expect(!(item(choices, "confirm") as! NSButtonTouchBarItem).isEnabled && (item(choices, "cancel") as! NSButtonTouchBarItem).isEnabled,
               "The sheet's Cancel remains available when Save is invalid")
        let popover = item(choices, "navigation") as! NSPopoverTouchBarItem
        expect(popover.showsCloseButton && popover.pressAndHoldTouchBar != nil, "Navigation has native tap/hold and close behavior")
        let segments = (item(choices, "sections") as! NSCustomTouchBarItem).view as! NSSegmentedControl
        expect(segments.selectedSegment == 0 && segments.image(forSegment: 1) != nil, "Segments reflect selection and system symbols")
        segments.selectedSegment = 1
        _ = NSApp.sendAction(segments.action!, to: segments.target, from: segments)
        expect(selected == 1, "Native segments dispatch selection")
        let scrubber = (item(choices, "categories") as! NSCustomTouchBarItem).view as! NSScrubber
        expect(choices.numberOfItems(for: scrubber) == 2 && scrubber.mode == .free, "Categories scroll with a native free-mode scrubber")
        choices.scrubber(scrubber, didSelectItemAt: 0)
        expect(selected == 0, "Category selection dispatches through its real binding")
        let delayedItem = choices.scrubber(scrubber, viewForItemAt: 99) as! NSScrubberTextItemView
        expect(delayedItem.title.isEmpty, "A delayed layout request after shrinking categories must not index outside the new data")
        var replacement = choices.configuration
        replacement.items = [.scrubber(TouchBarSegments(id: "categories", label: "Income category", options: [
            TouchBarSegment(title: "Salary")
        ], selected: 0, select: { _ in selected = 99 }))]
        choices.update(replacement)
        choices.scrubber(scrubber, didSelectItemAt: 0)
        expect(selected == 0, "A retired category picker must not dispatch into a newer draft type")
        let replacementScrubber = (item(choices, "categories") as! NSCustomTouchBarItem).view as! NSScrubber
        choices.scrubber(replacementScrubber, didSelectItemAt: 0)
        expect(selected == 99, "The replacement category picker uses the current draft binding")

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        let previousBar = NSTouchBar()
        window.touchBar = previousBar
        let field = NSTextField(frame: NSRect(x: 10, y: 10, width: 200, height: 24))
        window.contentView!.addSubview(field)
        _ = window.makeFirstResponder(field)
        let fieldResponder = window.firstResponder
        let registry = NativeTouchBarRegistry.forWindow(window)
        configuration.enabled = true
        controller.update(configuration)
        registry.register(controller)
        expect(window.firstResponder === fieldResponder, "Installing a Touch Bar must never steal text-field focus")
        var context = TouchBarConfiguration(id: "context", priority: 10, items: [], defaults: [])
        let contextual = NativeTouchBarController(context)
        registry.register(contextual)
        expect(window.touchBar === contextual.bar, "Section controls replace the fallback bar")
        click(save)
        expect(newCalls == 1, "A hidden section cannot execute stale actions")
        registry.unregister(contextual)
        expect(window.touchBar === controller.bar, "Leaving the context restores the fallback bar")
        click(save)
        expect(newCalls == 2, "The restored bar remains functional")
        context.priority = 100
        context.suppressesTyping = true
        contextual.update(context)
        registry.register(contextual)
        expect(window.firstResponder !== fieldResponder, "Locking removes the field editor and its typing suggestions")
        registry.unregister(contextual)
        registry.unregister(controller)
        expect(window.touchBar === previousBar, "Removing the last host restores the window's original bar")
        click(save)
        expect(newCalls == 2, "Detached targets remain inert")
        let attachment = NativeTouchBarHost.AttachmentView(configuration, isActive: true)
        window.contentView!.addSubview(attachment)
        expect(window.touchBar === attachment.controller.bar, "SwiftUI's background attachment registers with its real NSWindow")
        attachment.setActive(false)
        expect(window.touchBar === previousBar, "Navigation disappearance unregisters even when AppKit retains the view")
        attachment.setActive(true)
        expect(window.touchBar === attachment.controller.bar, "Navigation reappearance restores the section's native bar")
        attachment.removeFromSuperview()
        expect(window.touchBar === previousBar, "Removing the attachment performs complete teardown")
        let secondWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        let secondAttachment = NativeTouchBarHost.AttachmentView(context, isActive: true)
        secondWindow.contentView!.addSubview(secondAttachment)
        expect(secondWindow.touchBar === secondAttachment.controller.bar && window.touchBar === previousBar,
               "Settings and sheets own independent bars rather than replacing the main window's bar")
        secondAttachment.removeFromSuperview()
        print("Touch Bar AppKit smoke checks passed: native items, live actions, validation, customization, focus, context, lock and teardown.")
    }
}
#endif
