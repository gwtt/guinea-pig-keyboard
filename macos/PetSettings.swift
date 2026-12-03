import AppKit

final class PetSettingsViewController: NSViewController, NSTextFieldDelegate {
    var onSelectSkin: ((String) -> Void)?
    var onOpacityChange: ((Double) -> Void)?
    var onDeskSkinChange: ((String) -> Void)?
    var onAccessoriesChange: ((PetAccessories) -> Void)?
    var onCursorThemeChange: ((String) -> String)?
    var onSaveNickname: ((String) -> Bool)?
    var onInteraction: ((String, String) -> Bool)?
    var onSaveSign: ((String) -> Void)?
    var todos: DeskTodos?
    var onTodosChanged: (() -> Void)?
    private var todoEditor: TodoEditorView?
    var isEditingTodo: Bool { todoEditor?.isEditing == true }
    private let roomSignEditor = NSView()
    private let signSections = NSSegmentedControl(labels: ["待办", "房间告示"], trackingMode: .selectOne, target: nil, action: nil)
    var onScaleChange: ((Double) -> Void)?
    var onShowLabelsChange: ((Bool) -> Void)?
    var onClickThroughChange: ((Bool) -> Void)?
    var onDesktopShown: (() -> Void)?
    var onLoginAtStartupChange: ((Bool) -> Void)?
    var onShareActivityChange: ((Bool) -> Void)?
    var onCreateRoom: ((Bool) -> Void)?
    var onJoinRoom: ((String) -> Void)?
    var onJoinPublicRoom: ((RoomDirectory.Entry) -> Void)?
    var onExitRoom: (() -> Void)?
    var onQuit: (() -> Void)?
    var onClose: (() -> Void)?
    var onDownloadUpdate: (() -> Void)?
    var onContentSizeChange: ((NSSize) -> Void)?

