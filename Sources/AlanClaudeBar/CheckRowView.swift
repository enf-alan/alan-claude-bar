import AppKit

/// A setting with a checkmark in the menu. macOS closes a menu when a normal item is
/// clicked; a view gets the click itself, so the menu stays open for the next one.
/// It draws the title, checkmark and highlight of the menu item it belongs to.
final class CheckRowView: NSView {
    /// Menus got taller, rounder rows in macOS 26.
    private static let isRound = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
    private static let height: CGFloat = isRound ? 24 : 22
    private static let checkX: CGFloat = isRound ? 13 : 10
    private static let titleX: CGFloat = isRound ? 30 : 24
    private static let trailing: CGFloat = 16
    private static let font = NSFont.menuFont(ofSize: 0)

    /// A menu item that shows its state as a checkmark and calls `action` without closing the menu.
    static func item(_ title: String, _ action: Selector, target: AnyObject, on: Bool) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: action, keyEquivalent: "")
        mi.target = target
        mi.state = on ? .on : .off
        // Without an image for "off", macOS drops the checkmark column when nothing is on,
        // and every other title in the menu would move on a click.
        mi.offStateImage = NSImage(size: NSSize(width: 13, height: 13))
        mi.view = CheckRowView(title: title)
        return mi
    }

    private init(title: String) {
        let width = (title as NSString).size(withAttributes: [.font: Self.font]).width
        super.init(frame: NSRect(x: 0, y: 0, width: ceil(Self.titleX + width + Self.trailing), height: Self.height))
        autoresizingMask = .width
        setAccessibilityElement(false) // the menu item itself is read out and can be pressed
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A click makes the menu drop its highlight. The pointer is still on the row, so keep
    /// drawing it until the pointer leaves.
    private var clicked = false {
        didSet { needsDisplay = true }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseExited(with event: NSEvent) { clicked = false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        clicked = false // the menu was opened or closed
    }

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)),
              let item = enclosingMenuItem, item.isEnabled, let action = item.action else { return }
        clicked = true
        NSApp.sendAction(action, to: item.target, from: item)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let item = enclosingMenuItem else { return }
        var color = item.isEnabled ? NSColor.labelColor : NSColor.disabledControlTextColor
        if (item.isHighlighted || clicked) && item.isEnabled {
            let radius: CGFloat = Self.isRound ? 8 : 4
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: radius, yRadius: radius).fill()
            color = .selectedMenuItemTextColor
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: color]
        let title = item.title as NSString
        let y = (bounds.height - title.size(withAttributes: attributes).height) / 2
        title.draw(at: NSPoint(x: Self.titleX, y: y), withAttributes: attributes)

        if item.state == .on {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
                .applying(.init(paletteColors: [color]))
            if let check = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                check.draw(at: NSPoint(x: Self.checkX, y: (bounds.height - check.size.height) / 2),
                           from: .zero, operation: .sourceOver, fraction: 1)
            }
        }
    }
}
