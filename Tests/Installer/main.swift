import Foundation

let manager = FileManager.default
let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try manager.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? manager.removeItem(at: root) }
let fakeJulia = root.appendingPathComponent("julia")
try "#!/bin/sh\nprintf 'PLUTO_JULIA=1.11.6'\n".write(to: fakeJulia, atomically: true, encoding: .utf8)
try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeJulia.path)
var calls: [(String, [String])] = []
var scratch: URL?
func execute(_ path: String, _ args: [String], _ directory: URL) throws -> String {
  calls.append((path, args)); scratch = directory
  return args.first == "+release" ? "PLUTO_EXECUTABLE=" + fakeJulia.path : ""
}
let installed = try JuliaInstaller.install(juliaup: nil, execute: execute)
assert(installed.version == "1.11.6")
assert(calls.count == 4 && calls[0].0 == "/usr/bin/curl" && calls[1].0 == "/bin/sh")
assert(calls[1].1.contains("--add-to-path=no"))
assert(!manager.fileExists(atPath: scratch!.path))
calls.removeAll()
_ = try JuliaInstaller.install(juliaup: root.appendingPathComponent("juliaup"), execute: execute)
assert(calls.count == 2 && calls[0].1 == ["add", "release"])
assert(!calls.contains { $0.1.contains("default") })
var attempts = 0
let expected = NSError(domain: "test", code: 7)
do {
  _ = try JuliaInstaller.install(juliaup: nil) { _, _, directory in
    attempts += 1; scratch = directory; throw expected
  }
  fatalError("Download failures must propagate")
} catch { assert((error as NSError).code == 7) }
assert(attempts == 1 && !manager.fileExists(atPath: scratch!.path))
let output = try JuliaInstaller.run("/bin/sh", ["-c", "printf stdout; printf stderr >&2"], in: root)
assert(output.contains("stdout") && output.contains("stderr"))
do {
  _ = try JuliaInstaller.run("/bin/sh", ["-c", "printf 'download failed' >&2; exit 1"], in: root)
  fatalError("Process failures must propagate")
} catch { assert(error.localizedDescription.contains("download failed")) }
print("PASS: fresh install, existing Juliaup, unchanged default, failure propagation, cleanup, process output")
