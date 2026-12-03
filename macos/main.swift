import AppKit
import ApplicationServices
import ServiceManagement

let defaultPetScale = 0.6

func ignoresPetMouse(clickThrough: Bool, optionDown: Bool, alpha: CGFloat) -> Bool {
    alpha <= 0 || (clickThrough && !optionDown)
}

func initialPrivateSharing(_ setting: Any?) -> Bool {
    setting == nil || (setting as? Bool) == true
}

func initialPetScale(_ savedScale: Double?) -> Double {
    guard let savedScale, savedScale.isFinite, savedScale >= 0 else { return defaultPetScale }
    return min(1, savedScale)
}

private enum LoginAtStartup {
    private static let label = "io.github.gwtt.WheekKeys.login"
    private static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    private static func legacy() throws -> String? {
        guard FileManager.default.fileExists(atPath: plist.path) else { return nil }
        let data = try Data(contentsOf: plist)
        guard let value = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              value["Label"] as? String == label,
              let args = value["ProgramArguments"] as? [String], args.count == 3,
              args[0] == "/usr/bin/open", args[1] == "-a" else {
            throw NSError(domain: "LoginAtStartup", code: 1, userInfo: [NSLocalizedDescriptionKey: "登录启动文件格式异常，请检查 ~/Library/LaunchAgents/\(label).plist"])
        }
        return args[2]
    }
    static func state() throws -> (enabled: Bool, pending: Bool, message: String) {
        if let path = try legacy() {
            return (true, false, path == Bundle.main.bundleURL.path ? "" : "应用位置已变，请关闭后重新开启")
        }
        if #available(macOS 13.0, *) {
            switch SMAppService.mainApp.status {
            case .enabled: return (true, false, "")
            case .notRegistered: return (false, false, "")
            case .requiresApproval: return (false, true, "待批准，请在系统设置的登录项中允许")
            default: throw NSError(domain: "LoginAtStartup", code: 2, userInfo: [NSLocalizedDescriptionKey: "无法读取系统登录项状态，请确认应用已安装。"])
            }
        }
        return (false, false, "")
    }
    static func setEnabled(_ enabled: Bool) throws {
        let hasLegacy = try legacy() != nil
        if !enabled && hasLegacy { try FileManager.default.removeItem(at: plist) }
        if #available(macOS 13.0, *) {
            let status = SMAppService.mainApp.status
            if enabled && !hasLegacy && status != .enabled && status != .requiresApproval { try SMAppService.mainApp.register() }
            if !enabled && (status == .enabled || status == .requiresApproval) { try SMAppService.mainApp.unregister() }
        } else if enabled && !hasLegacy {
            let app = Bundle.main.bundleURL
            guard app.pathExtension == "app" else {
                throw NSError(domain: "LoginAtStartup", code: 3, userInfo: [NSLocalizedDescriptionKey: "请从应用包启动后再开启开机自启。"])
            }
            let value: [String: Any] = ["Label": label, "ProgramArguments": ["/usr/bin/open", "-a", app.path], "RunAtLoad": true]
            let data = try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
            try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: plist, options: .atomic)
        }
    }
}

