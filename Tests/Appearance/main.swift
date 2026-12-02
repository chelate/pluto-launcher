import Cocoa

let old = Data(#"{"width":1200,"text":18,"code":-1,"spacing":28,"margins":32}"#.utf8)
var value = try JSONDecoder().decode(AppearanceSettings.self, from: old)
assert(value.width == 1200 && value.textFont == nil && value.browserPath == nil)
assert(value.css.contains("1200px") && value.css.contains("18px"))
assert(AppearanceSettings().css.isEmpty)
value.width = 0
assert(value.css.contains("max-width: 100%"))
value.width = 999999
assert(!value.css.contains("max-width:"))
value.pageColor = "red;}body{display:none}"
assert(!value.css.contains("display:none"))
value.pageColor = "#A1B2C3"
assert(value.css.contains("#A1B2C3"))
value.columns = 1
assert(value.css.contains("pluto-input {grid-column: 1"))
assert(value.css.contains("pluto-output {grid-column: 2"))
value.columns = 2
assert(value.css.contains("pluto-input {grid-column: 2"))
value.codeFont = NotebookFont(NSFont.monospacedSystemFont(ofSize: 14, weight: .regular))
let css = value.css
value.browserPath = "/Applications/Firefox.app"
assert(value.css == css, "Browser choice must not alter notebook style")
let encoded = try JSONEncoder().encode(value)
let decoded = try JSONDecoder().decode(AppearanceSettings.self, from: encoded)
assert(decoded == value)
print("PASS: preference migration, numeric bounds, full width, color validation, layout direction, font/browser persistence and default reset")
