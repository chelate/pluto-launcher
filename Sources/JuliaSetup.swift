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
      "Install Julia using Juliaup, the official Julia installer. Then Pluto will be set up and your notebook will open automatically. Internet access and several minutes are needed."
    prompt.addButton(withTitle: "Install Julia")
    prompt.addButton(withTitle: "Choose Julia…")
    prompt.addButton(withTitle: "Cancel")
    switch prompt.runModal() {
    case .alertFirstButtonReturn: installJulia()
    case .alertSecondButtonReturn: chooseJulia()
    default: pending.removeAll()
    }
  }

  func installJulia() {
    guard !isStarting, process == nil else { return }
    isStarting = true
    isInstallingJulia = true
    updateSessionStatus("Installing Julia via Juliaup…")
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result { try JuliaInstaller.install() }
      DispatchQueue.main.async {
        guard let self else { return }
        self.isStarting = false
        self.isInstallingJulia = false
        if self.quitting {
          NSApp.reply(toApplicationShouldTerminate: true)
          return
        }
        switch result {
        case .success(let installation):
          UserDefaults.standard.set(installation.executable.path, forKey: JuliaRuntime.preferenceKey)
          self.launch(installation)
        case .failure(let error):
          self.updateSessionStatus("Julia setup failed")
          self.alert("Could not install Julia",
            "Check your internet connection and available disk space, then try again.\n\n" + error.localizedDescription)
          self.promptForJulia()
        }
      }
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
