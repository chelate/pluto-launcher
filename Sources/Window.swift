import Cocoa

final class FlippedStackView: NSStackView { override var isFlipped: Bool { true } }
final class FlippedClipView: NSClipView { override var isFlipped: Bool { true } }

final class ActionButton: NSButton {
  var perform: (() -> Void)?
  convenience init(
    _ title: String, symbol: String? = nil, color: NSColor? = nil, action: @escaping () -> Void
  ) {
    self.init(frame: .zero)
    self.title = title
    self.perform = action
    self.target = self
    self.action = #selector(fire)
    bezelStyle = .rounded
    if let symbol = symbol {
      image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
      imagePosition = .imageLeading
    }
    if let color = color {
      contentTintColor = color
      if let icon = image?.withSymbolConfiguration(
        NSImage.SymbolConfiguration(paletteColors: [color]))
      {
        icon.isTemplate = false
        image = icon
      }
    }
  }
  @objc func fire() { perform?() }
}
extension Launcher {
  func label(_ text: String, size: CGFloat = 12, color: NSColor = .labelColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: size)
    field.textColor = color
    field.isSelectable = true
    field.lineBreakMode = .byTruncatingMiddle
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return field
  }
  func buildWindow() {
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 740, height: 390),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.delegate = self
    window.title = "Pluto"
    window.minSize = NSSize(width: 600, height: 240)
    window.titlebarAppearsTransparent = false
    window.toolbarStyle = .unified
    window.isReleasedWhenClosed = false
    let toolbar = NSToolbar(identifier: "SessionsToolbar")
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = false
    window.toolbar = toolbar
    window.center()
    let root = NSView()
    window.contentView = root
    let scroll = NSScrollView()
    scroll.contentView = FlippedClipView()
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    list.orientation = .vertical
    list.alignment = .leading
    list.spacing = 10
    list.translatesAutoresizingMaskIntoConstraints = false
    scroll.documentView = list
    scroll.translatesAutoresizingMaskIntoConstraints = false
    root.addSubview(scroll)
    NSLayoutConstraint.activate([
      scroll.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
      scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
      scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),
      scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
      list.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
      list.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
      list.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
      list.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
    ])
    render()
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.flexibleSpace, NSToolbarItem.Identifier("open"), NSToolbarItem.Identifier("new")]
  }
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarAllowedItemIdentifiers(toolbar)
  }
  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    guard id.rawValue == "open" || id.rawValue == "new" else { return nil }
    let item = NSToolbarItem(itemIdentifier: id)
    let isNew = id.rawValue == "new"
    item.label = isNew ? "New Notebook" : "Open Notebook"
    item.toolTip = isNew ? "New Notebook (⌘N)" : "Open Notebook (⌘O)"
    item.image = NSImage(
      systemSymbolName: isNew ? "plus" : "folder", accessibilityDescription: item.label)
    item.target = self
    item.action = isNew ? #selector(newNotebook) : #selector(chooseNotebook)
    if isNew,
      let icon = item.image?.withSymbolConfiguration(
        NSImage.SymbolConfiguration(paletteColors: [.systemGreen]))
    {
      icon.isTemplate = false
      item.image = icon
    }
    return item
  }
  func render() {
    guard window != nil else { return }
    guard lastRows != notebooks else { return }
    lastRows = notebooks
    usageLabels.removeAll()
    list.arrangedSubviews.forEach {
      list.removeArrangedSubview($0)
      $0.removeFromSuperview()
    }
    if notebooks.isEmpty {
      let empty = label(sessionStatus, size: 13, color: .secondaryLabelColor)
      list.addArrangedSubview(empty)
      return
    }
    for nb in notebooks {
      let card = NSView()
      card.wantsLayer = true
      card.layer?.cornerRadius = 9
      card.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
      let name = label(URL(fileURLWithPath: nb.path).lastPathComponent, size: 14)
      name.font = .boldSystemFont(ofSize: 14)
      let state = label(
        nb.state,
        color: nb.state.contains("error")
          ? .systemOrange : nb.state.hasPrefix("Running") ? .systemGreen : .secondaryLabelColor)
      state.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
      state.setContentCompressionResistancePriority(.required, for: .horizontal)
      let memory = label("", color: .secondaryLabelColor)
      memory.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
      memory.toolTip =
        "RAM: resident memory (RSS). CPU: all worker threads; 100% = one full core. Updates every 5 seconds while visible."
      memory.setContentCompressionResistancePriority(.required, for: .horizontal)
      usageLabels[nb.id] = memory
      let top = NSStackView(views: [name, NSView(), state, memory])
      top.spacing = 5
      let path = label(nb.path)
      path.toolTip = nb.path
      let link = label(nb.link, size: 11, color: .linkColor)
      link.toolTip = nb.link
      let visit = ActionButton("Open", symbol: "arrow.up.right.square") {
        if let url = URL(string: nb.link) { self.openNotebookURL(url) }
      }
      let copy = ActionButton("Copy Link", symbol: "doc.on.doc") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(nb.link, forType: .string)
      }
      let interrupt = ActionButton("Interrupt", symbol: "pause.circle", color: .systemOrange) {
        [weak self] in self?.send("interrupt", nb.id)
      }
      interrupt.toolTip =
        "Ask Pluto to interrupt computation. Some Julia workloads may require restarting the notebook afterward."
      let stop = ActionButton("Stop", symbol: "stop.fill", color: .systemRed) { [weak self] in
        self?.send("stop", nb.id)
      }
      stop.toolTip =
        "Stop this notebook and release its Julia process and memory; the notebook file is kept"
      let busy = nb.state == "Stopping…" || nb.state == "Interrupting…"
      interrupt.isEnabled = !busy
      stop.isEnabled = nb.state != "Stopping…"
      let controls = NSStackView(views: [visit, copy, NSView(), interrupt, stop])
      controls.spacing = 7
      let contents = NSStackView(views: [top, path, link, controls])
      contents.orientation = .vertical
      contents.alignment = .leading
      contents.spacing = 7
      card.addSubview(contents)
      contents.translatesAutoresizingMaskIntoConstraints = false
      list.addArrangedSubview(card)
      card.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        card.widthAnchor.constraint(equalTo: list.widthAnchor),
        contents.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
        contents.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
        contents.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
        contents.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
      ])
      for row in [top, path, link, controls] {
        row.widthAnchor.constraint(equalTo: contents.widthAnchor).isActive = true
      }
    }
    updateUsageLabels()
  }
}
