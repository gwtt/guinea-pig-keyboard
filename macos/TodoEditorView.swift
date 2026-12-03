import AppKit

@MainActor final class TodoEditorView: NSView {
    var onChanged: (() -> Void)?
    private let store: DeskTodos
    private let input = NSTextField()
    private let current = NSTextField(wrappingLabelWithString: "")
    private let message = NSTextField(wrappingLabelWithString: "")
    private let finish = NSButton(title: "完成", target: nil, action: nil)
    private var history: TodoHistoryWindow?
    var isEditing: Bool { window?.isKeyWindow == true && input.currentEditor() != nil }

    init(store: DeskTodos) {
        self.store = store
        super.init(frame: .zero)
        input.placeholderString = "一句话待办"
        input.setAccessibilityLabel("一句话待办")
        input.cell?.usesSingleLineMode = true
        input.target = self; input.action = #selector(addTodo)
        let add = NSButton(title: "记下", target: self, action: #selector(addTodo))
        let show = NSButton(title: "待办表", target: self, action: #selector(openHistory))
        finish.target = self; finish.action = #selector(completeCurrent)
        let actions = NSStackView(views: [add, show])
        let pending = NSStackView(views: [current, finish])
        message.textColor = .systemRed
        let visibility = NSTextField(wrappingLabelWithString: "房间好友可见当前一条，待办表仅自己可见。")
        visibility.font = .systemFont(ofSize: 11); visibility.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [input, actions, pending, visibility, message])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: topAnchor), stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor), input.widthAnchor.constraint(equalTo: stack.widthAnchor),
            pending.widthAnchor.constraint(equalTo: stack.widthAnchor), message.widthAnchor.constraint(equalTo: stack.widthAnchor)])
        finish.setContentHuggingPriority(.required, for: .horizontal)
        message.stringValue = store.loadError ?? ""
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func refresh() {
        current.stringValue = store.current?.signCaption ?? "暂无待办"
        current.toolTip = store.current?.text
        finish.isHidden = store.current == nil
        history?.refresh()
    }

    @objc private func addTodo() {
        do {
            try store.add(input.stringValue)
            input.stringValue = ""
            input.currentEditor()?.string = ""
            message.stringValue = ""
            onChanged?(); refresh()
            window?.makeFirstResponder(input)
        } catch { message.stringValue = error.localizedDescription }
    }

    @objc private func completeCurrent() {
        guard let item = store.current else { return }
        do { try store.complete(item.id); message.stringValue = ""; onChanged?(); refresh() }
        catch { message.stringValue = error.localizedDescription }
    }

    @objc private func openHistory() {
        if history == nil {
            history = TodoHistoryWindow(store: store)
            history?.onChanged = { [weak self] in self?.onChanged?() }
        }
        history?.refresh()
        history?.window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor private final class TodoHistoryWindow: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    var onChanged: (() -> Void)?
    private let store: DeskTodos
    private let period = NSSegmentedControl(labels: ["日", "月", "年"], trackingMode: .selectOne, target: nil, action: nil)
    private let date = NSDatePicker()
    private let table = NSTableView()
    private let finish = NSButton(title: "完成所选待办", target: nil, action: nil)
    private let message = NSTextField(labelWithString: "")
    private var rows: [(text: String, item: DeskTodo?)] = []
    private var calendar: Calendar { var cal = Calendar(identifier: .gregorian); cal.timeZone = .current; return cal }

    init(store: DeskTodos) {
        self.store = store
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 450, height: 335),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "待办表"; window.isReleasedWhenClosed = false; window.minSize = NSSize(width: 405, height: 245)
        window.level = .floating; window.center()
        period.selectedSegment = 0; period.target = self; period.action = #selector(refresh)
        date.datePickerStyle = .textFieldAndStepper; date.datePickerElements = [.yearMonthDay]
        date.dateValue = Date(); date.calendar = calendar; date.target = self; date.action = #selector(refresh)
        let back = NSButton(title: "上一期", target: self, action: #selector(move(_:))); back.tag = -1
        let next = NSButton(title: "下一期", target: self, action: #selector(move(_:))); next.tag = 1
        let filters = NSStackView(views: [period, date, back, next])
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tasks"))
        column.width = 400; column.resizingMask = .autoresizingMask
        table.autoresizingMask = [.width]
        table.addTableColumn(column); table.headerView = nil; table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self; table.delegate = self; table.setAccessibilityLabel("待办记录")
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.documentView = table
        finish.target = self; finish.action = #selector(completeSelected)
        message.textColor = .systemRed
        let footer = NSStackView(views: [finish, message])
        let stack = NSStackView(views: [filters, scroll, footer]); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        if let root = window.contentView {
            root.addSubview(stack)
            NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
                stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12), stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
                stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12), scroll.widthAnchor.constraint(equalTo: stack.widthAnchor)])
        }
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func move(_ sender: NSButton) {
        let units: [Calendar.Component] = [.day, .month, .year]
        if let moved = calendar.date(byAdding: units[period.selectedSegment], value: sender.tag, to: date.dateValue) { date.dateValue = moved; refresh() }
    }

    @objc func refresh() {
        let parts = calendar.dateComponents([.year, .month, .day], from: date.dateValue)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return }
        let key = String(format: "%04d-%02d-%02d", year, month, day)
        let level = period.selectedSegment
        let prefix = String(key.prefix([10, 7, 4][level]))
        rows = []
        var previous = ""
        for item in store.items.filter({ $0.created.hasPrefix(prefix) }).sorted(by: { $0.created < $1.created }) {
            let group = String(item.created.prefix(level == 2 ? 7 : 10))
            if group != previous { rows.append((group, nil)); previous = group }
            let stamp = String(item.created.prefix(16)).replacingOccurrences(of: "T", with: " ")
            let when = level == 2 ? String(stamp.dropFirst(5)) : String(stamp.suffix(5))
            let done = item.completed.map { "  ·  完成于 " + String($0.prefix(16)).replacingOccurrences(of: "T", with: " ") } ?? ""
            rows.append(((item.completed == nil ? "☐  " : "☑  ") + when + "  " + item.text + done, item))
        }
        if rows.isEmpty { rows.append(("这段时间没有待办记录", nil)) }
        table.reloadData(); table.deselectAll(nil); finish.isEnabled = false; message.stringValue = store.loadError ?? ""
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let label = NSTextField(wrappingLabelWithString: rows[row].text)
        if rows[row].item == nil { label.font = .boldSystemFont(ofSize: 13) }
        return label
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        let width = max(100, tableView.tableColumns.first?.width ?? 380)
        let rect = (rows[row].text as NSString).boundingRect(with: NSSize(width: width - 12, height: .greatestFiniteMagnitude),
                      options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: NSFont.systemFont(ofSize: 13)])
        return max(23, ceil(rect.height) + 6)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let index = table.selectedRow
        finish.isEnabled = rows.indices.contains(index) && rows[index].item.map { $0.completed == nil } == true
    }

    @objc private func completeSelected() {
        guard rows.indices.contains(table.selectedRow), let item = rows[table.selectedRow].item else { return }
        do { try store.complete(item.id); onChanged?(); refresh() } catch { message.stringValue = error.localizedDescription }
    }
}
