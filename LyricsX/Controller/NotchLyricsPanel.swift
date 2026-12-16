// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Cocoa

/// The system owns status item placement. This panel only draws the current line.
final class NotchLyricsPanel: NSPanel {
    private let label = NSTextField()
    private weak var statusButton: NSStatusBarButton?
    private var appearanceObservation: NSKeyValueObservation?

    init(statusButton: NSStatusBarButton?) {
        self.statusButton = statusButton
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = true
        backgroundColor = .white
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        animationBehavior = .none
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        label.isEditable = false
        label.isSelectable = false
        label.isBordered = false
        label.isBezeled = false
        label.drawsBackground = false
        label.textColor = .controlTextColor
        label.font = statusButton?.font ?? .menuBarFont(ofSize: 0)
        label.alignment = .right
        label.maximumNumberOfLines = 1
        label.cell?.usesSingleLineMode = true
        label.lineBreakMode = .byTruncatingMiddle
        contentView?.addSubview(label)

        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(reposition),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        if #available(macOS 10.14, *) {
            appearanceObservation = statusButton?.observe(\.effectiveAppearance, options: [.initial]) { [weak self] _, _ in
                self?.matchMenuBar()
            }
        }
    }

    // The menu bar can have a different appearance from the preferences window.
    @available(macOS 10.14, *)
    private func matchMenuBar() {
        let style = statusButton?.effectiveAppearance ?? NSApp.effectiveAppearance
        let dark = style.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        backgroundColor = dark ? .black : .white
    }

    // Borderless windows would otherwise be pushed below the menu bar on some displays.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func displayLine(_ text: String) {
        let line = text.split(whereSeparator: { $0.isNewline })
            .joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard line != label.stringValue else { return }
        label.stringValue = line
        reposition()
    }

    private static func topLeftArea() -> NSRect? {
        let screens = NSScreen.screens
        if #available(macOS 12.0, *) {
            for screen in screens {
                if let left = screen.auxiliaryTopLeftArea, !left.isEmpty {
                    return left
                }
            }
        }
        guard let display = screens.first?.frame else { return nil }
        let height = NSStatusBar.system.thickness
        return NSRect(x: display.minX, y: display.maxY - height,
                      width: display.width / 2, height: height)
    }

    @objc private func reposition() {
        guard !label.stringValue.isEmpty, let left = Self.topLeftArea() else {
            orderOut(nil)
            return
        }
        if #available(macOS 10.14, *) {
            matchMenuBar()
        }
        // Keep space for the Apple menu and app name. Long lines may cover the other menus.
        let maxWidth = floor(left.width - min(120, left.width * 0.2))
        let size = label.intrinsicContentSize
        let width = min(maxWidth, ceil(size.width) + 20)
        let rect = NSRect(x: left.maxX - width, y: left.minY, width: width, height: left.height)
        setFrame(rect, display: false)
        label.frame = NSRect(x: 6, y: (left.height - size.height) / 2,
                             width: width - 12, height: size.height)
        if !isVisible {
            order(.below, relativeTo: 0)
        }
    }
}
