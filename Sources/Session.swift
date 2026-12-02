import Cocoa

// Julia runs as a child process. Closing stdin tells it to shut down its workers.
extension Launcher {
  func send(_ command: String, _ value: String = "") {
    guard baseURL != nil, let commands = input else {
      pending.append((command, value))
      if process == nil { start() }
      return
    }
    let data = Data((command + "\t" + Data(value.utf8).base64EncodedString() + "\n").utf8)
    do { try commands.fileHandleForWriting.write(contentsOf: data) } catch {
      alert("Could not contact Pluto", error.localizedDescription)
    }
  }
  func launch(_ installation: JuliaInstallation) {
    guard let script = Bundle.main.path(forResource: "bootstrap", ofType: "jl") else {
      pending.removeAll()
      alert("Cannot start Pluto", "The bundled setup script is missing. Rebuild the app.")
      return
    }
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[
      0
    ]
    .appendingPathComponent("Pluto Launcher")
    updateSessionStatus("Preparing Pluto…")
    buffer.removeAll()
    log.removeAll()
    let p = Process()
    let pipe = Pipe()
    let commands = Pipe()
    p.executableURL = installation.executable
    p.arguments = ["--startup-file=no", "--history-file=no", script, support.path]
    p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
    var env = ProcessInfo.processInfo.environment
    env["JULIA_NUM_THREADS"] = "auto"
    env["JULIA_PROJECT"] = "@stdlib"
    env["JULIA_LOAD_PATH"] = "@:@stdlib"
    env["PLUTO_LAUNCHER_CSS"] = appearance.css
    p.environment = env
    p.standardInput = commands
    p.standardOutput = pipe
    p.standardError = pipe
    process = p
    input = commands
    output = pipe
    pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let chunk = handle.availableData
      if chunk.isEmpty {
        handle.readabilityHandler = nil
        return
      }
      DispatchQueue.main.async { self?.receive(chunk) }
    }
    p.terminationHandler = { [weak self] _ in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.process = nil
        self.baseURL = nil
        self.pending.removeAll()
        self.notebooks = []
        self.usageReadings.removeAll()
        self.cpuBaselines.removeAll()
        self.updateSessionStatus("Pluto stopped")
        if self.quitting {
          NSApp.reply(toApplicationShouldTerminate: true)
        } else {
          self.alert("Pluto stopped", String(decoding: self.log.suffix(3000), as: UTF8.self))
        }
      }
    }
    do { try p.run() } catch {
      process = nil
      pending.removeAll()
      alert("Could not start Julia", error.localizedDescription)
    }
    render()
  }
  func receive(_ chunk: Data) {
    buffer.append(chunk)
    while let end = buffer.firstIndex(of: 10) {
      let data = buffer.prefix(upTo: end)
      buffer.removeSubrange(...end)
      let line = String(decoding: data, as: UTF8.self)
      let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      let tag = String(parts[0])
      let payload = parts.count == 2 ? String(parts[1]) : ""
      switch tag {
      case "PLUTO_SETUP":
        if let data = Data(base64Encoded: payload) {
          updateSessionStatus(String(decoding: data, as: UTF8.self))
        }
      case "PLUTO_READY":
        guard let url = URL(string: payload) else { continue }
        baseURL = url
        send("appearance", appearance.css)
        updateSessionStatus("No notebooks")
        let commands = pending
        pending.removeAll()
        for (command, value) in commands { send(command, value) }
      case "PLUTO_OPEN":
        if let url = URL(string: payload) { openNotebookURL(url) }
      case "PLUTO_STATE":
        guard let decoded = Data(base64Encoded: payload) else { continue }
        notebooks = String(decoding: decoded, as: UTF8.self).split(separator: "\n").compactMap {
          row in
          let fields = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
          guard fields.count == 5, let path = Data(base64Encoded: fields[1]),
            let link = Data(base64Encoded: fields[2])
          else { return nil }
          return Notebook(
            id: fields[0], path: String(decoding: path, as: UTF8.self),
            link: String(decoding: link, as: UTF8.self), state: fields[3], pid: Int32(fields[4]))
        }
        usageReadings = usageReadings.filter { id, reading in
          notebooks.contains { $0.id == id && $0.pid == reading.pid }
        }
        cpuBaselines = cpuBaselines.filter { id, sample in
          notebooks.contains { $0.id == id && $0.pid == sample.pid }
        }
        render()
      case "PLUTO_ERROR":
        if let decoded = Data(base64Encoded: payload) {
          alert("Pluto action failed", String(decoding: decoded, as: UTF8.self))
        }
      default:
        log.append(data)
        log.append(10)
      }
    }
    if log.count > 100000 { log = Data(log.suffix(50000)) }
  }
}