private final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private let todos = DeskTodos()
    private var roomNotice = ""
    private var displaySign: String { todos.displaySign(fallback: roomNotice) }
    private var window: PetPanel!
    private var pet: PetView!
    private var statusItem: NSStatusItem!
    private var settingsPopover: NSPopover?
    private var settingsController: PetSettingsViewController?
    private var eventTap: CFMachPort?
    private var eventSource: CFRunLoopSource?
    private var tabletInput = TabletInput()
    private var skinID = PetSkin.all[0].id
    private var nickname = ""
    private var scale = defaultPetScale
    private var clickThrough = false
    private var optionDown = false
    private var optionTimer: Timer?
    private var showLabels = true
    private let anonymousInput = AnonymousKeyboardInput()
    private var manuallyHidden = false
    private var inputTimer: Timer?
    private var heldModifiers = Set<UInt16>()
    private var countsDirty = false
    private var opacity = 1.0
    private var deskSkin = "meadow"
    private var cursorThemeID = "system"
    private var keyCount: UInt64 = 0
    private var clickCount: UInt64 = 0
    private let updater = PetUpdateChecker()
    private var installingUpdate = false
    private let peers = LocalPeers()
    private let friends = FriendDesktop()
    private let baseSize = NSSize(width: 310, height: 238.7)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        checkForUpdate()
        opacity = min(1, max(0, defaults.object(forKey: "opacity") as? Double ?? 1))
        let savedDesk = defaults.string(forKey: "deskSkin")
        deskSkin = PetView.deskSkins.first { $0.id == savedDesk }?.id ?? "meadow"
        cursorThemeID = CursorTheme.named(defaults.string(forKey: "cursorTheme")).id
        if cursorThemeID != "system" {
            _ = CursorThemeApplier.apply(CursorTheme.named(cursorThemeID))
        }
        skinID = PetSkin.named(defaults.string(forKey: "skin")).id
        nickname = LocalPeers.normalizedNickname(defaults.string(forKey: "nickname") ?? "") ?? ""
        scale = initialPetScale(defaults.object(forKey: "scale") as? Double)
        clickThrough = defaults.bool(forKey: "clickThrough")
        showLabels = defaults.object(forKey: "showKeyLabels") as? Bool ?? true
        keyCount = min(UInt64(Int64.max), UInt64(defaults.string(forKey: "keyCount") ?? "0") ?? 0)
        clickCount = min(UInt64(Int64.max), UInt64(defaults.string(forKey: "clickCount") ?? "0") ?? 0)

        let windowScale = scale > 0 ? scale : defaultPetScale
        let petSize = NSSize(width: baseSize.width * windowScale, height: baseSize.height * windowScale)
        pet = PetView(frame: NSRect(origin: .zero, size: petSize))
        roomNotice = LocalPeers.normalizedText(defaults.string(forKey: "signText") ?? "", limit: LocalPeers.signLimit) ?? ""
        peers.signText = displaySign
        pet.signText = peers.signText
        pet.actionTodoID = todos.current?.id
        let size = pet.windowSize(forPetSize: petSize)
        let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var origin = NSPoint(x: visible.maxX - size.width - 20, y: visible.minY + 20)
        if defaults.object(forKey: "windowX") != nil, defaults.object(forKey: "windowY") != nil {
            let saved = NSRect(x: defaults.double(forKey: "windowX"), y: defaults.double(forKey: "windowY"), width: size.width, height: size.height)
            if let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(saved) }) {
                origin = saved.origin
                origin.x = max(screen.visibleFrame.minX, min(origin.x, screen.visibleFrame.maxX - size.width))
            }
        }
        window = PetPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isMovableByWindowBackground = true
        updateWindowAppearance()
        window.delegate = self
        pet.frame.size = size
        pet.autoresizingMask = [.width, .height]
        pet.selectSkin(skinID)
        pet.showKeyLabels = showLabels
        pet.deskSkinID = deskSkin
        pet.accessories = PetAccessories(code: defaults.string(forKey: "accessories")) ?? []
        pet.onOpenSettings = { [weak self] in self?.showSettings() }
        pet.onPetHead = { [weak self] in self?.pet.celebrate() }
        pet.onCompleteTodo = { [weak self] id in
            guard let self else { return }
            do { try self.todos.complete(id); self.refreshTodoSign() }
            catch { self.pet.celebrate("未能保存待办，请重试") }
        }
        anonymousInput.onPulse = { [weak self] in
            guard let self else { return }
            self.pet.pressAnonymousKey()
        }
        anonymousInput.refresh()
        window.contentView = pet
        updateVisibility()
        let inputTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.anonymousInput.refresh()
            self.refreshEventTap()
            self.flushCounts()
            if self.settingsPopover?.isShown == true { self.refreshSettings() }
        }
        self.inputTimer = inputTimer
        RunLoop.main.add(inputTimer, forMode: .common)
        peers.payload = { [weak self] in
            guard let self = self else { return (PetSkin.all[0].id, 0, 0, []) }
            return (self.skinID, self.keyCount, self.clickCount, self.pet.accessories)
        }

        peers.shareActivity = initialPrivateSharing(defaults.object(forKey: "shareActivity"))
        friends.onOpenSettings = { [weak self] source in self?.showSettings(anchor: source) }
        peers.onUpdate = { [weak self] in self?.updateFriends() }
        peers.onInteraction = { [weak self] name, kind in
            self?.pet.celebrate(kind == "feed" ? "来自 \(name) 的投喂 ☘" : "\(name) 戳了戳你的小猪 ♡")
        }
        friends.onInteraction = { [weak self] id, kind in self?.sendInteraction(id, kind: kind) ?? false }
        peers.nickname = { [weak self] in self?.nickname ?? "" }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let url = Bundle.main.url(forResource: "avatar", withExtension: "png"),
           let icon = NSImage(contentsOf: url) {
            icon.size = NSSize(width: 20, height: 20)
            statusItem.button?.image = icon
        } else {
            statusItem.button?.title = "桌宠"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateOptionMonitoring()
        if CGPreflightListenEventAccess() { startEventTap() }

    }

    func applicationWillTerminate(_ notification: Notification) {
        savePosition()
        flushCounts()
        stopEventTap()
        optionTimer?.invalidate()
        anonymousInput.stop()
        inputTimer?.invalidate()
        peers.stop()
        friends.close()
    }

    func windowDidMove(_ notification: Notification) { savePosition(); updateFriends() }

    private func savePosition() {
        guard let window = window else { return }
        defaults.set(Double(window.frame.origin.x), forKey: "windowX")
        defaults.set(Double(window.frame.origin.y), forKey: "windowY")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if eventTap == nil && CGPreflightListenEventAccess() { startEventTap() }
        menu.removeAllItems()
        populate(menu)
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu, state: Bool = false, represented: Any? = nil) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = state ? .on : .off
        item.representedObject = represented
        menu.addItem(item)
    }

    private func populate(_ menu: NSMenu) {
        add("桌宠设置…", #selector(showSettingsFromMenu(_:)), to: menu)
        menu.addItem(.separator())
        let skins = NSMenu()
        for (index, title) in ["短毛", "长毛", "趴趴猪"].enumerated() {
            let members = PetSkin.all.filter { $0.settingsGroup == index }
            guard !members.isEmpty else { continue }
            let group = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let choices = NSMenu()
            for skin in members {
                add(skin.name, #selector(selectSkin(_:)), to: choices, state: skin.id == skinID, represented: skin.id)
            }
            group.submenu = choices
            skins.addItem(group)
        }
        let skinItem = NSMenuItem(title: "切换外观", action: nil, keyEquivalent: "")
        skinItem.submenu = skins
        menu.addItem(skinItem)
        add("放大", #selector(enlarge), to: menu)
        add("缩小", #selector(shrink), to: menu)
        add("显示按键文字", #selector(toggleLabels), to: menu, state: showLabels)
        add(clickThrough ? "关闭鼠标穿透" : "开启鼠标穿透", #selector(toggleClickThrough), to: menu, state: clickThrough)
        add(manuallyHidden ? "显示桌宠" : "隐藏桌宠", #selector(toggleVisible), to: menu)
        menu.addItem(.separator())
        if CGPreflightListenEventAccess() {
            let item = NSMenuItem(title: eventTap == nil ? "输入监听未启动，请检查权限或重启应用" : "输入监控已授权", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        } else {
            add("启用输入监控权限…", #selector(requestInputPermission), to: menu)
        }
        add("打开输入监控设置…", #selector(openInputSettings), to: menu)
        menu.addItem(.separator())
        add("退出", #selector(quit), to: menu)
    }

    @objc private func selectSkin(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        applySkin(id)
    }
    private func applySkin(_ id: String) {
        skinID = PetSkin.named(id).id
        defaults.set(skinID, forKey: "skin")
        pet.selectSkin(skinID)
        peers.refreshState()
        refreshSettings()
    }
    @objc private func enlarge() { resize(to: scale + 0.1) }
    @objc private func shrink() { resize(to: scale - 0.1) }
    private func resize(to value: Double) {
        scale = min(1, max(0, value))
        defaults.set(scale, forKey: "scale")
        resizeWindow(keepRightEdge: true)
        updateWindowAppearance()
        updateFriends()
        refreshSettings()
    }
    private func resizeWindow(keepRightEdge: Bool) {
        guard scale > 0 else { return }
        let frame = window.frame
        let size = pet.windowSize(forPetSize: NSSize(width: baseSize.width * scale, height: baseSize.height * scale))
        var x = keepRightEdge ? frame.maxX - size.width : frame.minX
        if let area = window.screen?.visibleFrame { x = max(area.minX, min(x, area.maxX - size.width)) }
        window.setFrame(NSRect(x: x, y: frame.minY, width: size.width, height: size.height), display: true)
        savePosition()
    }
    private func updateWindowAppearance() {
        window.alphaValue = scale == 0 ? 0 : opacity
        window.ignoresMouseEvents = ignoresPetMouse(clickThrough: clickThrough, optionDown: optionDown, alpha: window.alphaValue)
    }
    private func updateOptionMonitoring() {
        optionTimer?.invalidate()
        optionTimer = nil
        optionDown = clickThrough && CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
        updateWindowAppearance()
        if clickThrough {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self else { return }
                let down = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
                guard down != self.optionDown else { return }
                self.optionDown = down
                self.updateWindowAppearance()
                self.updateFriends()
            }
            optionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }
    @objc private func toggleLabels() {
        showLabels.toggle()
        pet.showKeyLabels = showLabels
        defaults.set(showLabels, forKey: "showKeyLabels")
        updateFriends()
        refreshSettings()
    }
    @objc private func toggleClickThrough() {
        clickThrough.toggle()
        updateOptionMonitoring()
        defaults.set(clickThrough, forKey: "clickThrough")
        updateFriends()
        refreshSettings()
    }
    private func refreshTodoSign() {
        pet.actionTodoID = todos.current?.id
        pet.signText = displaySign
        if peers.signText != pet.signText { peers.signText = pet.signText; peers.refreshState() }
        resizeWindow(keepRightEdge: false)
        settingsController?.refreshTodos()
    }

    @objc private func showSettingsFromMenu(_ sender: NSMenuItem) {
        showSettings(anchor: statusItem.button)
    }
    private func showSettings(anchor: NSView? = nil) {
        if settingsPopover?.isShown == true {
            settingsPopover?.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
            return
        }
        if settingsController == nil {
            let created = PetSettingsViewController()
            created.todos = todos
            created.onTodosChanged = { [weak self] in self?.refreshTodoSign() }
            created.onOpacityChange = { [weak self] value in
                guard let self else { return }
                self.opacity = value
                self.defaults.set(value, forKey: "opacity")
                self.updateWindowAppearance()
                self.updateFriends()
            }
            created.onDeskSkinChange = { [weak self] value in
                guard let self else { return }
                self.deskSkin = value
                self.defaults.set(value, forKey: "deskSkin")
                self.pet.deskSkinID = value
            }
            created.onAccessoriesChange = { [weak self] value in
                guard let self else { return }
                self.pet.accessories = value
                self.defaults.set(String(value.rawValue), forKey: "accessories")
                self.peers.refreshState()
            }
            created.onCursorThemeChange = { [weak self] value in
                guard let self else { return "" }
                let theme = CursorTheme.named(value)
                let result = CursorThemeApplier.apply(theme)
                if result.ok {
                    self.cursorThemeID = theme.id
                    self.defaults.set(theme.id, forKey: "cursorTheme")
                }
                self.refreshSettings()
                return result.message
            }
            created.onDownloadUpdate = { [weak self] in self?.downloadUpdate() }
            created.onSelectSkin = { [weak self] in self?.applySkin($0) }
            created.onScaleChange = { [weak self] in self?.resize(to: $0) }
            created.onShowLabelsChange = { [weak self] value in
                guard let self, self.showLabels != value else { return }
                self.toggleLabels()
            }
            created.onClickThroughChange = { [weak self] value in
                guard let self, self.clickThrough != value else { return }
                self.toggleClickThrough()
            }
            created.onDesktopShown = { [weak self] in self?.refreshLoginAtStartup() }
            created.onLoginAtStartupChange = { [weak self] value in
                do { try LoginAtStartup.setEnabled(value) }
                catch {
                    let alert = NSAlert(error: error)
                    alert.messageText = "无法更改开机自启"
                    alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
                self?.refreshLoginAtStartup()
            }
            created.onShareActivityChange = { [weak self] value in
                guard let self = self, self.peers.shareActivityAvailable else { return }
                self.peers.shareActivity = value
                if !self.peers.roomPublic { self.defaults.set(value, forKey: "shareActivity") }
                self.refreshSettings()
            }
            created.onSaveNickname = { [weak self] value in
                guard let self = self, let normalized = LocalPeers.normalizedNickname(value) else { return false }
                self.nickname = normalized
                self.defaults.set(normalized, forKey: "nickname")
                self.peers.refreshState()
                self.refreshSettings()
                return true
            }
            created.onSaveSign = { [weak self] text in
                guard let self else { return }
                self.roomNotice = text
                self.defaults.set(text, forKey: "signText")
                self.refreshTodoSign()
                self.updateFriends()
            }
            created.onCreateRoom = { [weak self] isPublic in
                guard let self = self else { return }
                _ = self.peers.startRoom(RoomTransport.createCode(), hosting: true, isPublic: isPublic)
                self.refreshSettings()
            }
            created.onJoinRoom = { [weak self] code in
                guard let self = self else { return }
                if !self.peers.startRoom(code) { self.settingsController?.setNetworkError("房间码无效，请检查后重试") }
                self.refreshSettings()
            }
            created.onJoinPublicRoom = { [weak self] entry in
                guard let self = self else { return }
                _ = self.peers.startRoom(entry.code, isPublic: true, expectedHost: entry.host)
                self.refreshSettings()
            }
            created.onInteraction = { [weak self] id, kind in self?.sendInteraction(id, kind: kind) ?? false }
            created.onExitRoom = { [weak self] in self?.peers.stop(); self?.refreshSettings() }
            created.onQuit = { [weak self] in self?.quit() }
            created.onClose = { [weak self] in self?.settingsPopover?.performClose(nil) }
            settingsController = created
            let popover = NSPopover()
            popover.behavior = .applicationDefined
            popover.animates = true
            popover.contentViewController = created
            popover.contentSize = created.view.frame.size
            created.onContentSizeChange = { [weak popover] size in popover?.contentSize = size }
            settingsPopover = popover
        }
        guard let controller = settingsController else { return }
        controller.setSignEditor(roomNotice)
        checkForUpdate()
        refreshUpdateButton()
        refreshSettings()
        let source: NSView = anchor ?? pet
        settingsPopover?.show(relativeTo: source.bounds, of: source, preferredEdge: source is NSStatusBarButton ? .minY : .maxY)
        if let popoverWindow = settingsPopover?.contentViewController?.view.window {
            popoverWindow.makeFirstResponder(controller.view)
        }
    }
    private func checkForUpdate() {
        updater.check { [weak self] in
            self?.refreshUpdateButton()
        }
    }
    private func downloadUpdate() {
        guard !installingUpdate, let release = updater.available else { return }
        guard release.sha256 != nil else { NSWorkspace.shared.open(release.url); return }
        installingUpdate = true
        refreshUpdateButton()
        MacUpdateInstaller.install(release, beforeRelaunch: { [weak self] in
            self?.savePosition()
            self?.flushCounts()
        }) { [weak self] error in
            guard let self else { return }
            if let error {
                self.installingUpdate = false
                self.refreshUpdateButton()
                let alert = NSAlert()
                alert.messageText = "更新未完成"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "关闭")
                alert.addButton(withTitle: "下载官方安装包")
                if alert.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.open(release.url) }
            } else { NSApp.terminate(nil) }
        }
    }
    private func refreshUpdateButton() {
        settingsController?.setUpdateAvailable(updater.available != nil, installing: installingUpdate,
                                               manual: updater.available?.sha256 == nil)
    }
    private func refreshLoginAtStartup() {
        do {
            let state = try LoginAtStartup.state()
            settingsController?.setLoginAtStartup(enabled: state.enabled, pending: state.pending, message: state.message)
        } catch {
            settingsController?.setLoginAtStartup(enabled: false, pending: false, message: "无法读取开机自启状态")
        }
    }
    private func refreshSettings() {
        let rows = peers.peers.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        settingsController?.refresh(skinID: skinID, scale: scale, showLabels: showLabels, clickThrough: clickThrough,
                                    keys: keyCount, clicks: clickCount, peers: rows, networkStatus: peers.status,
                                    roomCode: peers.roomCode, roomConnected: peers.roomConnected, nickname: nickname,
                                    shareActivity: peers.shareActivity, shareActivityAvailable: peers.shareActivityAvailable,
                                    roomPublic: peers.roomPublic)
        settingsController?.refreshOptions(opacity: opacity, desk: deskSkin, cursor: cursorThemeID, accessories: pet.accessories)
    }
    private func sendInteraction(_ id: String, kind: String) -> Bool {
        guard peers.trySendInteraction(to: id, kind: kind) else { return false }
        friends.showInteraction(id, kind: kind)
        return true
    }
    private func updateFriends() {
        guard let window = window else { return }
        friends.update(owner: window, members: peers.peers, clickThrough: clickThrough && !optionDown, showLabels: showLabels) {
            peers.takeAction(for: $0, visible: window.isVisible && window.alphaValue > 0)
        }
    }
    @objc private func toggleVisible() {
        manuallyHidden.toggle()
        updateVisibility()
    }
    private func updateVisibility() {
        let shouldShow = !manuallyHidden
        guard shouldShow != window.isVisible else { return }
        if shouldShow { window.orderFrontRegardless() } else { window.orderOut(nil) }
        updateFriends()
    }
    @objc private func requestInputPermission() {
        if CGRequestListenEventAccess() { refreshEventTap(); anonymousInput.refresh() } else { openInputSettings() }
    }
    @objc private func openInputSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func quit() { NSApp.terminate(nil) }

    private func refreshEventTap() {
        guard CGPreflightListenEventAccess() else { stopEventTap(); heldModifiers.removeAll(); return }
        if let tap = eventTap {
            if !CFMachPortIsValid(tap) { stopEventTap(); heldModifiers.removeAll() }
            else if !CGEvent.tapIsEnabled(tap: tap) {
                heldModifiers.removeAll()
                CGEvent.tapEnable(tap: tap, enable: true)
                if !CGEvent.tapIsEnabled(tap: tap) { stopEventTap() }
            }
        }
        if eventTap == nil { startEventTap() }
    }
    private func startEventTap() {
        guard eventTap == nil, CGPreflightListenEventAccess() else { return }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .mouseMoved, .leftMouseDragged, .rightMouseDragged,
                                   .otherMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                   .leftMouseUp, .rightMouseUp, .otherMouseUp, .scrollWheel, .tabletPointer, .tabletProximity]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info = info else { return Unmanaged.passUnretained(event) }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(info).takeUnretainedValue()
            guard CGPreflightListenEventAccess() else { delegate.anonymousInput.stop(); return Unmanaged.passUnretained(event) }
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                delegate.heldModifiers.removeAll()
                if let tap = delegate.eventTap, CFMachPortIsValid(tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            } else {
                delegate.handleEvent(type, event)
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else { CFMachPortInvalidate(tap); return }
        eventTap = tap
        eventSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    private func stopEventTap() {
        if let source = eventSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap = eventTap { CFMachPortInvalidate(tap) }
        eventSource = nil
        eventTap = nil
        tabletInput = TabletInput()
        pet?.resetTablet()
    }
    private func flushCounts() {
        guard countsDirty else { return }
        defaults.set(String(keyCount), forKey: "keyCount")
        defaults.set(String(clickCount), forKey: "clickCount")
        countsDirty = false
    }
    private func incrementKeyCount() {
        keyCount = min(UInt64(Int64.max), keyCount + 1)
        countsDirty = true
    }
    private func handleEvent(_ type: CGEventType, _ event: CGEvent) {
        if (type == .keyDown || type == .flagsChanged) && !AnonymousKeyboardInput.permitted() {
            heldModifiers.removeAll()
            anonymousInput.stop()
            return
        }
        let tablet = tabletInput.sample(type, event)
        switch tablet {
        case let .point(id, position, pressure):
            if window.isVisible { pet.tabletPoint(device: id, at: position, pressure: pressure) }
        case let .proximity(id): pet.tabletLeft(id)
        case nil: break
        }
        switch type {
        case .keyDown:
            let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                anonymousInput.notePrecise()
                incrementKeyCount()
                pet.localKeyDown(code)
            }
            pet.pressKey(code)
            if settingsController?.isEditingTodo != true { peers.recordKey(code) }
        case .flagsChanged:
            pet.noteInput(ProcessInfo.processInfo.systemUptime)
            let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            if code == 57 {
                anonymousInput.notePrecise()
                incrementKeyCount()
                pet.localKeyDown(code)
                pet.pressKey(code)
                if settingsController?.isEditingTodo != true { peers.recordKey(code) }
            } else if [54, 55, 56, 58, 59, 60, 61, 62, 63].contains(code) {
                if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(code)) {
                    if heldModifiers.insert(code).inserted {
                        anonymousInput.notePrecise()
                        incrementKeyCount()
                        pet.localKeyDown(code)
                        pet.pressKey(code)
                        if settingsController?.isEditingTodo != true { peers.recordKey(code) }
                    }
                } else { heldModifiers.remove(code) }
            }
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if tablet != nil { return }
            let dx = Double(event.getIntegerValueField(.mouseEventDeltaX))
            let dy = Double(event.getIntegerValueField(.mouseEventDeltaY))
            pet.localMouseMove(dx: dx, dy: dy)
        case .leftMouseDown, .rightMouseDown:
            clickCount = min(UInt64(Int64.max), clickCount + 1)
            countsDirty = true
            pet.clickMouse(right: type == .rightMouseDown)
            peers.recordClick(right: type == .rightMouseDown)
        case .scrollWheel:
            let points = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
            pet.scrollMouse(points == 0 ? event.getIntegerValueField(.scrollWheelEventDeltaAxis1) : points)
        default: break
        }
    }
}

@main
struct WheekKeysApp {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--smoke-test") {
            runSmokeTest()
            return
        }
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
