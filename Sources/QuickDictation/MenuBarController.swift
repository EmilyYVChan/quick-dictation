import AppKit
import DictationCore
import ServiceManagement

/// The status item: icon, status line and menu. Rebuilds the menu each time it opens.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    var onSelectLanguage: ((DictationLanguage) -> Void)?
    var onToggleLogin: ((Bool) -> Void)?
    var onOpenSettings: ((Permissions.Pane) -> Void)?
    var onQuit: (() -> Void)?

    var currentLanguage: DictationLanguage = .uk
    /// Missing permissions, each offered as an "Open Settings…" item.
    var missingPanes: () -> [Permissions.Pane] = { [] }

    /// True while the menu is being shown (used to avoid pasting into our own menu).
    private(set) var isMenuOpen = false

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var status = DictationStateMachine.readyStatus

    override init() {
        super.init()
        menu.delegate = self
        item.menu = menu
        setIcon(.idle)
    }

    func setIcon(_ state: IconState) {
        let (symbol, tint): (String, NSColor?) = switch state {
        case .idle: ("mic", nil)
        case .recording: ("mic.fill", .systemRed)
        case .transcribing: ("ellipsis.circle", nil)
        }
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Quick Dictation")
        item.button?.contentTintColor = tint
    }

    func setStatus(_ text: String) {
        status = text
        item.button?.toolTip = text
    }

    /// Show a short message beside the icon in the menu bar (nil clears it).
    /// The menu's status line is only seen when the menu is open, so brief
    /// outcomes ("Nothing heard", "App changed — text copied") go here too.
    func setBanner(_ text: String?) {
        item.button?.title = text.map { " \($0)" } ?? ""
        item.button?.imagePosition = .imageLeft
    }

    func menuWillOpen(_ menu: NSMenu) { isMenuOpen = true }
    func menuDidClose(_ menu: NSMenu) { isMenuOpen = false }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let statusItem = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        menu.addItem(statusItem)
        menu.addItem(.separator())

        let languageMenu = NSMenu()
        for language in DictationLanguage.allCases {
            let title = language == .uk ? "\(language.displayName) (default)" : language.displayName
            let entry = NSMenuItem(title: title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = language.rawValue
            entry.state = language == currentLanguage ? .on : .off
            languageMenu.addItem(entry)
        }
        let languageItem = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)

        let login = NSMenuItem(title: "Start at login", action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        let missing = missingPanes()
        if !missing.isEmpty {
            menu.addItem(.separator())
            for pane in missing {
                let name = switch pane {
                case .accessibility: "Accessibility"
                case .microphone: "Microphone"
                case .speechRecognition: "Speech Recognition"
                }
                let entry = NSMenuItem(title: "Open Settings… (\(name))", action: #selector(openSettings(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = name
                menu.addItem(entry)
            }
        }

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Quick Dictation", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let language = DictationLanguage(rawValue: raw) else { return }
        onSelectLanguage?(language)
    }

    @objc private func toggleLogin(_ sender: NSMenuItem) {
        onToggleLogin?(sender.state != .on)
    }

    @objc private func openSettings(_ sender: NSMenuItem) {
        let pane: Permissions.Pane = switch sender.representedObject as? String {
        case "Microphone": .microphone
        case "Speech Recognition": .speechRecognition
        default: .accessibility
        }
        onOpenSettings?(pane)
    }

    @objc private func quit() { onQuit?() }
}
