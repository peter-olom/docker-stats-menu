import AppKit

@MainActor
protocol SettingsWindowControllerDelegate: AnyObject {
    func settingsWindowController(_ controller: SettingsWindowController, didUpdate preferences: Preferences)
}

final class SettingsWindowController: NSWindowController {
    weak var delegate: SettingsWindowControllerDelegate?

    private var preferences: Preferences
    private let refreshPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let sortPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let memorySlider = NSSlider(value: 80, minValue: 40, maxValue: 100, target: nil, action: nil)
    private let memoryValueLabel = NSTextField(labelWithString: "")
    private let cpuSlider = NSSlider(value: 300, minValue: 50, maxValue: 800, target: nil, action: nil)
    private let cpuValueLabel = NSTextField(labelWithString: "")

    init(preferences: Preferences) {
        self.preferences = preferences
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        buildContent()
        applyPreferences()
    }

    required init?(coder: NSCoder) {
        nil
    }

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 18
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            root.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),
            root.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -22)
        ])

        root.addArrangedSubview(settingRow(label: "Refresh", control: refreshPopup))
        root.addArrangedSubview(settingRow(label: "Sort", control: sortPopup))
        root.addArrangedSubview(sliderRow(label: "Memory warning", slider: memorySlider, valueLabel: memoryValueLabel))
        root.addArrangedSubview(sliderRow(label: "CPU warning", slider: cpuSlider, valueLabel: cpuValueLabel))

        refreshPopup.addItems(withTitles: ["5 seconds", "10 seconds", "15 seconds", "30 seconds", "60 seconds"])
        refreshPopup.target = self
        refreshPopup.action = #selector(updateRefreshInterval)

        sortPopup.addItems(withTitles: SortMode.allCases.map(\.title))
        sortPopup.target = self
        sortPopup.action = #selector(updateSortMode)

        memorySlider.target = self
        memorySlider.action = #selector(updateMemoryWarning)

        cpuSlider.target = self
        cpuSlider.action = #selector(updateCPUWarning)
    }

    private func settingRow(label: String, control: NSView) -> NSStackView {
        let labelView = NSTextField(labelWithString: label)
        labelView.font = .systemFont(ofSize: 13, weight: .medium)
        labelView.widthAnchor.constraint(equalToConstant: 118).isActive = true

        let row = NSStackView(views: [labelView, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        control.widthAnchor.constraint(equalToConstant: 170).isActive = true
        return row
    }

    private func sliderRow(label: String, slider: NSSlider, valueLabel: NSTextField) -> NSStackView {
        let labelView = NSTextField(labelWithString: label)
        labelView.font = .systemFont(ofSize: 13, weight: .medium)
        labelView.widthAnchor.constraint(equalToConstant: 118).isActive = true

        valueLabel.alignment = .right
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        valueLabel.widthAnchor.constraint(equalToConstant: 56).isActive = true

        let row = NSStackView(views: [labelView, slider, valueLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        slider.widthAnchor.constraint(equalToConstant: 150).isActive = true
        return row
    }

    private func applyPreferences() {
        let refreshIndex: Int
        switch preferences.refreshInterval {
        case 5:
            refreshIndex = 0
        case 10:
            refreshIndex = 1
        case 30:
            refreshIndex = 3
        case 60:
            refreshIndex = 4
        default:
            refreshIndex = 2
        }

        refreshPopup.selectItem(at: refreshIndex)
        sortPopup.selectItem(withTitle: preferences.sortMode.title)
        memorySlider.doubleValue = preferences.memoryWarningPercent
        cpuSlider.doubleValue = preferences.cpuWarningPercent
        updateSliderLabels()
    }

    private func saveAndNotify() {
        preferences.save()
        delegate?.settingsWindowController(self, didUpdate: preferences)
    }

    private func updateSliderLabels() {
        memoryValueLabel.stringValue = "\(Int(memorySlider.doubleValue.rounded()))%"
        cpuValueLabel.stringValue = "\(Int(cpuSlider.doubleValue.rounded()))%"
    }

    @objc private func updateRefreshInterval() {
        switch refreshPopup.indexOfSelectedItem {
        case 0:
            preferences.refreshInterval = 5
        case 1:
            preferences.refreshInterval = 10
        case 3:
            preferences.refreshInterval = 30
        case 4:
            preferences.refreshInterval = 60
        default:
            preferences.refreshInterval = 15
        }
        saveAndNotify()
    }

    @objc private func updateSortMode() {
        let selectedTitle = sortPopup.titleOfSelectedItem ?? SortMode.memory.title
        preferences.sortMode = SortMode.allCases.first { $0.title == selectedTitle } ?? .memory
        saveAndNotify()
    }

    @objc private func updateMemoryWarning() {
        preferences.memoryWarningPercent = memorySlider.doubleValue.rounded()
        updateSliderLabels()
        saveAndNotify()
    }

    @objc private func updateCPUWarning() {
        preferences.cpuWarningPercent = cpuSlider.doubleValue.rounded()
        updateSliderLabels()
        saveAndNotify()
    }
}
