import Foundation

// Runs on a background queue. Capture output in a file so installer progress
// cannot fill a pipe and stall a download.
enum JuliaInstaller {
  static func install(
    juliaup existing: URL? = findJuliaup(),
    execute: (String, [String], URL) throws -> String = run
  ) throws -> JuliaInstallation {
    let manager = FileManager.default
    let temporary = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try manager.createDirectory(at: temporary, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: temporary) }
    let home = manager.homeDirectoryForCurrentUser
    if existing == nil {
      let script = temporary.appendingPathComponent("install.sh")
      _ = try execute("/usr/bin/curl", ["--fail", "--silent", "--show-error", "--location",
        "--proto", "=https", "--proto-redir", "=https", "--connect-timeout", "30",
        "--max-time", "120", "--output", script.path, "https://install.julialang.org"], temporary)
      _ = try execute("/bin/sh", [script.path, "--yes", "--default-channel", "release",
        "--add-to-path=no", "--background-selfupdate=0"], temporary)
    }
    let juliaup = existing ?? home.appendingPathComponent(".juliaup/bin/juliaup")
    _ = try execute(juliaup.path, ["add", "release"], temporary)
    // Resolve the release executable without changing an existing Juliaup default.
    let launcher = juliaup.deletingLastPathComponent().appendingPathComponent("julia")
    let result = try execute(launcher.path, ["+release", "--startup-file=no", "--history-file=no",
      "-e", "print(\"PLUTO_EXECUTABLE=\", joinpath(Sys.BINDIR, Base.julia_exename()))"], temporary)
    guard let marker = result.range(of: "PLUTO_EXECUTABLE="),
      let installation = JuliaRuntime.inspect(URL(fileURLWithPath:
        String(result[marker.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)))
    else { throw failure("Julia was installed but could not be started. Choose Julia… or try again.") }
    return installation
  }

  static func findJuliaup() -> URL? {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let paths = [home.appendingPathComponent(".juliaup/bin/juliaup"),
      URL(fileURLWithPath: "/opt/homebrew/bin/juliaup"),
      URL(fileURLWithPath: "/usr/local/bin/juliaup")]
    return paths.first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }

  static func run(_ executable: String, _ arguments: [String], in directory: URL) throws -> String {
    let log = directory.appendingPathComponent(UUID().uuidString)
    FileManager.default.createFile(atPath: log.path, contents: nil)
    let output = try FileHandle(forWritingTo: log)
    defer { try? output.close() }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = output
    try process.run()
    process.waitUntilExit()
    let text = String(decoding: try Data(contentsOf: log), as: UTF8.self)
    guard process.terminationStatus == 0 else {
      throw failure(String(text.suffix(3000)))
    }
    return text
  }

  private static func failure(_ detail: String) -> NSError {
    NSError(domain: "JuliaInstaller", code: 1, userInfo: [NSLocalizedDescriptionKey: detail])
  }
}
