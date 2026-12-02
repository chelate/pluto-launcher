import Cocoa
import UniformTypeIdentifiers

// Make the whole swatch open the standard panel, including accessibility presses.
final class SettingsColorWell: NSColorWell {
  private func showPicker() {
    activate(true)
    NSColorPanel.shared.showsAlpha = false
    NSColorPanel.shared.makeKeyAndOrderFront(nil)
  }
  override func mouseDown(with event: NSEvent) { showPicker() }
  override func accessibilityPerformPress() -> Bool { showPicker(); return true }
}

final class AppearanceController: NSWindowController, NSTextFieldDelegate, NSWindowDelegate {
  private var settings: AppearanceSettings
  private let onChange: (AppearanceSettings) -> Void
  private let rows = NSStackView()
  private var numbers: [(NSTextField, NSButton, WritableKeyPath<AppearanceSettings, Int>, Int, ClosedRange<Int>)] = []
  private var fonts: [(NSButton, NSButton, WritableKeyPath<AppearanceSettings, NotebookFont?>)] = []
  private var colors: [(NSColorWell, NSButton, WritableKeyPath<AppearanceSettings, String?>, NSColor)] = []
  private var activeFont: Int?
  private let browser = NSPopUpButton()
  private let layout = NSSegmentedControl(labels: ["Stacked", "Code | Output", "Output | Code"], trackingMode: .selectOne, target: nil, action: nil)
  private let layoutDefault = NSButton(checkboxWithTitle: "Use Pluto default", target: nil, action: nil)

