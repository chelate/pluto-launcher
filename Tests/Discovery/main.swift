import Foundation

let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) }
func executable(_ relative: String, body: String = "printf 'PLUTO_JULIA=1.11.6'") throws -> URL {
  let path = root.appendingPathComponent(relative)
  try FileManager.default.createDirectory(
    at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
  try ("#!/bin/sh\n" + body + "\n").write(to: path, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path.path)
  return path
}
let shim = try executable(".juliaup/bin/julia")
let bundled = try executable("Applications/Julia-1.11.app/Contents/Resources/julia/bin/julia")
let custom = try executable("custom folder/julia")
let paths = JuliaRuntime.candidates(
  home: root, applications: [root.appendingPathComponent("Applications")],
  path: custom.deletingLastPathComponent().path, preferred: custom.path)
assert(paths.first == custom)
let canonicalPaths = paths.map { $0.resolvingSymlinksInPath().path }
assert(canonicalPaths.contains(shim.resolvingSymlinksInPath().path))
assert(canonicalPaths.contains(bundled.resolvingSymlinksInPath().path))
assert(paths.filter { $0 == custom }.count == 1)
assert(JuliaRuntime.inspect(custom)?.version == "1.11.6")
let wrong = try executable("old/julia", body: "exit 2")
assert(JuliaRuntime.inspect(wrong) == nil)
let stuck = try executable("stuck/julia", body: "exec sleep 10")
let start = Date()
assert(JuliaRuntime.inspect(stuck, timeout: 0.1) == nil)
assert(Date().timeIntervalSince(start) < 2)
assert(JuliaRuntime.inspect(root.appendingPathComponent("missing")) == nil)
print(
  "PASS: Juliaup, application bundles, custom paths, preference priority, duplicates, failed executable, timeout, missing Julia"
)
