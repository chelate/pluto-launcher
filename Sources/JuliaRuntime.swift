import Cocoa

struct JuliaInstallation {
  let executable: URL
  let version: String
}

enum JuliaRuntime {
  static let preferenceKey = "JuliaExecutable"

  // Finder-launched apps don't inherit an interactive shell's PATH.
  static func candidates(
    home: URL = FileManager.default.homeDirectoryForCurrentUser,
    applications: [URL]? = nil, path: String = ProcessInfo.processInfo.environment["PATH"] ?? "",
    preferred: String? = UserDefaults.standard.string(forKey: preferenceKey)
  ) -> [URL] {
    var paths = [String]()
    if let preferred { paths.append(preferred) }
    paths += [
      home.appendingPathComponent(".juliaup/bin/julia").path,
      "/opt/homebrew/bin/julia", "/usr/local/bin/julia",
    ]
    paths += path.split(separator: ":").filter { $0.hasPrefix("/") }.map { String($0) + "/julia" }
    for folder in applications ?? [
      URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications"),
    ] {
      let apps =
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
        ?? []
      for app in apps.sorted(by: {
        $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending
      })
      where app.lastPathComponent.lowercased().hasPrefix("julia") && app.pathExtension == "app" {
        paths.append(app.appendingPathComponent("Contents/Resources/julia/bin/julia").path)
      }
    }
    var seen = Set<String>()
    return paths.filter {
      seen.insert($0).inserted && FileManager.default.isExecutableFile(atPath: $0)
    }
    .map { URL(fileURLWithPath: $0) }
  }

  static func inspect(_ executable: URL, timeout: TimeInterval = 15) -> JuliaInstallation? {
    let process = Process()
    let output = Pipe()
    process.executableURL = executable
    process.arguments = [
      "--startup-file=no", "--history-file=no", "-e",
      "VERSION >= v\"1.10\" && VERSION < v\"2\" || exit(2); print(\"PLUTO_JULIA=\", VERSION)",
    ]
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    var environment = ProcessInfo.processInfo.environment
    environment["JULIA_PROJECT"] = "@stdlib"
    environment["JULIA_LOAD_PATH"] = "@stdlib"
    process.environment = environment
    do { try process.run() } catch { return nil }
    let deadline = Date().addingTimeInterval(timeout)
    while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    if process.isRunning {
      process.terminate()
      // A broken executable must not hold up discovery indefinitely.
      Thread.sleep(forTimeInterval: 0.1)
      if process.isRunning { kill(process.processIdentifier, SIGKILL) }
      process.waitUntilExit()
      return nil
    }
    guard process.terminationStatus == 0 else { return nil }
    let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    guard let marker = text.range(of: "PLUTO_JULIA=") else { return nil }
    return JuliaInstallation(
      executable: executable,
      version: String(text[marker.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines))
  }

  static func find() -> JuliaInstallation? {
    for candidate in candidates() {
      if let installation = inspect(candidate) { return installation }
    }
    return nil
  }
}
