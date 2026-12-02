import CoreServices
import Foundation

let app = URL(fileURLWithPath: "/Applications/Pluto Launcher.app")
let registered = LSRegisterURL(app as CFURL, true)
guard registered == noErr else { fatalError("Registration failed: \(registered)") }
var types = ["org.julialang.source"]
if let existing = UTTypeCreatePreferredIdentifierForTag(
  kUTTagClassFilenameExtension, "jl" as CFString, nil)?.takeRetainedValue()
{
  types.append(existing as String)
}
for type in Set(types) {
  let result = LSSetDefaultRoleHandlerForContentType(
    type as CFString, .all, "io.github.chelate.pluto-launcher" as CFString)
  print("\(type): status \(result)")
  guard result == noErr else { exit(1) }
}
if let actual = LSCopyDefaultRoleHandlerForContentType(types.last! as CFString, .all)?
  .takeRetainedValue()
{
  print("Default handler: \(actual)")
}
