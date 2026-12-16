// Build and run from the repository root with a logged-in macOS desktop.
// swiftc LyricsX/Controller/NotchLyricsPanel.swift Tools/PanelSmoke.swift -o /tmp/lyricsx-panel-smoke
// /tmp/lyricsx-panel-smoke

import AppKit

@main
struct PanelSmoke {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "LyricsX"
        let panel = NotchLyricsPanel(statusButton: item.button)
        let label = panel.contentView!.subviews.compactMap { $0 as? NSTextField }.first!
        let display: NSScreen
        let left: NSRect?
        if #available(macOS 12, *), let screen = NSScreen.screens.first(where: { $0.auxiliaryTopLeftArea?.isEmpty == false }) {
            display = screen
            left = screen.auxiliaryTopLeftArea
        } else {
            display = NSScreen.screens[0]
            left = nil
        }
        let edge = left?.maxX ?? display.frame.midX
        let available = edge - display.frame.minX
        let maxWidth = floor(available - min(120, available * 0.2))
        let center = left?.midY ?? display.frame.maxY - NSStatusBar.system.thickness / 2
        precondition(panel.ignoresMouseEvents && !panel.canBecomeKey && !panel.canBecomeMain)
        precondition(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))
        precondition(label.font == item.button?.font && label.textColor == .controlTextColor)
        precondition(label.alignment == .right && label.maximumNumberOfLines == 1)
        let lines = ["  一起听海  ", "Stars\nand moon", "The last train crosses the river",
                     String(repeating: "Long line ", count: Int(available))]
        for line in lines {
            panel.displayLine(line)
            precondition(panel.isVisible)
            precondition(abs(panel.frame.maxX - edge) <= 1 && abs(panel.frame.midY - center) <= 1)
            precondition(panel.frame.width <= maxWidth)
            precondition(!label.stringValue.contains("\n"))
            if label.intrinsicContentSize.width + 20 <= maxWidth {
                precondition(label.frame.width >= label.intrinsicContentSize.width + 4)
            } else {
                precondition(panel.frame.width == maxWidth && label.lineBreakMode == .byTruncatingMiddle)
            }
        }
        // Exercise the panel directly without moving the user's pointer.
        let hover = NSEvent.mouseEvent(with: .mouseMoved,
            location: NSPoint(x: panel.frame.width - 16, y: panel.frame.height / 2),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
        panel.sendEvent(hover)
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        precondition(panel.isVisible)
        panel.displayLine("下一句")
        precondition(panel.isVisible && label.stringValue == "下一句")
        panel.displayLine("")
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: app)
        precondition(!panel.isVisible)
        panel.displayLine("下一句")
        precondition(panel.isVisible && label.stringValue == "下一句")
        panel.displayLine(" \n ")
        precondition(!panel.isVisible)
        print("PASS: alignment, pointer movement, updates, restore and empty line")
    }
}
