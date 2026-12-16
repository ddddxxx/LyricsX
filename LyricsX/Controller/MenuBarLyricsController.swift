//
//  MenuBarLyrics.swift
//  LyricsX - https://github.com/ddddxxx/LyricsX
//
//  This Source Code Form is subject to the terms of the Mozilla Public
//  License, v. 2.0. If a copy of the MPL was not distributed with this
//  file, You can obtain one at https://mozilla.org/MPL/2.0/.
//

import Cocoa
import CXExtensions
import CXShim
import GenericID
import LyricsCore
import MusicPlayer
import OpenCC
import SwiftCF
import AccessibilityExt

class MenuBarLyricsController {
    
    static let shared = MenuBarLyricsController()
    
    let statusItem: NSStatusItem
    private var lyricsItem: NSStatusItem?
    private var lyricsPanel: NotchLyricsPanel?
    private var disclosureItem: NSStatusItem?
    private var showingMenuItems = false
    private let buttonImage = #imageLiteral(resourceName: "status_bar_icon")
    private let iconWidth: CGFloat = 16
    
    private var screenLyrics = ""

    private var cancelBag = Set<AnyCancellable>()
    
    private init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let controller = AppController.shared
        controller.$currentLyrics.combineLatest(controller.$currentLineIndex)
            .receive(on: DispatchQueue.lyricsDisplay.cx)
            .map { lyrics, index -> String in
                guard let lyrics = lyrics, let index = index, lyrics.lines.indices.contains(index) else {
                    return ""
                }
                let line = lyrics.lines[index].content
                if let converter = ChineseConverter.shared, lyrics.metadata.language?.hasPrefix("zh") == true {
                    return converter.convert(line)
                }
                return line
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main.cx)
            .sink { [weak self] line in
                self?.screenLyrics = line
                self?.updateStatusItem()
            }
            .store(in: &cancelBag)
        selectedPlayer.playbackStateWillChange
            .signal()
            .receive(on: DispatchQueue.main.cx)
            .invoke(MenuBarLyricsController.updateStatusItem, weaklyOn: self)
            .store(in: &cancelBag)
        workspaceNC.cx
            .publisher(for: NSWorkspace.didActivateApplicationNotification)
            .signal()
            .invoke(MenuBarLyricsController.updateStatusItem, weaklyOn: self)
            .store(in: &cancelBag)
        defaults.publisher(for: [.menuBarLyricsEnabled, .pinMenuBarLyrics, .combinedMenubarLyrics,
                                 .disableLyricsWhenPaused, .disableLyricsWhenSreenShot])
            .prepend()
            .receive(on: DispatchQueue.main.cx)
            .invoke(MenuBarLyricsController.updateStatusItem, weaklyOn: self)
            .store(in: &cancelBag)
    }
    
    @objc private func updateStatusItem() {
        let enabled = defaults[.menuBarLyricsEnabled]
        let pinned = enabled && defaults[.pinMenuBarLyrics]
        let hasLine = enabled && !screenLyrics.isEmpty
            && (!defaults[.disableLyricsWhenPaused] || selectedPlayer.playbackState.isPlaying)
        updateDisclosureItem(enabled: pinned)

        if pinned {
            lyricsItem = nil
            setImageStatusItem()
            if lyricsPanel == nil {
                lyricsPanel = NotchLyricsPanel(statusButton: statusItem.button)
            }
            lyricsPanel?.sharingType = defaults[.disableLyricsWhenSreenShot] ? .none : .readOnly
            lyricsPanel?.displayLine(hasLine && !showingMenuItems ? screenLyrics : "")
            return
        }

        lyricsPanel?.displayLine("")
        lyricsPanel = nil
        if !hasLine {
            setImageStatusItem()
            lyricsItem = nil
        } else if defaults[.combinedMenubarLyrics] {
            updateCombinedStatusLyrics()
        } else {
            updateSeparateStatusLyrics()
        }
    }

    // The system's overflow control disappears when all icons fit. Keep a separate
    // switch for leaving the underlying menus exposed across lyric changes.
    private func updateDisclosureItem(enabled: Bool) {
        if enabled && disclosureItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: iconWidth)
            item.button?.target = self
            item.button?.action = #selector(toggleMenuItems)
            disclosureItem = item
            updateDisclosureIcon()
        } else if !enabled, let item = disclosureItem {
            NSStatusBar.system.removeStatusItem(item)
            disclosureItem = nil
            showingMenuItems = false
        }
    }

    @objc private func toggleMenuItems() {
        showingMenuItems.toggle()
        updateDisclosureIcon()
        updateStatusItem()
    }

    private func updateDisclosureIcon() {
        guard let button = disclosureItem?.button else { return }
        let title = showingMenuItems
            ? NSLocalizedString("Restore notch lyrics", comment: "Menu bar switch")
            : NSLocalizedString("Reveal menu bar items", comment: "Menu bar switch")
        button.toolTip = title
        button.setAccessibilityLabel(title)
        if #available(macOS 11, *) {
            let symbol = showingMenuItems ? "chevron.right.2" : "chevron.left.2"
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        } else {
            button.title = showingMenuItems ? "»" : "«"
        }
    }

    private func updateSeparateStatusLyrics() {
        setImageStatusItem()
        
        if lyricsItem == nil {
            lyricsItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            lyricsItem?.highlightMode = false
        }
        lyricsItem?.title = screenLyrics
    }
    
    private func updateCombinedStatusLyrics() {
        lyricsItem = nil
        
        setTextStatusItem(string: screenLyrics)
        if statusItem.isVisibe {
            return
        }
        
        // truncation
        var components = screenLyrics.components(options: [.byWords])
        while !components.isEmpty, !statusItem.isVisibe {
            components.removeLast()
            let proposed = components.joined() + "..."
            setTextStatusItem(string: proposed)
        }
    }
    
    private func setTextStatusItem(string: String) {
        statusItem.title = string
        statusItem.image = nil
        statusItem.length = NSStatusItem.variableLength
    }
    
    private func setImageStatusItem() {
        statusItem.title = ""
        statusItem.image = buttonImage
        statusItem.length = disclosureItem == nil ? 30 : iconWidth
    }
}

// MARK: - Status Item Visibility

private extension NSStatusItem {
    
    var isVisibe: Bool {
        guard let buttonFrame = button?.frame,
            let frame = button?.window?.convertToScreen(buttonFrame) else {
                return false
        }
        
        let point = CGPoint(x: frame.midX, y: frame.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else {
            return false
        }
        let carbonPoint = CGPoint(x: point.x, y: screen.frame.height - point.y - 1)
        
        guard let element = try? AXUIElement.systemWide().element(at: carbonPoint),
            let pid = try? element.pid() else {
            return false
        }
        
        return getpid() == pid
    }
}

private extension String {
    
    func components(options: String.EnumerationOptions) -> [String] {
        var components: [String] = []
        let range = Range(uncheckedBounds: (startIndex, endIndex))
        enumerateSubstrings(in: range, options: options) { _, _, range, _ in
            components.append(String(self[range]))
        }
        return components
    }
}