  init(settings: AppearanceSettings, onChange: @escaping (AppearanceSettings) -> Void) {
    self.settings = settings
    self.onChange = onChange
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 650),
      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    window.title = "Settings"
    window.isReleasedWhenClosed = false
    super.init(window: window)
    window.delegate = self
    rows.orientation = .vertical
    rows.alignment = .leading
    rows.spacing = 8
    rows.translatesAutoresizingMaskIntoConstraints = false
    window.contentView!.addSubview(rows)
    NSLayoutConstraint.activate([
      rows.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 24),
      rows.trailingAnchor.constraint(equalTo: window.contentView!.trailingAnchor, constant: -24),
      rows.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 24),
    ])
    browser.target = self
    browser.action = #selector(browserChanged)
    populateBrowsers()
    row("Browser", browser)
    separator()
    number("Width", \.width, initial: 1200, range: 320...6000, tooltip: "320–6000 px; 0 uses the full window width.")
    number("Text size", \.text, initial: 16, range: 8...72)
    number("Code size", \.code, initial: 14, range: 8...72)
    number("Cell spacing", \.spacing, initial: 17, range: 0...200)
    number("Side margins", \.margins, initial: 32, range: 0...300)
    layout.target = self
    layout.action = #selector(layoutChanged)
    layoutDefault.target = self
    layoutDefault.action = #selector(layoutChanged)
    layout.toolTip = "Visible code and output share a row. Folded cells stay folded. Narrow windows use stacked cells."
    row("Layout", layout, layoutDefault)
    separator()
    font("Text font", \.textFont)
    font("Code font", \.codeFont)
    separator()
    color("Page", \.pageColor, initial: .white)
    color("Text", \.textColor, initial: .black)
    color("Code background", \.codeBackground, initial: .white)
    color("Code text", \.codeColor, initial: .black)
    let reset = NSButton(title: "Reset to Defaults", target: self, action: #selector(reset))
    reset.bezelStyle = .rounded
    let footer = NSStackView(views: [NSView(), reset])
    footer.widthAnchor.constraint(equalToConstant: 552).isActive = true
    rows.addArrangedSubview(footer)
    sync()
    window.center()
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

  private func row(_ title: String, _ control: NSView, _ check: NSButton? = nil) {
    let label = NSTextField(labelWithString: title)
    label.widthAnchor.constraint(equalToConstant: 110).isActive = true
    control.widthAnchor.constraint(equalToConstant: 260).isActive = true
    let views: [NSView] = [label, control] + (check.map { [$0 as NSView] } ?? [])
    let row = NSStackView(views: views)
    row.orientation = .horizontal
    row.spacing = 12
    rows.addArrangedSubview(row)
  }
  private func separator() {
    let line = NSBox()
    line.boxType = .separator
    line.widthAnchor.constraint(equalToConstant: 552).isActive = true
    rows.addArrangedSubview(line)
  }
  private func checkbox(_ tag: Int, _ action: Selector) -> NSButton {
    let check = NSButton(checkboxWithTitle: "Use Pluto default", target: self, action: action)
    check.tag = tag
    return check
  }
  private func number(_ title: String, _ key: WritableKeyPath<AppearanceSettings, Int>, initial: Int,
    range: ClosedRange<Int>, tooltip: String? = nil) {
    let field = NSTextField()
    field.tag = numbers.count
    field.delegate = self
    field.alignment = .right
    field.toolTip = tooltip ?? "\(range.lowerBound)–\(range.upperBound) px"
    field.widthAnchor.constraint(equalToConstant: 90).isActive = true
    let unit = NSTextField(labelWithString: "px")
    unit.textColor = .secondaryLabelColor
    let editor = NSStackView(views: [field, unit, NSView()])
    editor.spacing = 6
    let check = checkbox(numbers.count, #selector(numberDefault(_:)))
    numbers.append((field, check, key, initial, range))
    row(title, editor, check)
  }
  private func font(_ title: String, _ key: WritableKeyPath<AppearanceSettings, NotebookFont?>) {
    let button = NSButton(title: "Choose…", target: self, action: #selector(chooseFont(_:)))
    button.bezelStyle = .rounded
    button.tag = fonts.count
    let check = checkbox(fonts.count, #selector(fontDefault(_:)))
    fonts.append((button, check, key))
    row(title, button, check)
  }
  private func color(_ title: String, _ key: WritableKeyPath<AppearanceSettings, String?>, initial: NSColor) {
    let well = SettingsColorWell()
    well.target = self
    well.action = #selector(colorChanged(_:))
    well.tag = colors.count
    well.heightAnchor.constraint(equalToConstant: 24).isActive = true
    well.toolTip = title == "Code text" ? "Base text color; Julia syntax highlighting is preserved." : nil
    let check = checkbox(colors.count, #selector(colorDefault(_:)))
    colors.append((well, check, key, initial))
    row(title, well, check)
  }
  private func sync() {
    for (field, check, key, initial, _) in numbers {
      let value = settings[keyPath: key]
      check.state = value == -1 ? .on : .off
      field.stringValue = String(value == -1 ? initial : value)
      field.isEnabled = value != -1
    }
    for (button, check, key) in fonts {
      let value = settings[keyPath: key]
      button.title = value?.name ?? "Choose…"
      check.state = value == nil ? .on : .off
      // The picker remains available: selecting a font turns off the default.
    }
    for (well, check, key, initial) in colors {
      well.color = Self.decodeColor(settings[keyPath: key]) ?? initial
      check.state = settings[keyPath: key] == nil ? .on : .off
    }
    layoutDefault.state = settings.columns == nil ? .on : .off
    layout.selectedSegment = settings.columns ?? 0
    layout.isEnabled = settings.columns != nil
  }
  private func publish() { onChange(settings) }
  func controlTextDidEndEditing(_ notification: Notification) {
    guard let field = notification.object as? NSTextField else { return }
    let (_, _, key, initial, range) = numbers[field.tag]
    guard let value = Int(field.stringValue), range.contains(value) || (key == \.width && value == 0) else {
      NSSound.beep()
      field.stringValue = String(settings[keyPath: key] == -1 ? initial : settings[keyPath: key])
      return
    }
    settings[keyPath: key] = value
    publish()
  }
  @objc private func numberDefault(_ sender: NSButton) {
    let (field, _, key, initial, range) = numbers[sender.tag]
    let value = Int(field.stringValue) ?? initial
    settings[keyPath: key] = sender.state == .on ? -1 :
      (range.contains(value) || (key == \.width && value == 0) ? value : initial)
    field.isEnabled = sender.state == .off
    publish()
  }
  @objc private func chooseFont(_ sender: NSButton) {
    activeFont = sender.tag
    let key = fonts[sender.tag].2
    let size = sender.tag == 0 ? settings.text : settings.code
    let selected = settings[keyPath: key].flatMap { NSFont(name: $0.name, size: CGFloat(size > 0 ? size : 14)) }
      ?? (sender.tag == 0 ? NSFont.systemFont(ofSize: 16) : NSFont.monospacedSystemFont(ofSize: 14, weight: .regular))
    let manager = NSFontManager.shared
    manager.target = self
    manager.action = #selector(fontChanged(_:))
    manager.setSelectedFont(selected, isMultiple: false)
    manager.orderFrontFontPanel(self)
  }
  @objc private func fontChanged(_ sender: NSFontManager) {
    guard let index = activeFont else { return }
    let selected = sender.convert(sender.selectedFont ?? NSFont.systemFont(ofSize: 14))
    settings[keyPath: fonts[index].2] = NotebookFont(selected)
    let size = min(72, max(8, Int(selected.pointSize.rounded())))
    if index == 0 { settings.text = size } else { settings.code = size }
    sync()
    publish()
  }
  @objc private func fontDefault(_ sender: NSButton) {
    if sender.state == .on {
      if activeFont == sender.tag { activeFont = nil; NSFontManager.shared.fontPanel(false)?.orderOut(nil) }
      settings[keyPath: fonts[sender.tag].2] = nil
      sync(); publish()
    } else {
      chooseFont(fonts[sender.tag].0)
      sender.state = settings[keyPath: fonts[sender.tag].2] == nil ? .on : .off
    }
  }
  @objc private func colorChanged(_ sender: NSColorWell) {
    guard let rgb = sender.color.usingColorSpace(.sRGB) else { return }
    settings[keyPath: colors[sender.tag].2] = String(format: "#%02X%02X%02X",
      Int((rgb.redComponent * 255).rounded()), Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
    colors[sender.tag].1.state = .off
    publish()
  }
  @objc private func colorDefault(_ sender: NSButton) {
    let (well, _, key, _) = colors[sender.tag]
    if sender.state == .on {
      well.deactivate()
      settings[keyPath: key] = nil
      publish()
    } else { colorChanged(well) }
  }
  private static func decodeColor(_ value: String?) -> NSColor? {
    guard let value = AppearanceSettings.validColor(value), let hex = Int(value.dropFirst(), radix: 16) else { return nil }
    return NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
  @objc private func layoutChanged() {
    settings.columns = layoutDefault.state == .on ? nil : layout.selectedSegment
    layout.isEnabled = layoutDefault.state == .off
    publish()
  }
  private func populateBrowsers() {
    browser.removeAllItems()
    browser.addItem(withTitle: "System default")
    var apps = NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)
    if let path = settings.browserPath, !apps.contains(where: { $0.path == path }) { apps.append(URL(fileURLWithPath: path)) }
    for app in apps.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
      browser.addItem(withTitle: app.deletingPathExtension().lastPathComponent)
      browser.lastItem?.representedObject = app.path
    }
    browser.menu?.addItem(.separator())
    browser.addItem(withTitle: "Choose Browser…")
    browser.lastItem?.tag = -1
    if let path = settings.browserPath, let item = browser.itemArray.first(where: { $0.representedObject as? String == path }) {
      browser.select(item)
    } else { browser.selectItem(at: 0) }
  }
  @objc private func browserChanged() {
    if browser.selectedItem?.tag == -1 {
      let panel = NSOpenPanel()
      panel.title = "Choose a browser application"
      panel.allowedContentTypes = [.applicationBundle]
      panel.directoryURL = URL(fileURLWithPath: "/Applications")
      if panel.runModal() == .OK, let url = panel.url { settings.browserPath = url.path }
      populateBrowsers()
    } else { settings.browserPath = browser.selectedItem?.representedObject as? String }
    publish()
  }
  func windowWillClose(_ notification: Notification) {
    activeFont = nil
    NSFontManager.shared.fontPanel(false)?.orderOut(nil)
    for (well, _, _, _) in colors { well.deactivate() }
  }
  @objc private func reset() {
    window?.makeFirstResponder(nil)
    activeFont = nil
    NSFontManager.shared.fontPanel(false)?.orderOut(nil)
    for (well, _, _, _) in colors { well.deactivate() }
    settings = AppearanceSettings()
    sync()
    populateBrowsers()
    publish()
  }
}
