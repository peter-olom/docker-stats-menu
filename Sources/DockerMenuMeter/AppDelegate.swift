import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, SettingsWindowControllerDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let statsService = DockerStatsService()
    private var snapshot = DockerSnapshot.empty
    private var preferences = Preferences.load()
    private var refreshTimer: Timer?
    private var isRefreshing = false
    private var settingsWindowController: SettingsWindowController?
    private let statusItemWidth: CGFloat = 86
    private let menuMinimumWidth: CGFloat = 480
    private var isMenuOpen = false
    private var needsMenuRebuildAfterClose = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: statusItemWidth)
        configureStatusButton()
        statusItem.menu = menu

        menu.delegate = self
        menu.minimumWidth = menuMinimumWidth
        updateStatusTitle(text: "...", warning: false)
        rebuildMenu()
        scheduleRefreshTimer()
        refreshNow()
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        needsMenuRebuildAfterClose = false
        rebuildMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false

        if needsMenuRebuildAfterClose {
            needsMenuRebuildAfterClose = false
            rebuildMenu()
        }
    }

    func settingsWindowController(_ controller: SettingsWindowController, didUpdate preferences: Preferences) {
        self.preferences = preferences
        scheduleRefreshTimer()
        updateStatusFromSnapshot()
        rebuildMenu()
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        button.imagePosition = .imageLeft
        button.imageHugsTitle = true
        button.alignment = .center
        button.toolTip = "Docker CPU and memory"

        let image = NSImage(
            systemSymbolName: "shippingbox.fill",
            accessibilityDescription: "Docker"
        ) ?? NSImage(
            systemSymbolName: "cube.box.fill",
            accessibilityDescription: "Docker"
        )

        image?.isTemplate = true
        button.image = image
    }

    private func scheduleRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(
            timeInterval: preferences.refreshInterval,
            target: self,
            selector: #selector(refreshNow),
            userInfo: nil,
            repeats: true
        )
    }

    @objc private func refreshNow() {
        guard !isRefreshing else { return }
        isRefreshing = true
        updateRefreshMenuItem(enabled: false)

        DispatchQueue.global(qos: .utility).async { [statsService] in
            let loadedSnapshot = statsService.loadSnapshot()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.snapshot = loadedSnapshot
                self.isRefreshing = false
                self.updateStatusFromSnapshot()
                self.rebuildMenuWhenClosed()
            }
        }
    }

    private func rebuildMenuWhenClosed() {
        if isMenuOpen {
            needsMenuRebuildAfterClose = true
        } else {
            rebuildMenu()
        }
    }

    private func updateStatusFromSnapshot() {
        if snapshot.isDockerUnavailable {
            updateStatusTitle(text: "offline", warning: true)
            return
        }

        if snapshot.containers.isEmpty {
            updateStatusTitle(text: "idle", warning: false)
            return
        }

        let memory = SizeFormatter.short(snapshot.totalMemoryUsedBytes)
        let cpu = NumberFormatter.menuPercent(snapshot.totalCPUPercent)
        let warning = snapshot.totalMemoryPercent >= preferences.memoryWarningPercent ||
            snapshot.totalCPUPercent >= preferences.cpuWarningPercent

        updateStatusTitle(text: "\(memory) \(cpu)", warning: warning)
    }

    private func updateStatusTitle(text: String, warning: Bool) {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        ]

        if warning {
            attributes[.foregroundColor] = NSColor.systemOrange
        }

        statusItem.button?.contentTintColor = warning ? .systemOrange : nil
        statusItem.button?.attributedTitle = NSAttributedString(string: text, attributes: attributes)
    }

    private func rebuildMenu() {
        menu.minimumWidth = menuMinimumWidth
        menu.removeAllItems()

        if let errorMessage = snapshot.errorMessage {
            addDisabledItem("Docker unavailable")
            addDisabledItem(errorMessage)
            menu.addItem(.separator())
            addAction("Open Docker Desktop", action: #selector(openDockerDesktop))
            addAction("Refresh Now", action: #selector(refreshNow), enabled: !isRefreshing)
            menu.addItem(.separator())
            addAction("Settings...", action: #selector(openSettings))
            addAction("Quit", action: #selector(quit))
            return
        }

        addDisabledItem(summaryLine())
        addDisabledItem("Updated \(relativeUpdateText(for: snapshot.generatedAt))")
        menu.addItem(.separator())

        addAction("Refresh Now", action: #selector(refreshNow), enabled: !isRefreshing)
        addAction("Settings...", action: #selector(openSettings))
        menu.addItem(sortSubmenu())
        menu.addItem(refreshIntervalSubmenu())
        menu.addItem(.separator())

        if snapshot.containers.isEmpty {
            addDisabledItem("No running containers")
        } else {
            addServiceList()
        }

        menu.addItem(.separator())
        addAction("Open Docker Desktop", action: #selector(openDockerDesktop))
        addAction("Quit", action: #selector(quit))
    }

    private func summaryLine() -> String {
        let count = snapshot.containers.count
        let cpu = NumberFormatter.menuPercent(snapshot.totalCPUPercent)
        let memoryUsed = SizeFormatter.readable(snapshot.totalMemoryUsedBytes)
        let memoryLimit = SizeFormatter.readable(snapshot.memoryLimitBytes)
        let memoryPercent = NumberFormatter.menuPercent(snapshot.totalMemoryPercent)

        return "\(count) running | CPU \(cpu) | Memory \(memoryUsed) / \(memoryLimit) (\(memoryPercent))"
    }

    private func relativeUpdateText(for date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .abbreviated
        return formatter.string(for: date) ?? "just now"
    }

    private func containerHeader() -> String {
        fixed("Container", width: 30) +
            fixed("CPU", width: 8, alignRight: true) +
            fixed("Memory", width: 12, alignRight: true) +
            fixed("PIDs", width: 6, alignRight: true)
    }

    private func addServiceList() {
        addDisabledItem("Projects")
        for group in snapshot.grouped(by: preferences.sortMode) {
            if group.isStandalone {
                if !group.containers.isEmpty {
                    addDisabledItem("Standalone")
                }
                for metric in group.containers {
                    addDisabledItem(containerLine(metric))
                }
            } else {
                menu.addItem(projectMenuItem(for: group))
            }
        }
    }

    private func projectMenuItem(for group: ContainerGroup) -> NSMenuItem {
        let memory = SizeFormatter.short(group.totalMemoryUsedBytes)
        let cpu = NumberFormatter.menuPercent(group.totalCPUPercent)
        let title = fixed(group.title, width: 24) +
            fixed("\(group.containers.count)", width: 5, alignRight: true) +
            fixed(memory, width: 10, alignRight: true) +
            fixed(cpu, width: 8, alignRight: true)
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = true
        item.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                .foregroundColor: NSColor.labelColor
            ]
        )

        let submenu = NSMenu(title: group.title)
        let header = NSMenuItem(title: containerHeader(), action: nil, keyEquivalent: "")
        header.isEnabled = false
        header.attributedTitle = NSAttributedString(
            string: containerHeader(),
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        submenu.addItem(header)

        for metric in group.containers {
            let service = NSMenuItem(title: containerLine(metric), action: nil, keyEquivalent: "")
            service.isEnabled = false
            service.attributedTitle = NSAttributedString(
                string: containerLine(metric),
                attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: NSColor.labelColor
                ]
            )
            submenu.addItem(service)
        }

        item.submenu = submenu
        return item
    }

    private func containerLine(_ metric: ContainerMetric) -> String {
        let warning = metric.memoryPercent >= preferences.memoryWarningPercent ||
            metric.cpuPercent >= preferences.cpuWarningPercent
        let name = warning ? "! \(metric.name)" : metric.name

        return fixed(name, width: 30) +
            fixed(NumberFormatter.menuPercent(metric.cpuPercent), width: 8, alignRight: true) +
            fixed(SizeFormatter.short(metric.memoryUsedBytes), width: 12, alignRight: true) +
            fixed(metric.pids, width: 6, alignRight: true)
    }

    private func fixed(_ value: String, width: Int, alignRight: Bool = false) -> String {
        let trimmed = value.count > width ? String(value.prefix(max(0, width - 1))) + "…" : value
        let padding = max(0, width - trimmed.count)
        let spaces = String(repeating: " ", count: padding)
        return alignRight ? spaces + trimmed : trimmed + spaces
    }

    private func addDisabledItem(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                .foregroundColor: NSColor.labelColor
            ]
        )
        menu.addItem(item)
    }

    private func addAction(_ title: String, action: Selector, enabled: Bool = true) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        menu.addItem(item)
    }

    private func sortSubmenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Sort", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "Sort")

        for mode in SortMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(setSortMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = preferences.sortMode == mode ? .on : .off
            submenu.addItem(item)
        }

        parent.submenu = submenu
        return parent
    }

    private func refreshIntervalSubmenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Refresh Every", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "Refresh Every")
        let intervals: [(String, TimeInterval)] = [
            ("5 seconds", 5),
            ("10 seconds", 10),
            ("15 seconds", 15),
            ("30 seconds", 30),
            ("60 seconds", 60)
        ]

        for interval in intervals {
            let item = NSMenuItem(title: interval.0, action: #selector(setRefreshInterval(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = interval.1
            item.state = preferences.refreshInterval == interval.1 ? .on : .off
            submenu.addItem(item)
        }

        parent.submenu = submenu
        return parent
    }

    private func updateRefreshMenuItem(enabled: Bool) {
        menu.items.first { $0.title == "Refresh Now" }?.isEnabled = enabled
    }

    @objc private func setSortMode(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String, let mode = SortMode(rawValue: rawValue) else {
            return
        }
        preferences.sortMode = mode
        preferences.save()
        rebuildMenu()
    }

    @objc private func setRefreshInterval(_ sender: NSMenuItem) {
        guard let interval = sender.representedObject as? TimeInterval else {
            return
        }
        preferences.refreshInterval = interval
        preferences.save()
        scheduleRefreshTimer()
        rebuildMenu()
    }

    @objc private func openSettings() {
        if settingsWindowController == nil {
            let controller = SettingsWindowController(preferences: preferences)
            controller.delegate = self
            settingsWindowController = controller
        }

        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openDockerDesktop() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Docker"]
        try? process.run()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension NumberFormatter {
    static func menuPercent(_ value: Double) -> String {
        if value >= 100 {
            return "\(Int(value.rounded()))%"
        }

        if value >= 10 {
            return String(format: "%.0f%%", value)
        }

        return String(format: "%.1f%%", value)
    }
}