    private var skinButtons: [String: NSButton] = [:]
    private var deskButtons: [String: NSButton] = [:]
    private var cursorButtons: [String: NSButton] = [:]
    private var cursorPreviewsLoaded = false
    private lazy var gardenWindowImage: NSImage? = Bundle.main.url(forResource: "garden-window", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
    private var activeSkinID: String?
    private var activeDeskID = "meadow"
    private let sunglasses = NSButton(checkboxWithTitle: "墨镜", target: nil, action: nil)
    private let headphones = NSButton(checkboxWithTitle: "耳机", target: nil, action: nil)
    private var activeCursorID = "system"
    private let cursorStatusLabel = NSTextField(wrappingLabelWithString: "")
    private let skinCategory = NSSegmentedControl(labels: ["短毛", "长毛", "趴趴猪"], trackingMode: .selectOne, target: nil, action: nil)
    private let skinContainer = FlippedView()
    private let opacitySlider = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let opacityValue = NSTextField(labelWithString: "100%")
    private let sizeSlider = NSSlider(value: defaultPetScale, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let updateButton = NSButton(title: "更新到最新版本", target: nil, action: nil)
    private let scaleValue = NSTextField(labelWithString: "60%")
    private let labelsSwitch = NSButton(checkboxWithTitle: "显示按键气泡", target: nil, action: nil)
    private let clickThroughSwitch = NSButton(checkboxWithTitle: "鼠标穿透", target: nil, action: nil)
    private let loginSwitch = NSButton(checkboxWithTitle: "开机自启", target: nil, action: nil)
    private let loginMessage = NSTextField(labelWithString: "")
    private let signInput = NSTextField()
    private let signHint = NSTextField(labelWithString: "")
    private let saveSignButton = NSButton(title: "保存牌子", target: nil, action: nil)
    private var savedSign = ""
    private var validSignDraft = ""
    private let preview = PetView(frame: .zero)
    private let desktopPreview = PetView(frame: .zero)
    private let previewName = PeerRow(frame: .zero)
    private let restoreButton = NSButton(title: "恢复显示", target: nil, action: nil)
    private let appearanceTabs = NSSegmentedControl(labels: ["毛色", "饰品", "键鼠", "指针", "告示牌"], trackingMode: .selectOne, target: nil, action: nil)
    private var appearanceCards: [NSView] = []
    private var loginRegistered = false

    private let shareSwitch = NSButton(checkboxWithTitle: "向房间分享各应用的按键和鼠标点击", target: nil, action: nil)
    private let tabs = NSSegmentedControl(labels: ["装扮", "桌面", "房间"], trackingMode: .selectOne, target: nil, action: nil)
    private let appearancePage = NSView()
    private let settingsPage = NSView()
    private let roomPage = NSView()
    private let groupPage = NSView()
    private let aboutButton = NSButton(title: "关于", target: nil, action: nil)
    let groupCode = NSImageView()
    private let qqButton = NSButton(title: "QQ 群", target: nil, action: nil)
    private var resignObserver: NSObjectProtocol?
    private var qqPopover: NSPopover?
    private var aboutMode = false
    private var panelIsWide = true
    private var panelWidth: CGFloat = 660
    private var availableHeight: CGFloat = 600
    private var bodyTop: CGFloat = 76
    private var pageScrollHeight: NSLayoutConstraint?
    private var appearanceScrollHeight: NSLayoutConstraint?
    private weak var previewKeyButton: NSButton?
    private var pageDocument: FlippedView?
    private var panelLayoutReady = false
    private let mine = NSTextField(labelWithString: "本机")
    private let lobby = NSView()
    private var inRoom = false
    private let partnersHeading = NSTextField(labelWithString: "联机伙伴")
    private let joinCode = NSTextField()
    private let joinRoom = NSButton(title: "凭码加入", target: nil, action: nil)
    private let roomCodeLabel = NSTextField(labelWithString: "")
    private let copyRoom = NSButton(title: "复制", target: nil, action: nil)
    private let exitRoom = NSButton(title: "退出房间", target: nil, action: nil)
    private let publicScroll = NSScrollView()
    private let publicDocument = FlippedView()
    private let directoryStatus = NSTextField(labelWithString: "正在连接…")
    private let retryDirectory = NSButton(title: "重试", target: nil, action: nil)
    private var escapeMonitor: Any?
    private var shareTop: NSLayoutConstraint?
    private var directory: RoomDirectory?
    private var publicEntries: [RoomDirectory.Entry] = []
    private let networkState = NSTextField(labelWithString: "")
    private let networkMessage = NSTextField(labelWithString: "")
    private let emptyMessage = NSTextField(wrappingLabelWithString: "")
    private let localRow = PeerRow(frame: .zero)
    private let peerScroll = NSScrollView()
    private let peerDocument = FlippedView()
    private var peerRows: [String: PeerRow] = [:]
    private var pendingPeers: [(String, LocalPeers.Peer)] = []
    private var portraitCache: [String: NSImage] = [:]
    private var cardPortraitCache: [String: NSImage] = [:]
    private var compactConstraints: [(NSLayoutConstraint, CGFloat)] = []
    private var networkError = ""

    private let paper = NSColor(calibratedRed: 1, green: 254 / 255, blue: 249 / 255, alpha: 1)
    private let darkBrown = NSColor(calibratedRed: 24 / 255, green: 62 / 255, blue: 54 / 255, alpha: 1)
    private let mutedBrown = NSColor(calibratedRed: 79 / 255, green: 104 / 255, blue: 95 / 255, alpha: 1)
    private let sage = NSColor(calibratedRed: 215 / 255, green: 250 / 255, blue: 233 / 255, alpha: 1)

    override func loadView() {
        let available = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.size ?? NSSize(width: 700, height: 600)
        let wide = available.width >= 680
        let panelWidth: CGFloat = wide ? min(660, available.width - 24) : 316
        let panelHeight: CGFloat = min(430, max(260, available.height - 24))
        panelIsWide = wide; self.panelWidth = panelWidth; availableHeight = max(180, available.height - 24)
        bodyTop = wide ? 76 : 100
        let pageWidth: CGFloat = wide ? panelWidth - 36 : 280
        let pageHeight: CGFloat = wide ? 430 : 545
        let root = SettingsCardView(frame: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight))
        root.appearance = NSAppearance(named: .aqua)
        root.wantsLayer = true
        root.layer?.backgroundColor = paper.cgColor
        root.layer?.cornerRadius = 18
        root.layer?.borderWidth = 1
        root.layer?.borderColor = NSColor(calibratedRed: 191 / 255, green: 220 / 255, blue: 204 / 255, alpha: 1).cgColor
        root.closeAction = { [weak self] in self?.cancelDraftOrClose() }
        view = root

        let avatar = NSImageView()
        if let url = Bundle.main.url(forResource: "avatar", withExtension: "png") {
            avatar.image = NSImage(contentsOf: url)
        }
        avatar.imageScaling = .scaleProportionallyUpOrDown
        avatar.wantsLayer = true
        avatar.layer?.cornerRadius = 10
        avatar.layer?.masksToBounds = true
        add(avatar, x: 18, top: 15, width: 42, height: 42, to: root)

        let title = NSTextField(labelWithString: "豚鼠键盘")
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.textColor = darkBrown
        add(title, x: 70, top: 23, width: 90, height: 24, to: root)

        let version = NSTextField(labelWithString: "v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "未知"))
        version.font = .systemFont(ofSize: 11)
        version.textColor = mutedBrown
        add(version, x: 12, top: 12, width: 256, height: 18, to: groupPage)
        updateButton.target = self
        updateButton.action = #selector(downloadUpdate)
        updateButton.isBordered = false
        updateButton.font = .systemFont(ofSize: 11)
        updateButton.contentTintColor = darkBrown
        updateButton.toolTip = "下载并校验新版，安装后重新打开桌宠"
        updateButton.isHidden = true
        add(updateButton, x: 12, top: 80, width: 256, height: 28, to: groupPage)
        let feedback = footerButton("反馈问题", action: #selector(openFeedback))
        add(feedback, x: 12, top: 43, width: 256, height: 28, to: groupPage)

        let closeButton = NSButton(title: "×", target: self, action: #selector(closePanel))
        closeButton.isBordered = false
        closeButton.font = .systemFont(ofSize: 19, weight: .regular)
        closeButton.contentTintColor = mutedBrown
        add(closeButton, trailing: 12, top: 12, width: 30, height: 30, to: root)
        aboutButton.target = self; aboutButton.action = #selector(toggleAbout)
        add(aboutButton, trailing: 48, top: 15, width: 64, height: 26, to: root)

        tabs.target = self
        tabs.action = #selector(changeTab)
        tabs.selectedSegment = 0
        add(tabs, x: wide ? 190 : 18, top: wide ? 22 : 68, width: wide ? 250 : 280, height: 27, to: root)
        let pageScroll = NSScrollView()
        pageScroll.drawsBackground = false
        pageScroll.hasVerticalScroller = true
        pageScroll.autohidesScrollers = true
        let document = FlippedView(frame: NSRect(x: 0, y: 0, width: panelWidth - 36, height: pageHeight))
        pageScroll.documentView = document
        pageDocument = document
        add(pageScroll, x: 18, top: bodyTop, width: panelWidth - 36, height: 200, to: root)
        pageScrollHeight = pageScroll.constraints.first { ($0.firstItem as? NSView) === pageScroll && $0.firstAttribute == .height }
        add(appearancePage, x: 0, top: 0, width: pageWidth, height: pageHeight, to: document)
        add(settingsPage, x: 0, top: 0, width: pageWidth, height: pageHeight, to: document)
        settingsPage.isHidden = true
        add(roomPage, x: wide ? (pageWidth - 316) / 2 : -18, top: 0, width: 316, height: pageHeight, to: document)
        roomPage.isHidden = true
        add(groupPage, x: wide ? (pageWidth - 280) / 2 : 0, top: 0, width: 280, height: pageHeight, to: document)
        groupPage.isHidden = true

        let support = footerButton("爱发电支持", action: #selector(openSupport))
        let qq = qqButton
        qq.target = self; qq.action = #selector(toggleQQ(_:))
        qq.isBordered = false; qq.wantsLayer = true
        qq.layer?.backgroundColor = sage.cgColor; qq.layer?.cornerRadius = 9
        qq.contentTintColor = darkBrown
        let quit = footerButton("退出桌宠", action: #selector(quitApp))
        let footerWidth = (panelWidth - 36 - 12) / 3
        for (index, button) in [support, qq, quit].enumerated() {
            button.font = .systemFont(ofSize: 11, weight: .semibold)
            button.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(button)
            NSLayoutConstraint.activate([
                button.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18 + CGFloat(index) * (footerWidth + 6)),
                button.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10),
                button.widthAnchor.constraint(equalToConstant: footerWidth), button.heightAnchor.constraint(equalToConstant: 32)
            ])
        }
        groupCode.imageScaling = .scaleProportionallyUpOrDown
        groupCode.setAccessibilityLabel("QQ 群二维码")
        groupCode.frame = NSRect(x: 10, y: 10, width: 160, height: 160)
        let qqController = NSViewController()
        qqController.view = NSView(frame: NSRect(x: 0, y: 0, width: 180, height: 180))
        qqController.view.addSubview(groupCode)
        let qqPanel = NSPopover()
        qqPanel.behavior = .applicationDefined
        qqPanel.contentViewController = qqController
        qqPanel.contentSize = NSSize(width: 180, height: 180)
        qqPopover = qqPanel

        let previewWidth: CGFloat = wide ? 260 : 280
        let previewHeight: CGFloat = wide ? 142 : 130
        let optionsWidth: CGFloat = wide ? 340 : 280
        let optionsX: CGFloat = wide ? pageWidth - optionsWidth : 0
        let optionsTop: CGFloat = wide ? 0 : 200
        let previewBackground = previewBackdrop()
        add(previewBackground, x: 0, top: 0, width: previewWidth, height: previewHeight, to: appearancePage)
        preview.sleepDelay = nil
        add(preview, x: 0, top: 0, width: previewWidth, height: previewHeight, to: appearancePage)
        add(previewName, x: 0, top: previewHeight + 6, width: previewWidth, height: 56, to: appearancePage)
        previewName.canRename = true
        previewName.onSaveNickname = { [weak self] value in self?.onSaveNickname?(value) ?? false }
        let tryKey = controlButton("试敲键盘", action: #selector(tryPreviewKey))
        previewKeyButton = tryKey
        add(tryKey, x: previewWidth - 108, top: previewHeight - 32, width: 100, height: 28, to: appearancePage)
        appearanceTabs.target = self; appearanceTabs.action = #selector(changeAppearanceTab); appearanceTabs.selectedSegment = 0
        add(appearanceTabs, x: optionsX, top: optionsTop, width: optionsWidth, height: 25, to: appearancePage)
        let appearanceScroll = NSScrollView()
        appearanceScroll.drawsBackground = false
        appearanceScroll.hasVerticalScroller = true
        appearanceScroll.autohidesScrollers = true
        let deskCardHeight = 48 + CGFloat((PetView.deskSkins.count + 1) / 2) * 36
        let accessoriesTop: CGFloat = 4
        let deskTop: CGFloat = 4
        let cursorTop: CGFloat = 4
        let cursorCardHeight = 70 + CGFloat((CursorTheme.all.count + 1) / 2) * 34
        let appearanceDocument = FlippedView(frame: NSRect(x: 0, y: 0, width: optionsWidth, height: max(wide ? 180 : 248, cursorCardHeight + 8)))
        appearanceScroll.documentView = appearanceDocument
        add(appearanceScroll, x: optionsX, top: optionsTop + 31, width: optionsWidth, height: wide ? 190 : 252, to: appearancePage)
        appearanceScrollHeight = appearanceScroll.constraints.first { ($0.firstItem as? NSView) === appearanceScroll && $0.firstAttribute == .height }

        let skinCard = cardView()
        add(skinCard, x: 0, top: 4, width: optionsWidth, height: wide ? 174 : 244, to: appearanceDocument)
        let coatLabel = sectionLabel("豚鼠毛色")
        coatLabel.textColor = darkBrown
        add(coatLabel, x: 12, top: 10, width: 120, height: 18, to: skinCard)
        skinCategory.target = self
        skinCategory.action = #selector(changeSkinCategory)
        skinCategory.selectedSegment = 0
        add(skinCategory, x: 12, top: 37, width: optionsWidth - 24, height: 24, to: skinCard)
        let skinScroll = NSScrollView()
        skinScroll.drawsBackground = false; skinScroll.hasVerticalScroller = true; skinScroll.autohidesScrollers = true
        skinContainer.frame = NSRect(x: 0, y: 0, width: optionsWidth - 24, height: wide ? 100 : 164)
        skinScroll.documentView = skinContainer
        add(skinScroll, x: 12, top: 68, width: optionsWidth - 24, height: wide ? 100 : 166, to: skinCard)

        let accessoriesCard = cardView()
        add(accessoriesCard, x: 0, top: accessoriesTop, width: 280, height: 70, to: appearanceDocument)
        add(sectionLabel("饰品"), x: 12, top: 10, width: 120, height: 18, to: accessoriesCard)
        for (index, button) in [sunglasses, headphones].enumerated() {
            button.target = self
            button.action = #selector(changeAccessories)
            add(button, x: 12 + CGFloat(index) * 130, top: 33, width: 126, height: 26, to: accessoriesCard)
        }

        let deskCard = cardView()
        add(deskCard, x: 0, top: deskTop, width: 280, height: deskCardHeight, to: appearanceDocument)
        let deskLabel = sectionLabel("键鼠皮肤")
        deskLabel.textColor = darkBrown
        add(deskLabel, x: 12, top: 10, width: 120, height: 18, to: deskCard)
        for (index, item) in PetView.deskSkins.enumerated() {
            let button = NSButton(title: item.name, target: self, action: #selector(selectDesk(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(item.id)
            button.font = .systemFont(ofSize: 11)
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 8
            add(button, x: 12 + CGFloat(index % 2) * 130, top: 38 + CGFloat(index / 2) * 36, width: 126, height: 32, to: deskCard)
            deskButtons[item.id] = button
        }
        refreshDeskSelection()

        let cursorCard = cardView()
        add(cursorCard, x: 0, top: cursorTop, width: 280, height: cursorCardHeight, to: appearanceDocument)
        let cursorLabel = sectionLabel("鼠标指针")
        cursorLabel.textColor = darkBrown
        add(cursorLabel, x: 12, top: 10, width: 120, height: 18, to: cursorCard)
        for (index, theme) in CursorTheme.all.enumerated() {
            let button = NSButton(title: theme.name, target: self, action: #selector(selectCursor(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(theme.id)
            button.font = .systemFont(ofSize: 11)
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 8
            button.toolTip = theme.summary
            let col = index % 2
            let row = index / 2
            add(button, x: 12 + CGFloat(col) * 130, top: 36 + CGFloat(row) * 34, width: 126, height: 30, to: cursorCard)
            cursorButtons[theme.id] = button
        }
        appearanceCards = [skinCard, accessoriesCard, deskCard, cursorCard]
        changeAppearanceTab()
        cursorStatusLabel.font = .systemFont(ofSize: 10)
        cursorStatusLabel.textColor = mutedBrown
        cursorStatusLabel.stringValue = ""
        add(cursorStatusLabel, x: 12, top: cursorCardHeight - 30, width: 256, height: 22, to: cursorCard)
        refreshCursorSelection()

        let desktopBackground = previewBackdrop()
        add(desktopBackground, x: 0, top: 0, width: previewWidth, height: previewHeight, to: settingsPage)
        desktopPreview.sleepDelay = nil
        add(desktopPreview, x: 0, top: 0, width: previewWidth, height: previewHeight, to: settingsPage)
        restoreButton.target = self; restoreButton.action = #selector(restoreDisplay); restoreButton.isHidden = true
        add(restoreButton, x: (previewWidth - 100) / 2, top: previewHeight - 42, width: 100, height: 28, to: settingsPage)
        let settingsScroll = NSScrollView()
        settingsScroll.drawsBackground = false
        settingsScroll.hasVerticalScroller = true
        settingsScroll.autohidesScrollers = true
        let settingsDocument = FlippedView(frame: NSRect(x: 0, y: 0, width: 280, height: 310))
        settingsScroll.documentView = settingsDocument
        add(settingsScroll, x: optionsX, top: wide ? 0 : previewHeight + 12, width: 280, height: 310, to: settingsPage)

        let displayCard = cardView()
        add(displayCard, x: 0, top: 4, width: 280, height: 132, to: settingsDocument)
        let displayLabel = sectionLabel("显示")
        displayLabel.textColor = darkBrown
        add(displayLabel, x: 12, top: 10, width: 120, height: 18, to: displayCard)
        let sizeCaption = NSTextField(labelWithString: "大小")
        sizeCaption.font = .systemFont(ofSize: 12); sizeCaption.textColor = darkBrown
        add(sizeCaption, x: 12, top: 36, width: 60, height: 18, to: displayCard)
        scaleValue.font = .systemFont(ofSize: 11, weight: .semibold); scaleValue.textColor = darkBrown; scaleValue.alignment = .right
        add(scaleValue, x: 210, top: 36, width: 58, height: 18, to: displayCard)
        sizeSlider.target = self; sizeSlider.action = #selector(changeSize(_:))
        add(sizeSlider, x: 12, top: 56, width: 256, height: 20, to: displayCard)
        let opacityCaption = NSTextField(labelWithString: "透明度")
        opacityCaption.font = .systemFont(ofSize: 12); opacityCaption.textColor = darkBrown
        add(opacityCaption, x: 12, top: 82, width: 60, height: 18, to: displayCard)
        opacityValue.font = .systemFont(ofSize: 11, weight: .semibold); opacityValue.textColor = darkBrown; opacityValue.alignment = .right
        add(opacityValue, x: 210, top: 82, width: 58, height: 18, to: displayCard)
        opacitySlider.target = self; opacitySlider.action = #selector(changeOpacity(_:))
        add(opacitySlider, x: 12, top: 102, width: 256, height: 20, to: displayCard)

        let signCard = cardView()
        add(signCard, x: 0, top: 4, width: 280, height: 238, to: appearanceDocument)
        appearanceCards.append(signCard)
        changeAppearanceTab()
        signSections.selectedSegment = todos == nil ? 1 : 0
        signSections.target = self; signSections.action = #selector(changeSignSection)
        add(signSections, x: 12, top: 8, width: 256, height: 26, to: signCard)
        add(roomSignEditor, x: 0, top: 40, width: 280, height: 145, to: signCard)
        if let todos {
            let editor = TodoEditorView(store: todos)
            editor.onChanged = { [weak self] in self?.onTodosChanged?() }
            add(editor, x: 12, top: 46, width: 256, height: 178, to: signCard)
            todoEditor = editor
        }
        add(sectionLabel("告示牌文字"), x: 12, top: 8, width: 240, height: 18, to: roomSignEditor)
        signInput.setAccessibilityLabel("告示牌文字")
        signInput.cell?.usesSingleLineMode = true
        signInput.delegate = self
        signInput.target = self
        signInput.action = #selector(saveSign)
        add(signInput, x: 12, top: 32, width: 256, height: 24, to: roomSignEditor)
        let clearSign = NSButton(title: "清空", target: self, action: #selector(clearSignDraft))
        add(clearSign, x: 12, top: 88, width: 70, height: 28, to: roomSignEditor)
        saveSignButton.target = self; saveSignButton.action = #selector(saveSign)
        saveSignButton.font = .systemFont(ofSize: 12, weight: .medium)
        add(saveSignButton, x: 88, top: 88, width: 180, height: 28, to: roomSignEditor)
        signHint.font = .systemFont(ofSize: 10)
        signHint.textColor = mutedBrown
        signHint.stringValue = "0 / 24"
        add(signHint, x: 12, top: 62, width: 256, height: 18, to: roomSignEditor)
        changeSignSection()

        let behaviorCard = cardView()
        add(behaviorCard, x: 0, top: 144, width: 280, height: 160, to: settingsDocument)
        let behaviorLabel = sectionLabel("交互与系统")
        behaviorLabel.textColor = darkBrown
        add(behaviorLabel, x: 12, top: 10, width: 120, height: 18, to: behaviorCard)
        labelsSwitch.target = self
        labelsSwitch.action = #selector(toggleLabels(_:))
        labelsSwitch.font = .systemFont(ofSize: 12)
        labelsSwitch.contentTintColor = darkBrown
        add(labelsSwitch, x: 12, top: 38, width: 256, height: 22, to: behaviorCard)
        clickThroughSwitch.target = self
        clickThroughSwitch.action = #selector(toggleClickThrough(_:))
        clickThroughSwitch.font = .systemFont(ofSize: 12)
        clickThroughSwitch.contentTintColor = darkBrown
        clickThroughSwitch.toolTip = "开启后按住 Option 可临时拖动桌宠和好友。"
        add(clickThroughSwitch, x: 12, top: 69, width: 256, height: 22, to: behaviorCard)
        loginSwitch.allowsMixedState = true
        loginSwitch.target = self
        loginSwitch.action = #selector(toggleLoginAtStartup(_:))
        loginSwitch.font = .systemFont(ofSize: 12)
        loginSwitch.contentTintColor = darkBrown
        add(loginSwitch, x: 12, top: 100, width: 256, height: 22, to: behaviorCard)
        loginMessage.font = .systemFont(ofSize: 10.5)
        loginMessage.textColor = mutedBrown
        add(loginMessage, x: 12, top: 126, width: 256, height: 24, to: behaviorCard)

        add(lobby, x: 18, top: 6, width: 280, height: 194, to: roomPage)
        let lobbyTitle = sectionLabel("公开房间")
        lobbyTitle.font = .systemFont(ofSize: 15, weight: .bold)
        add(lobbyTitle, x: 0, top: 0, width: 280, height: 22, to: lobby)
        let listBackground = NSView()
        listBackground.wantsLayer = true
        listBackground.layer?.backgroundColor = NSColor(calibratedRed: 0.93, green: 0.98, blue: 0.95, alpha: 1).cgColor
        listBackground.layer?.cornerRadius = 8
        add(listBackground, x: 0, top: 26, width: 280, height: 68, to: lobby)
        publicScroll.hasVerticalScroller = true
        publicScroll.autohidesScrollers = true
        publicScroll.drawsBackground = false
        publicScroll.documentView = publicDocument
        add(publicScroll, x: 4, top: 2, width: 272, height: 64, to: listBackground)
        directoryStatus.font = .systemFont(ofSize: 11)
        directoryStatus.textColor = mutedBrown
        directoryStatus.alignment = .center
        add(directoryStatus, x: 5, top: 24, width: 200, height: 18, to: listBackground)
        retryDirectory.target = self; retryDirectory.action = #selector(retryPublicDirectory)
        retryDirectory.isHidden = true
        add(retryDirectory, x: 208, top: 20, width: 62, height: 26, to: listBackground)
        joinCode.placeholderString = "粘贴朋友的房间码"
        joinCode.target = self
        joinCode.action = #selector(joinRoomAction)
        add(joinCode, x: 0, top: 100, width: 197, height: 26, to: lobby)
        joinRoom.target = self
        joinRoom.action = #selector(joinRoomAction)
        add(joinRoom, x: 204, top: 100, width: 76, height: 26, to: lobby)
        let privateRoom = roomChoice("创建私密房间", publicRoom: false)
        let publicRoom = roomChoice("创建公开房间", publicRoom: true)
        add(privateRoom, x: 0, top: 147, width: 136, height: 45, to: lobby)
        add(publicRoom, x: 144, top: 147, width: 136, height: 45, to: lobby)
        roomCodeLabel.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        add(roomCodeLabel, x: 18, top: 12, width: 163, height: 23, to: roomPage)
        copyRoom.target = self
        copyRoom.action = #selector(copyRoomAction)
        add(copyRoom, x: 180, top: 10, width: 50, height: 26, to: roomPage)
        exitRoom.target = self
        exitRoom.action = #selector(exitRoomAction)
        add(exitRoom, x: 232, top: 10, width: 66, height: 26, to: roomPage)
        networkState.font = .systemFont(ofSize: 11, weight: .semibold)
        networkState.alignment = .left
        add(networkState, x: 18, top: 65, width: 280, height: 22, to: roomPage)
        shareSwitch.target = self
        shareSwitch.action = #selector(toggleShareActivity(_:))
        shareSwitch.font = .systemFont(ofSize: 10.5)
        add(shareSwitch, x: 18, top: 204, width: 280, height: 22, to: roomPage)
        shareTop = roomPage.constraints.first { ($0.firstItem as? NSView) === shareSwitch && $0.firstAttribute == .top }
        networkMessage.font = .systemFont(ofSize: 11)
        networkMessage.textColor = NSColor(calibratedRed: 0.65, green: 0.30, blue: 0.22, alpha: 1)
        networkMessage.lineBreakMode = .byTruncatingTail
        add(networkMessage, x: 18, top: 210, width: 280, height: 18, to: roomPage)
        mine.font = .systemFont(ofSize: 12, weight: .semibold)
        mine.textColor = mutedBrown
        add(mine, x: 18, top: 133, width: 200, height: 18, to: roomPage)
        add(localRow, x: 18, top: 153, width: 280, height: 56, to: roomPage)
        localRow.layer?.backgroundColor = sage.cgColor
        localRow.canRename = true
        localRow.onSaveNickname = { [weak self] value in self?.onSaveNickname?(value) ?? false }
        partnersHeading.font = .systemFont(ofSize: 12, weight: .semibold)
        partnersHeading.textColor = darkBrown
        add(partnersHeading, x: 18, top: 220, width: 200, height: 18, to: roomPage)
        peerScroll.hasVerticalScroller = true
        peerScroll.drawsBackground = false
        peerScroll.borderType = .noBorder
        peerScroll.documentView = peerDocument
        add(peerScroll, x: 18, top: 241, width: 280, height: 90, to: roomPage)
        emptyMessage.font = .systemFont(ofSize: 12)
        emptyMessage.textColor = mutedBrown
        add(emptyMessage, x: 26, top: 246, width: 260, height: 48, to: roomPage)
        let compactViews: [NSView] = [mine, localRow, partnersHeading, peerScroll, emptyMessage]
        compactConstraints = roomPage.constraints.compactMap { constraint in
            guard constraint.firstAttribute == .top, let child = constraint.firstItem as? NSView,
                  compactViews.contains(where: { $0 === child }) else { return nil }
            return (constraint, constraint.constant)
        }

        panelLayoutReady = true
        updatePanelSize()
    }

    func setUpdateAvailable(_ available: Bool, installing: Bool = false, manual: Bool = false) {
        updateButton.isEnabled = !installing
        updateButton.title = installing ? "正在更新…" : manual ? "下载新版安装包" : "更新到最新版本"
        updateButton.toolTip = manual ? "打开官方安装包下载页面" : "下载并校验新版，安装后重新打开桌宠"
        updateButton.isHidden = !available
        aboutButton.title = available ? "更新" : "关于"
    }

    func setSignEditor(_ text: String) {
        savedSign = text
        validSignDraft = text
        signInput.stringValue = text
        updateSignPreview()
    }

    private func signDraft() -> (text: String?, count: Int) {
        let raw = signInput.stringValue
        let trimmed = raw.trimmingCharacters(in: CharacterSet.whitespaces.subtracting(.controlCharacters))
        let count = trimmed.unicodeScalars.count
        let hasControls = raw.unicodeScalars.contains { scalar in
            let code = scalar.value
            return scalar.properties.generalCategory == .control || code == 0x2028 || code == 0x2029 ||
                code == 0x061C || code == 0x200E || code == 0x200F ||
                (0x202A...0x202E).contains(code) || (0x2066...0x2069).contains(code)
        }
        guard !hasControls, count <= LocalPeers.signLimit else { return (nil, count) }
        return (LocalPeers.normalizedText(trimmed, limit: LocalPeers.signLimit), count)
    }

    private func updateSignPreview() {
        let draft = signDraft()
        if todos?.current != nil { saveSignButton.title = draft.text == "" ? "清除房间告示" : "保存房间告示" }
        else { saveSignButton.title = draft.text == "" ? "收起牌子" : (inRoom ? "保存并同步到房间" : "保存牌子") }
        saveSignButton.isEnabled = draft.text != nil
        signHint.stringValue = draft.text == nil ? (draft.count > LocalPeers.signLimit ? "\(draft.count) / 24，超过字数限制" : "文字包含无效字符") : "\(draft.count) / 24"
        signHint.textColor = draft.text == nil ? .systemRed : mutedBrown
        if let text = draft.text { validSignDraft = text }
        refreshSignScenes()
    }

    @objc private func changeSignSection() {
        roomSignEditor.isHidden = signSections.selectedSegment == 0
        todoEditor?.isHidden = signSections.selectedSegment == 1
        refreshSignScenes()
    }

    func refreshTodos() {
        todoEditor?.refresh()
        updateSignPreview()
    }

    private func refreshSignScenes() {
        let desktopSign = todos?.displaySign(fallback: savedSign) ?? savedSign
        let editingPublic = appearanceTabs.selectedSegment == 4 && signSections.selectedSegment == 1
        preview.signText = editingPublic ? validSignDraft : desktopSign
        desktopPreview.signText = desktopSign
    }

    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSTextField === signInput { updateSignPreview() }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === signInput, commandSelector == #selector(cancelOperation(_:)) else { return false }
        cancelDraftOrClose()
        return true
    }

    func cancelDraftOrClose() {
        if qqPopover?.isShown == true { qqPopover?.performClose(nil); return }
        if appearanceTabs.selectedSegment == 4 && signSections.selectedSegment == 1 && signInput.stringValue != savedSign {
            if let editor = signInput.currentEditor() { editor.string = savedSign }
            signInput.stringValue = savedSign
            updateSignPreview()
        } else { onClose?() }
    }

    @objc private func clearSignDraft() {
        if let editor = signInput.currentEditor() { editor.string = "" }
        signInput.stringValue = ""
        updateSignPreview()
    }

    @objc private func saveSign() {
        guard let text = signDraft().text else { updateSignPreview(); return }
        onSaveSign?(text)
        savedSign = text
        validSignDraft = text
        signInput.stringValue = text
        updateSignPreview()
    }

    @objc private func changeAppearanceTab() {
        for (index, card) in appearanceCards.enumerated() { card.isHidden = index != appearanceTabs.selectedSegment }
        refreshSignScenes()
        if appearanceTabs.selectedSegment == 3 && !cursorPreviewsLoaded {
            cursorPreviewsLoaded = true
            for (id, button) in cursorButtons {
                button.image = CursorTheme.previewImage(for: id)
                button.imagePosition = .imageLeading
            }
        }
        updatePanelSize()
    }
    @objc private func tryPreviewKey() { preview.pressAnonymousKey(showBubble: true) }
    @objc private func restoreDisplay() {
        if sizeSlider.doubleValue == 0 { sizeSlider.doubleValue = defaultPetScale; changeSize(sizeSlider) }
        if opacitySlider.doubleValue == 0 { opacitySlider.doubleValue = 1; changeOpacity(opacitySlider) }
        updateRestoreButton()
    }
    private func updateRestoreButton() {
        let hidden = sizeSlider.doubleValue == 0 || opacitySlider.doubleValue == 0
        restoreButton.isHidden = !hidden
        desktopPreview.isHidden = hidden
        desktopPreview.alphaValue = CGFloat(opacitySlider.doubleValue)
        desktopPreview.wantsLayer = true
        let scale = CGFloat(sizeSlider.doubleValue)
        desktopPreview.layer?.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    }

    private func previewBackdrop() -> NSView {
        let background = GardenBackdropView()
        background.wantsLayer = true
        background.layer?.cornerRadius = 9
        background.layer?.masksToBounds = true
        return background
    }

    @objc private func downloadUpdate() { onDownloadUpdate?() }

    func refresh(skinID: String, scale: Double, showLabels: Bool, clickThrough: Bool,
                 keys: UInt64, clicks: UInt64,
                 peers: [(String, LocalPeers.Peer)], networkStatus: String,
                 roomCode: String?, roomConnected: Bool, nickname: String, shareActivity: Bool = true,
                 shareActivityAvailable: Bool = true, roomPublic: Bool = false) {
        shareSwitch.state = shareActivity ? .on : .off
        shareSwitch.isEnabled = shareActivityAvailable
        let wasInRoom = inRoom
        inRoom = roomCode != nil
        mine.isHidden = !inRoom
        localRow.isHidden = !inRoom
        if inRoom != wasInRoom { updatePanelSize() }
        updateSignPreview()
        lobby.isHidden = inRoom
        partnersHeading.isHidden = !inRoom
        peerScroll.isHidden = !inRoom
        networkState.isHidden = !inRoom
        shareTop?.constant = 88
        shareSwitch.isHidden = !inRoom
        refreshDirectory()
        roomCodeLabel.isHidden = !roomConnected
        copyRoom.isHidden = !roomConnected
        exitRoom.isHidden = !inRoom
        if let code = roomCode {
            let chars = Array(code)
            if chars.count == 20 {
                roomCodeLabel.stringValue = stride(from: 0, to: 20, by: 5).map { String(chars[$0..<($0 + 5)]) }.joined(separator: " ")
            }
        }
        let error = inRoom ? "" : networkError
        networkMessage.stringValue = error
        networkMessage.toolTip = error
        networkMessage.isHidden = error.isEmpty
        for (constraint, original) in compactConstraints {
            let top = inRoom ? original + 18 : original + 134
            if constraint.constant != top { constraint.constant = top }
        }
        if inRoom {
            networkState.stringValue = networkStatus.isEmpty ? "连接中" : networkStatus
            networkState.textColor = roomConnected ? NSColor(calibratedRed: 0.34, green: 0.48, blue: 0.29, alpha: 1) : mutedBrown
        }
        let skinName = PetSkin.named(skinID).name
        let localName = nickname.isEmpty ? skinName + " · 我" : nickname + " · " + skinName + " · 我"
        previewName.savedNickname = nickname
        previewName.update(name: nickname.isEmpty ? skinName : nickname, image: portrait(skinID), keys: keys, clicks: clicks)
        localRow.savedNickname = nickname
        localRow.update(name: localName, image: portrait(skinID), keys: keys, clicks: clicks)
        emptyMessage.isHidden = !roomConnected || !peers.isEmpty
        emptyMessage.stringValue = "暂无伙伴"
        pendingPeers = peers
        if !roomPage.isHidden { updatePeers(peers) }
        scaleValue.stringValue = "\(Int((scale * 100).rounded()))%"
        sizeSlider.doubleValue = scale
        updateRestoreButton()
        labelsSwitch.state = showLabels ? .on : .off
        clickThroughSwitch.state = clickThrough ? .on : .off
        if activeSkinID != skinID {
            preview.selectSkin(skinID); desktopPreview.selectSkin(skinID)
            activeSkinID = skinID
            skinCategory.selectedSegment = min(2, PetSkin.named(skinID).settingsGroup)
            rebuildSkinButtons()
        }
        refreshSkinSelection()
    }

    private func refreshSkinSelection() {
        for skin in PetSkin.all {
            guard let button = skinButtons[skin.id] else { continue }
            let selected = skin.id == activeSkinID
            button.title = skin.name
            button.toolTip = selected ? skin.name + "（当前）" : skin.name
            button.layer?.borderWidth = selected ? 1.5 : 0.5
            button.layer?.borderColor = mutedBrown.withAlphaComponent(selected ? 0.8 : 0.3).cgColor
            button.layer?.backgroundColor = (selected ? sage : paper).cgColor
            button.contentTintColor = darkBrown
        }
    }

    func refreshOptions(opacity: Double, desk: String, cursor: String = "system", accessories: PetAccessories = []) {
        opacitySlider.doubleValue = opacity
        opacityValue.stringValue = "\(Int((opacity * 100).rounded()))%"
        updateRestoreButton()
        preview.deskSkinID = desk; desktopPreview.deskSkinID = desk
        preview.accessories = accessories; desktopPreview.accessories = accessories
        activeDeskID = desk
        activeCursorID = cursor
        sunglasses.state = accessories.contains(.sunglasses) ? .on : .off
        headphones.state = accessories.contains(.headphones) ? .on : .off
        refreshDeskSelection()
        refreshCursorSelection()
    }

    private func refreshDeskSelection() {
        for (id, button) in deskButtons {
            let selected = id == activeDeskID
            button.layer?.borderWidth = selected ? 1.5 : 0.8
            button.layer?.borderColor = (selected ? NSColor(calibratedRed: 0, green: 107 / 255, blue: 80 / 255, alpha: 1) : mutedBrown.withAlphaComponent(0.25)).cgColor
            button.layer?.backgroundColor = (selected ? sage : paper).cgColor
            button.contentTintColor = darkBrown
        }
    }

    private func refreshCursorSelection() {
        for (id, button) in cursorButtons {
            let selected = id == activeCursorID
            button.layer?.borderWidth = selected ? 1.5 : 0.8
            button.layer?.borderColor = (selected ? NSColor(calibratedRed: 0, green: 107 / 255, blue: 80 / 255, alpha: 1) : mutedBrown.withAlphaComponent(0.25)).cgColor
            button.layer?.backgroundColor = (selected ? sage : paper).cgColor
            button.contentTintColor = darkBrown
        }
    }

    private func cardView() -> NSView {
        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(calibratedRed: 1, green: 253 / 255, blue: 248 / 255, alpha: 1).cgColor
        card.layer?.cornerRadius = 12
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(calibratedRed: 191 / 255, green: 220 / 255, blue: 204 / 255, alpha: 1).cgColor
        return card
    }

    private func rebuildSkinButtons() {
        skinContainer.subviews.forEach { $0.removeFromSuperview() }
        skinButtons.removeAll()
        let category = skinCategory.selectedSegment
        let skins = PetSkin.all.filter { $0.settingsGroup == category }
        let columns = panelIsWide ? 4 : 3
        let cellWidth = skinContainer.frame.width / CGFloat(columns)
        skinContainer.frame.size.height = max(panelIsWide ? 100 : 136, CGFloat((skins.count + columns - 1) / columns) * 50)
        for (index, skin) in skins.enumerated() {
            let button = NSButton(title: skin.name, target: self, action: #selector(selectSkin(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(skin.id)
            button.font = .systemFont(ofSize: 10.5)
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 8
            if let cached = cardPortraitCache[skin.id] { button.image = cached }
            else {
                let image = PanelCoatAtlas.shared.portrait(skin, size: NSSize(width: 24, height: 25))
                cardPortraitCache[skin.id] = image
                button.image = image
            }
            button.imagePosition = panelIsWide ? .imageAbove : .imageLeading
            add(button, x: CGFloat(index % columns) * cellWidth, top: CGFloat(index / columns) * 50, width: cellWidth - 4, height: 46, to: skinContainer)
            skinButtons[skin.id] = button
        }
        refreshSkinSelection()
    }
    func reloadSkins() { portraitCache.removeAll(); cardPortraitCache.removeAll(); rebuildSkinButtons() }
    @objc private func changeSkinCategory() { rebuildSkinButtons() }
    @objc private func changeSize(_ sender: NSSlider) {
        sender.doubleValue = (sender.doubleValue * 100).rounded() / 100
        scaleValue.stringValue = "\(Int((sender.doubleValue * 100).rounded()))%"
        updateRestoreButton()
        onScaleChange?(sender.doubleValue)
    }
    @objc private func changeOpacity(_ sender: NSSlider) {
        sender.doubleValue = (sender.doubleValue * 100).rounded() / 100
        opacityValue.stringValue = "\(Int((sender.doubleValue * 100).rounded()))%"
        updateRestoreButton()
        onOpacityChange?(sender.doubleValue)
    }
    @objc private func selectDesk(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        activeDeskID = id
        refreshDeskSelection()
        onDeskSkinChange?(id)
    }
    @objc private func changeAccessories() {
        var selection: PetAccessories = []
        if sunglasses.state == .on { selection.insert(.sunglasses) }
        if headphones.state == .on { selection.insert(.headphones) }
        onAccessoriesChange?(selection)
    }
    @objc private func selectCursor(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        if let message = onCursorThemeChange?(id), !message.isEmpty {
            cursorStatusLabel.stringValue = message
        }
    }
    @objc private func toggleAbout() {
        if aboutMode { changeTab(); return }
        aboutMode = true
        appearancePage.isHidden = true; settingsPage.isHidden = true; roomPage.isHidden = true
        groupPage.isHidden = false
        updatePanelSize()
        refreshDirectory()
    }

    func loadGroupCode() {
        guard groupCode.image == nil, let url = Bundle.main.url(forResource: "qq-group", withExtension: "png") else { return }
        groupCode.image = NSImage(contentsOf: url)
    }

    @objc private func toggleQQ(_ sender: NSButton) {
        guard let panel = qqPopover else { return }
        if panel.isShown { panel.performClose(nil) }
        else { loadGroupCode(); panel.show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY) }
    }

    private func updatePanelSize() {
        guard panelLayoutReady, let document = pageDocument, let heightConstraint = pageScrollHeight else { return }
        let contentHeight: CGFloat
        if aboutMode { contentHeight = 115 }
        else if tabs.selectedSegment == 2 { contentHeight = inRoom ? 350 : 232 }
        else if tabs.selectedSegment == 1 { contentHeight = panelIsWide ? 310 : 452 }
        else {
            let index = appearanceTabs.selectedSegment
            guard appearanceCards.indices.contains(index) else { return }
            let card = appearanceCards[index]
            let optionsHeight = ceil(card.fittingSize.height) + 8
            let coat = index == 0
            previewName.isHidden = !coat
            previewKeyButton?.isHidden = !coat
            let optionsTop: CGFloat = panelIsWide ? 0 : (coat ? 200 : 138)
            if let scroll = card.enclosingScrollView {
                scroll.documentView?.setFrameSize(NSSize(width: card.superview?.frame.width ?? 280, height: optionsHeight))
                appearanceScrollHeight?.constant = optionsHeight
                for constraint in appearancePage.constraints where constraint.firstAttribute == .top {
                    if (constraint.firstItem as? NSView) === appearanceTabs { constraint.constant = optionsTop }
                    if (constraint.firstItem as? NSView) === scroll { constraint.constant = optionsTop + 31 }
                }
            }
            let previewBottom: CGFloat = panelIsWide ? (coat ? 204 : 142) : 130
            contentHeight = max(previewBottom, optionsTop + 31 + optionsHeight)
        }
        let visibleHeight = min(contentHeight, max(20, availableHeight - bodyTop - 52))
        let newSize = NSSize(width: panelWidth, height: bodyTop + visibleHeight + 52)
        document.frame.size.height = contentHeight
        heightConstraint.constant = visibleHeight
        if view.frame.size != newSize { view.setFrameSize(newSize); onContentSizeChange?(newSize) }
    }

    @objc private func openSupport() { NSWorkspace.shared.open(URL(string: "https://afdian.com/a/guinea_pig_garden")!) }

    private func updatePeers(_ peers: [(String, LocalPeers.Peer)]) {
        let ids = Set(peers.map { $0.0 })
        for id in Array(peerRows.keys) where !ids.contains(id) {
            peerRows.removeValue(forKey: id)?.removeFromSuperview()
        }
        let height = max(peerScroll.contentSize.height, CGFloat(peers.count) * 108)
        if peerDocument.frame.size != NSSize(width: 264, height: height) {
            peerDocument.frame = NSRect(x: 0, y: 0, width: 264, height: height)
        }
        for (index, item) in peers.enumerated() {
            let (id, peer) = item
            let row: PeerRow
            if let existing = peerRows[id] { row = existing }
            else {
                row = PeerRow(frame: .zero)
                peerRows[id] = row
                peerDocument.addSubview(row)
                row.onInteraction = { [weak self, weak row] kind in
                    guard let self, let row else { return }
                    let sent = self.onInteraction?(id, kind) == true
                    row.setInteractionMessage(sent ? (kind == "poke" ? "已打招呼。" : "已送出一片草叶。") : "发送失败，请检查连接或稍后重试。")
                }
            }
            let frame = NSRect(x: 0, y: CGFloat(index) * 108, width: 264, height: 102)
            if row.frame != frame { row.frame = frame }
            let skinName = PetSkin.named(peer.skin).name
            let displayName = peer.nickname.isEmpty ? skinName : peer.nickname + " · " + skinName
            let status = !peer.supportsActivity ? " · 旧版" : (!peer.sharingActivity ? " · 已暂停动作" : "")
            row.update(name: displayName + " · " + String(id.prefix(4)) + status, image: portrait(peer.skin), keys: peer.keys, clicks: peer.clicks)
        }
    }

    private func portrait(_ id: String) -> NSImage? {
        let skin = PetSkin.named(id)
        if let cached = portraitCache[skin.id] { return cached }
        let image = PanelCoatAtlas.shared.portrait(skin, size: NSSize(width: 38, height: 40))
        portraitCache[skin.id] = image
        return image
    }

    @objc private func changeTab() {
        aboutMode = false
        appearancePage.isHidden = tabs.selectedSegment != 0
        settingsPage.isHidden = tabs.selectedSegment != 1
        if !settingsPage.isHidden { onDesktopShown?() }
        roomPage.isHidden = tabs.selectedSegment != 2
        if !roomPage.isHidden { updatePeers(pendingPeers) }
        groupPage.isHidden = true
        updatePanelSize()
        refreshDirectory()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        if !settingsPage.isHidden { onDesktopShown?() }
        if let screen = view.window?.screen { availableHeight = max(180, screen.visibleFrame.height - 24); updatePanelSize() }
        if escapeMonitor == nil {
            escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
                guard let self else { return event }
                if event.type == .leftMouseDown, self.qqPopover?.isShown == true {
                    let inPopup = event.window === self.qqPopover?.contentViewController?.view.window
                    let onButton = event.window === self.view.window && self.qqButton.bounds.contains(self.qqButton.convert(event.locationInWindow, from: nil))
                    if !inPopup && !onButton { self.qqPopover?.performClose(nil) }
                }
                if event.type == .keyDown, event.keyCode == 53,
                   event.window === self.view.window || event.window === self.qqPopover?.contentViewController?.view.window {
                    self.cancelDraftOrClose()
                    return nil
                }
                return event
            }
            resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.qqPopover?.performClose(nil)
            }
        }
        refreshDirectory()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        if let escapeMonitor = escapeMonitor { NSEvent.removeMonitor(escapeMonitor); self.escapeMonitor = nil }
        if let resignObserver = resignObserver { NotificationCenter.default.removeObserver(resignObserver); self.resignObserver = nil }
        qqPopover?.performClose(nil)
        directory = nil
        showPublicRooms([])
    }

    private func refreshDirectory() {
        guard !inRoom, !roomPage.isHidden, view.window?.isVisible == true else {
            directory = nil
            if !publicEntries.isEmpty { showPublicRooms([]) }
            return
        }
        if directory == nil { directory = RoomDirectory() }
        guard let directory = directory else { return }
        let entries = directory.refresh(now: ProcessInfo.processInfo.systemUptime)
        let unchanged = entries.elementsEqual(publicEntries) {
            $0.code == $1.code && $0.host == $1.host && $0.name == $1.name && $0.count == $1.count
        }
        if !unchanged {
            showPublicRooms(entries)
        }
        directoryStatus.isHidden = !entries.isEmpty
        directoryStatus.stringValue = directory.connected ? "暂无公开房间" : directory.status
        retryDirectory.isHidden = directory.connected || directory.status == "连接中" || directory.status == "未连接"
    }

    @objc private func retryPublicDirectory() {
        directory = nil
        showPublicRooms([])
        refreshDirectory()
    }

    private func showPublicRooms(_ entries: [RoomDirectory.Entry]) {
        publicEntries = entries
        publicDocument.subviews.forEach { $0.removeFromSuperview() }
        publicDocument.frame = NSRect(x: 0, y: 0, width: 253, height: CGFloat(entries.count) * 32)
        for (i, entry) in entries.enumerated() {
            let top = CGFloat(i) * 32
            let name = NSTextField(labelWithString: entry.label)
            name.font = .systemFont(ofSize: 12, weight: .medium)
            name.lineBreakMode = .byTruncatingTail
            name.toolTip = entry.label
            add(name, x: 5, top: top + 7, width: 146, height: 18, to: publicDocument)
            let seats = NSTextField(labelWithString: "\(entry.count)/\(RoomMembership.capacity)")
            seats.font = .systemFont(ofSize: 11)
            seats.textColor = mutedBrown
            add(seats, x: 154, top: top + 8, width: 40, height: 17, to: publicDocument)
            let full = entry.count >= RoomMembership.capacity
            let join = footerButton(full ? "已满" : "加入", action: #selector(joinListedRoom(_:)))
            join.isEnabled = !full
            join.identifier = NSUserInterfaceItemIdentifier(entry.code)
            add(join, x: 197, top: top + 3, width: 52, height: 26, to: publicDocument)
        }
    }

    @objc private func joinListedRoom(_ sender: NSButton) {
        guard let code = sender.identifier?.rawValue,
              let entry = publicEntries.first(where: { $0.code == code }), entry.count < RoomMembership.capacity else { return }
        networkError = ""
        onJoinPublicRoom?(entry)
    }

    private func roomChoice(_ title: String, publicRoom: Bool) -> NSButton {
        let button = footerButton(title, action: #selector(createRoomAction(_:)))
        button.tag = publicRoom ? 1 : 0
        button.setAccessibilityLabel(title)
        button.cell?.wraps = true
        if !publicRoom { button.layer?.backgroundColor = NSColor(calibratedRed: 0.93, green: 0.98, blue: 0.95, alpha: 1).cgColor }
        let text = NSMutableAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: darkBrown])
        button.attributedTitle = text
        return button
    }

    @objc private func selectSkin(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        onSelectSkin?(id)
    }
    @objc private func toggleLabels(_ sender: NSButton) { onShowLabelsChange?(sender.state == .on) }
    func setLoginAtStartup(enabled: Bool, pending: Bool, message: String) {
        loginRegistered = enabled || pending
        loginSwitch.state = pending ? .mixed : (enabled ? .on : .off)
        loginMessage.stringValue = message
    }
    @objc private func toggleLoginAtStartup(_ sender: NSButton) { onLoginAtStartupChange?(!loginRegistered) }
    @objc private func toggleClickThrough(_ sender: NSButton) { onClickThroughChange?(sender.state == .on) }
    func setNetworkError(_ message: String) { networkError = message }
    @objc private func toggleShareActivity(_ sender: NSButton) { onShareActivityChange?(sender.state == .on) }
    @objc private func createRoomAction(_ sender: NSButton) { networkError = ""; onCreateRoom?(sender.tag == 1) }
    @objc private func joinRoomAction() { networkError = ""; onJoinRoom?(joinCode.stringValue) }
    @objc private func exitRoomAction() { onExitRoom?() }
    @objc private func copyRoomAction() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(roomCodeLabel.stringValue, forType: .string)
    }
    @objc private func openFeedback() {
        if let url = URL(string: "https://github.com/gwtt/guinea-pig-keyboard/issues/new/choose") { NSWorkspace.shared.open(url) }
    }
    @objc private func quitApp() { onQuit?() }
    @objc private func closePanel() { onClose?() }

    private func sectionLabel(_ value: String) -> NSTextField {
        let label = NSTextField(labelWithString: value)
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = mutedBrown
        return label
    }

    private func controlButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = sage.cgColor
        button.layer?.cornerRadius = 8
        button.font = .systemFont(ofSize: 17, weight: .medium)
        button.contentTintColor = darkBrown
        return button
    }

    private func footerButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = sage.cgColor
        button.layer?.cornerRadius = 9
        button.font = .systemFont(ofSize: 12, weight: .semibold)
        button.contentTintColor = darkBrown
        return button
    }

    private func add(_ child: NSView, x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat, to root: NSView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: x),
            child.topAnchor.constraint(equalTo: root.topAnchor, constant: top),
            child.widthAnchor.constraint(equalToConstant: width),
            child.heightAnchor.constraint(equalToConstant: height)
        ])
    }

    private func add(_ child: NSView, trailing: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat, to root: NSView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(child)
        NSLayoutConstraint.activate([
            child.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -trailing),
            child.topAnchor.constraint(equalTo: root.topAnchor, constant: top),
            child.widthAnchor.constraint(equalToConstant: width),
            child.heightAnchor.constraint(equalToConstant: height)
        ])
    }
}

