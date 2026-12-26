import AppKit
import UsageCore

/// One usage limit in the menu: its name and "% used", a bar, and when it resets.
/// The tick on the bar marks how much of the window's time has passed.
final class UsageBarView: NSView {
    private let name: String
    private var used: Double?
    private var progress: WindowProgress?
    private var resetText: String?
    private var dimmed: Bool

    /// Lines the text up with the menu's own items.
    private static let inset: CGFloat = 14
    private static let gap: CGFloat = 12
    private static let barHeight: CGFloat = 8
    private static let minWidth: CGFloat = 300

    private static let nameFont = NSFont.menuFont(ofSize: 0)
    private static let usedFont = NSFont.monospacedDigitSystemFont(ofSize: nameFont.pointSize, weight: .semibold)
    private static let smallFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)

    /// - Parameters:
    ///   - dimmed: the data is old, so the bar is drawn paler.
    ///   - exactTime: formats the reset time for the tooltip.
    init(name: String, window: UsageWindow?, length: WindowProgress.Length, now: Date, dimmed: Bool,
         exactTime: (Date) -> String) {
        self.name = name
        used = window?.utilization
        self.dimmed = dimmed
        let resetsAt = window?.resetsAt
        progress = resetsAt.flatMap { WindowProgress(resetsAt: $0, now: now, length: length) }
        resetText = resetsAt.map {
            let remaining = $0.timeIntervalSince(now)
            return remaining < 60 ? "Resets now" : "Resets in \(formatRemaining(remaining))"
        }
        super.init(frame: .zero)

        let content = Self.width(name, Self.nameFont) + Self.gap + Self.width(usedText, Self.usedFont)
        frame.size = NSSize(width: max(Self.minWidth, ceil(content) + 2 * Self.inset), height: 60)
        autoresizingMask = .width

        toolTip = resetsAt.map { "Resets \(exactTime($0))" }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        describe()
    }

    /// Shows the numbers of another view of the same limit.
    func update(from new: UsageBarView) {
        used = new.used
        progress = new.progress
        resetText = new.resetText
        dimmed = new.dimmed
        if toolTip != new.toolTip { toolTip = new.toolTip }
        describe()
        needsDisplay = true
    }

    private func describe() {
        setAccessibilityLabel([name, usedText, detailText].compactMap { $0 }.joined(separator: ", "))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    private var usedText: String {
        used.map { "\(Int($0.rounded()))% used" } ?? "–"
    }

    private var detailText: String? {
        guard let resetText else { return nil }
        return [resetText, progress?.text].compactMap { $0 }.joined(separator: " · ")
    }

    private static func width(_ s: String, _ font: NSFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: font]).width
    }

    override func draw(_ dirtyRect: NSRect) {
        let left = Self.inset, right = bounds.width - Self.inset

        func text(_ s: String, _ font: NSFont, _ color: NSColor, x: CGFloat, y: CGFloat) {
            (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: color])
        }
        text(name, Self.nameFont, .labelColor, x: left, y: 5)
        text(usedText, Self.usedFont, .labelColor, x: right - Self.width(usedText, Self.usedFont), y: 5)

        let bar = NSRect(x: left, y: 26, width: right - left, height: Self.barHeight)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: bar, xRadius: Self.barHeight / 2, yRadius: Self.barHeight / 2).addClip()
        NSColor.tertiaryLabelColor.setFill()
        bar.fill(using: .sourceOver)
        if let used {
            var fill = bar
            fill.size.width *= min(1, max(0, used / 100))
            NSColor.systemOrange.withAlphaComponent(dimmed ? 0.45 : 1).setFill()
            fill.fill(using: .sourceOver)
        }
        NSGraphicsContext.restoreGraphicsState()

        if let progress {
            let x = min(bar.maxX - 2, max(bar.minX, bar.minX + bar.width * progress.fraction - 1))
            NSColor.labelColor.setFill()
            NSRect(x: x, y: bar.minY - 2, width: 2, height: bar.height + 4).fill(using: .sourceOver)
        }

        if let detailText {
            text(detailText, Self.smallFont, .secondaryLabelColor, x: left, y: 39)
        }
    }
}
