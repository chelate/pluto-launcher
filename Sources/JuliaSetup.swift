import Cocoa

extension Launcher {
  func updateSessionStatus(_ text: String) {
    sessionStatus = text
    lastRows = nil
    render()
  }

  func start() {
    guard !isStarting, process == nil else { return }
    isStarting = true
    updateSessionStatus("Finding Julia…")
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let installation = JuliaRuntime.find()
      DispatchQueue.main.async {
        guard let self, !self.quitting else { return }
        self.isStarting = false
        if let installation {
          self.launch(installation)
        } else {
          self.updateSessionStatus("Julia required")
          self.promptForJulia()
        }
      }
    }
  }

  func promptForJulia() {
    let prompt = NSAlert()
    prompt.messageText = "Julia 1.10 or newer is required"
    prompt.informativeText =
      "Install Julia, or select an existing Julia app or executable. Pluto will be set up automatically on first launch."
    prompt.addButton(withTitle: "Choose Julia…")
    prompt.addButton(withTitle: "Download Julia")
    prompt.addButton(withTitle: "Cancel")
    switch prompt.runModal() {
    case .alertFirstButtonReturn: chooseJulia()
    case .alertSecondButtonReturn:
      pending.removeAll()
      NSWorkspace.shared.open(URL(string: "https://julialang.org/downloads/")!)
    default: pending.removeAll()
    }
  }

  @objc func chooseJulia() {
    guard !isStarting else { return }
    let alreadyRunning = process != nil
    let panel = NSOpenPanel()
    panel.title = "Choose Julia"
    panel.message = "Select a Julia application or the julia executable."
    panel.canChooseDirectories = false
    panel.treatsFilePackagesAsDirectories = false
    panel.showsHiddenFiles = true
    guard panel.runModal() == .OK, let selected = panel.url else { return }
    let executable =
      selected.pathExtension == "app"
      ? selected.appendingPathComponent("Contents/Resources/julia/bin/julia") : selected
    isStarting = true
    if !alreadyRunning { updateSessionStatus("Checking Julia…") }
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let installation = JuliaRuntime.inspect(executable)
      DispatchQueue.main.async {
        guard let self, !self.quitting else { return }
        self.isStarting = false
        if let installation {
          UserDefaults.standard.set(executable.path, forKey: JuliaRuntime.preferenceKey)
          if self.process == nil {
            self.launch(installation)
          } else {
            self.alert(
              "Julia selection saved",
              "This installation will be used the next time you open Pluto Launcher.")
          }
        } else {
          if self.process == nil { self.updateSessionStatus("Julia required") }
          self.alert(
            "Cannot use this Julia installation",
            "Choose a working Julia 1.10 or newer executable for this Mac.")
        }
      }
    }
  }
}