final class PanelCoatAtlas {
    static let shared: PanelCoatAtlas = {
        let image = Bundle.main.url(forResource: "panel-coats", withExtension: "png")
            .flatMap { NSImage(contentsOf: $0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        return PanelCoatAtlas(image: image)
    }()
    private let image: CGImage?
    private let indices: [String: Int]
    private var tiles: [String: CGImage] = [:]

    init(image: CGImage?) {
        self.image = image?.width == 576 && image?.height == 192 ? image : nil
        indices = Dictionary(uniqueKeysWithValues: PetSkin.all.prefix(22).enumerated().map { ($0.element.id, $0.offset) })
    }

    func tile(for skin: PetSkin) -> CGImage? {
        if let cached = tiles[skin.id] { return cached }
        guard !skin.isCustom, let index = indices[skin.id], let image = image,
              let tile = image.cropping(to: CGRect(x: CGFloat((index % 8) * 72), y: CGFloat((index / 8) * 64), width: 72, height: 64)) else { return nil }
        tiles[skin.id] = tile
        return tile
    }

    func portrait(_ skin: PetSkin, size: NSSize) -> NSImage? {
        guard let tile = tile(for: skin) else { return skin.portrait(size: size) }
        return NSImage(cgImage: tile, size: size)
    }
}

extension PetSkin {
    var settingsGroup: Int {
        if isCustom { return 3 }
        if isProne { return 2 }
        return id.hasPrefix("pixel-longhair-") ? 1 : 0
    }
}

private final class SettingsCardView: NSView {
    var closeAction: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func cancelOperation(_ sender: Any?) { closeAction?() }
}

private final class GardenBackdropView: NSView {
    override var isFlipped: Bool { true }
    private static let windowArt = Bundle.main.url(forResource: "garden-window", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
    private let sky = NSGradient(starting: NSColor(srgbRed: 0.71, green: 0.93, blue: 0.93, alpha: 1),
                                 ending: NSColor(srgbRed: 1, green: 0.97, blue: 0.78, alpha: 1))
    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width, h = bounds.height, horizon = round(h * 0.71)
        sky?.draw(in: bounds, angle: 10)
        NSColor(srgbRed: 1, green: 0.99, blue: 0.86, alpha: 0.38).setFill()
        for (start, width) in [(CGFloat(0.67), CGFloat(0.15)), (0.91, 0.055)] {
            let ray = NSBezierPath()
            ray.move(to: NSPoint(x: w * start, y: 0))
            ray.line(to: NSPoint(x: w * (start + width), y: 0))
            ray.line(to: NSPoint(x: w * (start + width) - h * 0.64, y: horizon))
            ray.line(to: NSPoint(x: w * start - h * 0.64, y: horizon))
            ray.close()
            ray.fill()
        }
        NSColor(srgbRed: 1, green: 0.89, blue: 0.68, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: horizon, width: w, height: h - horizon)).fill()
        NSColor(srgbRed: 0.89, green: 0.70, blue: 0.42, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: horizon, width: w, height: 2)).fill()
        let width = min(99, w * 0.33, h * 0.54)
        NSGraphicsContext.current?.imageInterpolation = .none
        Self.windowArt?.draw(in: NSRect(x: w * 0.065, y: h * 0.10, width: width, height: width * 45 / 77),
                             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class PeerRow: NSView {
    private let portrait = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let keys = NSTextField(labelWithString: "")
    private let clicks = NSTextField(labelWithString: "")
    private let interactionMessage = NSTextField(labelWithString: "")
    private let poke = NSButton(title: "戳一戳", target: nil, action: nil)
    private let feed = NSButton(title: "投喂", target: nil, action: nil)
    var onInteraction: ((String) -> Void)? { didSet { poke.isHidden = onInteraction == nil; feed.isHidden = onInteraction == nil; needsLayout = true } }
    private let rename = NSButton(title: "改名", target: nil, action: nil)
    private let nameInput = NSTextField()
    private let saveName = NSButton(title: "保存", target: nil, action: nil)
    private let cancelName = NSButton(title: "取消", target: nil, action: nil)
    private let nameError = NSTextField(labelWithString: "")
    var canRename = false { didSet { rename.isHidden = !canRename; needsLayout = true } }
    var savedNickname = ""
    var onSaveNickname: ((String) -> Bool)?
    private var editingName = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedRed: 237/255, green: 250/255, blue: 244/255, alpha: 1).cgColor
        layer?.cornerRadius = 9
        portrait.imageScaling = .scaleProportionallyUpOrDown
        addSubview(portrait)
        for label in [name, keys, clicks] {
            label.lineBreakMode = .byTruncatingTail
            label.textColor = NSColor(calibratedRed: 24/255, green: 62/255, blue: 54/255, alpha: 1)
            addSubview(label)
        }
        name.lineBreakMode = .byTruncatingMiddle
        name.font = .systemFont(ofSize: 12, weight: .semibold)
        interactionMessage.font = .systemFont(ofSize: 10)
        interactionMessage.lineBreakMode = .byTruncatingTail
        addSubview(interactionMessage)
        poke.target = self
        poke.action = #selector(pokeAction)
        poke.isHidden = true
        addSubview(poke)
        feed.target = self
        feed.action = #selector(feedAction)
        feed.isHidden = true
        addSubview(feed)
        rename.target = self
        rename.action = #selector(beginRename)
        rename.isHidden = true
        addSubview(rename)
        nameInput.placeholderString = "昵称"
        nameInput.target = self
        nameInput.action = #selector(saveRename)
        nameInput.isHidden = true
        addSubview(nameInput)
        saveName.target = self
        saveName.action = #selector(saveRename)
        saveName.isHidden = true
        addSubview(saveName)
        cancelName.target = self
        cancelName.action = #selector(cancelRename)
        cancelName.isHidden = true
        addSubview(cancelName)
        nameError.font = .systemFont(ofSize: 10)
        nameError.textColor = NSColor(calibratedRed: 0.65, green: 0.30, blue: 0.22, alpha: 1)
        nameError.stringValue = "昵称无效或超过 16 字"
        nameError.isHidden = true
        addSubview(nameError)
        keys.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        clicks.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    override func layout() {
        super.layout()
        let offset: CGFloat = onInteraction == nil ? 0 : 46
        portrait.frame = NSRect(x: 8, y: 8 + offset, width: 48, height: 40)
        interactionMessage.frame = NSRect(x: 62, y: 2, width: bounds.width - 70, height: 16)
        poke.frame = NSRect(x: 62, y: 20, width: 80, height: 24)
        feed.frame = NSRect(x: 148, y: 20, width: 80, height: 24)
        name.frame = NSRect(x: 62, y: bounds.height - 24, width: bounds.width - (canRename ? 124 : 70), height: 18)
        rename.frame = NSRect(x: bounds.width - 59, y: bounds.height - 28, width: 54, height: 24)
        nameInput.frame = NSRect(x: 62, y: bounds.height - 28, width: bounds.width - 174, height: 24)
        saveName.frame = NSRect(x: bounds.width - 108, y: bounds.height - 28, width: 50, height: 24)
        cancelName.frame = NSRect(x: bounds.width - 57, y: bounds.height - 28, width: 52, height: 24)
        nameError.frame = NSRect(x: 62, y: 7, width: bounds.width - 70, height: 16)
        let column = (bounds.width - 70) / 2
        keys.frame = NSRect(x: 62, y: 7 + offset, width: column - 4, height: 16)
        clicks.frame = NSRect(x: 62 + column, y: 7 + offset, width: column - 4, height: 16)
    }
    func update(name value: String, image: NSImage?, keys keyCount: UInt64, clicks clickCount: UInt64) {
        if name.stringValue != value { name.stringValue = value; name.toolTip = value }
        if portrait.image !== image { portrait.image = image }
        let keyText = "按键 \(Self.compact(keyCount))", clickText = "点击 \(Self.compact(clickCount))"
        if keys.stringValue != keyText { keys.stringValue = keyText }
        if clicks.stringValue != clickText { clicks.stringValue = clickText }
        keys.toolTip = "按键 \(keyCount)"
        clicks.toolTip = "点击 \(clickCount)"
    }
    func setInteractionMessage(_ message: String) { interactionMessage.stringValue = message; interactionMessage.toolTip = message }
    @objc private func pokeAction() { onInteraction?("poke") }
    @objc private func feedAction() { onInteraction?("feed") }
    @objc private func beginRename() {
        editingName = true
        nameInput.stringValue = savedNickname
        nameError.isHidden = true
        updateEditing()
        window?.makeFirstResponder(nameInput)
    }
    @objc private func saveRename() {
        guard onSaveNickname?(nameInput.stringValue) == true else {
            nameError.isHidden = false
            keys.isHidden = true
            clicks.isHidden = true
            return
        }
        editingName = false
        updateEditing()
    }
    @objc private func cancelRename() { editingName = false; updateEditing() }
    private func updateEditing() {
        name.isHidden = editingName
        rename.isHidden = editingName || !canRename
        nameInput.isHidden = !editingName
        saveName.isHidden = !editingName
        cancelName.isHidden = !editingName
        nameError.isHidden = true
        keys.isHidden = false
        clicks.isHidden = false
    }
    private static func compact(_ value: UInt64) -> String {
        let unit: UInt64
        let suffix: String
        if value >= 100_000_000 { unit = 100_000_000; suffix = "亿" }
        else if value >= 10_000 { unit = 10_000; suffix = "万" }
        else { return String(value) }
        let whole = value / unit, tenth = (value % unit) / (unit / 10)
        return tenth == 0 ? "\(whole)\(suffix)" : "\(whole).\(tenth)\(suffix)"
    }
}
