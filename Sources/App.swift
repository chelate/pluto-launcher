import Cocoa

struct Notebook: Equatable {
  let id: String, path: String, link: String, state: String
  let pid: Int32?
}
final class Launcher: NSObject, NSApplicationDelegate, NSToolbarDelegate, NSWindowDelegate {
  var appearance = AppearanceSettings.load()
  var appearanceController: AppearanceController?
  var process: Process?
  var input: Pipe?
  var output: Pipe?
  var buffer = Data()
  var log = Data()
  var baseURL: URL?
  var pending: [(String, String)] = []
  var isStarting = false
  var isInstallingJulia = false
  var sessionStatus = "No notebooks"
  var quitting = false
  var status: NSStatusItem?
  var window: NSWindow!
  var list = FlippedStackView()
  var notebooks: [Notebook] = []
  var lastRows: [Notebook]?
  var cpuBaselines: [String: ProcessSample] = [:]
  var usageReadings: [String: UsageReading] = [:]
  var usageLabels: [String: NSTextField] = [:]
  lazy var usagePoller = UsagePoller { [weak self] in self?.sampleUsage() }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Set the Dock image through AppKit; no Finder metadata or cache resets.
    if let path = Bundle.main.path(forResource: "Pluto", ofType: "icns"),
      let icon = NSImage(contentsOfFile: path)
    {
      NSApp.applicationIconImage = icon
    }
    let menu = NSMenu()
    menu.addItem(withTitle: "Show Sessions", action: #selector(showWindow), keyEquivalent: "0")
      .target = self
    menu.addItem(withTitle: "Open Notebook…", action: #selector(chooseNotebook), keyEquivalent: "o")
      .target = self
    menu.addItem(withTitle: "New Notebook", action: #selector(newNotebook), keyEquivalent: "n")
      .target = self
    menu.addItem(withTitle: "Settings…", action: #selector(showAppearance), keyEquivalent: ",")
      .target = self
    menu.addItem(withTitle: "Choose Julia…", action: #selector(chooseJulia), keyEquivalent: "")
      .target = self
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Quit Pluto Launcher", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let main = NSMenu()
    let item = NSMenuItem()
    item.submenu = menu
    main.addItem(item)
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(
      withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    let editItem = NSMenuItem()
    editItem.submenu = edit
    main.addItem(editItem)
    NSApp.mainMenu = main
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    status?.button?.title = "◉ Pluto"
    status?.menu = menu.copy() as? NSMenu
    buildWindow()
    showWindow()
    if process == nil { start() }
  }
  @objc func showWindow() {
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    updateUsagePolling()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showWindow()
    return false
  }
  func application(_ sender: NSApplication, openFiles filenames: [String]) {
    showWindow()
    for path in filenames {
      do {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        guard
          String(decoding: handle.readData(ofLength: 256), as: UTF8.self).hasPrefix(
            "### A Pluto.jl notebook ###")
        else {
          alert("Not a Pluto notebook", "\(path)\n\nOpen ordinary Julia scripts in your editor.")
          continue
        }
        send("open", path)
      } catch { alert("Cannot read notebook", error.localizedDescription) }
    }
    sender.reply(toOpenOrPrint: .success)
  }
  @objc func newNotebook() {
    showWindow()
    send("new")
  }
  @objc func chooseNotebook() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    if panel.runModal() == .OK { application(NSApp, openFiles: panel.urls.map(\.path)) }
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    quitting = true
    usagePoller.setActive(false)
    // Let Juliaup finish writing its installation before quitting.
    if isInstallingJulia {
      updateSessionStatus("Finishing Julia installation before quitting…")
      return .terminateLater
    }
    guard let p = process, p.isRunning else { return .terminateNow }
    try? input?.fileHandleForWriting.close()
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { if p.isRunning { p.interrupt() } }
    return .terminateLater
  }
  func alert(_ title: String, _ detail: String) {
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    alert.runModal()
  }
}
