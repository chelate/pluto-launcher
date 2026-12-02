import Cocoa

struct NotebookFont: Codable, Equatable {
  var name: String
  var family: String
  var bold: Bool
  var italic: Bool
  init(_ font: NSFont) {
    name = font.fontName
    family = font.familyName ?? font.fontName
    bold = font.fontDescriptor.symbolicTraits.contains(.bold)
    italic = font.fontDescriptor.symbolicTraits.contains(.italic)
  }
  var css: String {
    // Quote family names as CSS strings, including fonts installed by the user.
    let escaped = family.replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
      .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
    return "font-family: \"\(escaped)\" !important; font-weight: \(bold ? 700 : 400) !important; font-style: \(italic ? "italic" : "normal") !important;"
  }
}

struct AppearanceSettings: Codable, Equatable {
  var width = -1
  var text = -1
  var code = -1
  var spacing = -1
  var margins = -1
  // Optional fields preserve preferences saved by earlier launcher versions.
  var textFont: NotebookFont?
  var codeFont: NotebookFont?
  var pageColor: String?
  var textColor: String?
  var codeBackground: String?
  var codeColor: String?
  var columns: Int? // nil: Pluto default; 0: stacked; 1: code left; 2: output left
  var browserPath: String?
  static let key = "notebookAppearance"
  static func load() -> Self {
    guard let data = UserDefaults.standard.data(forKey: key),
      let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
    return value
  }
  static func validColor(_ value: String?) -> String? {
    guard let value = value, value.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil else { return nil }
    return value
  }
  var css: String {
    var rules: [String] = []
    if width == 0 || (320...6000).contains(width) {
      let size = width == 0 ? "100%" : "\(width)px"
      rules.append("pluto-editor > main {max-width: \(size) !important; margin-inline: auto !important;}")
    }
    if (8...72).contains(text) {
      rules.append("pluto-editor pluto-output {font-size: \(text)px !important;}")
      for (index, scale) in [2.2, 1.8, 1.6, 1.4, 1.2, 1.0].enumerated() {
        rules.append("pluto-editor pluto-output h\(index + 1) {font-size: \(Double(text) * scale)px !important;}")
      }
    }
    if (8...72).contains(code) {
      rules.append("pluto-editor pluto-input .cm-editor, pluto-editor pluto-input .cm-content {font-size: \(code)px !important;}")
    }
    if (0...200).contains(spacing) {
      rules.append("pluto-editor pluto-notebook {--pluto-cell-spacing: \(spacing)px !important;}")
    }
    if (0...300).contains(margins) {
      rules.append("pluto-editor > main {padding-inline: min(\(margins)px, 8vw) !important;}")
    }
    if let font = textFont {
      rules.append("pluto-editor pluto-output, pluto-editor pluto-output :is(h1,h2,h3,h4,h5,h6) {\(font.css)}")
    }
    if let font = codeFont {
      rules.append("pluto-editor pluto-input .cm-editor, pluto-editor pluto-input .cm-editor :is(.cm-scroller,.cm-content) {\(font.css)}")
    }
    if let color = Self.validColor(pageColor) {
      rules.append("pluto-editor, pluto-editor > main, pluto-editor pluto-notebook {background-color: \(color) !important; --pluto-output-bg-color: \(color);}")
    }
    if let color = Self.validColor(textColor) {
      rules.append("pluto-editor pluto-output {color: \(color) !important; --pluto-output-color: \(color); --pluto-output-h-color: \(color);}")
    }
    if let color = Self.validColor(codeBackground) {
      rules.append("pluto-editor pluto-input .cm-editor {background-color: \(color) !important;}")
    }
    if let color = Self.validColor(codeColor) {
      rules.append("pluto-editor pluto-input :is(.cm-editor,.cm-content) {color: \(color) !important;}")
    }
    if columns == 1 || columns == 2 {
      let input = columns == 1 ? 1 : 2
      let output = columns == 1 ? 2 : 1
      rules.append("""
      @media (min-width: 900px) {
        pluto-editor pluto-cell.show_input {display: grid !important; grid-template-columns: minmax(0,1fr) minmax(0,1fr); column-gap: 20px; align-items: start;}
        pluto-editor pluto-cell.show_input > pluto-input {grid-column: \(input); grid-row: 1; min-width: 0; margin-top: 0 !important;}
        pluto-editor pluto-cell.show_input > pluto-output {grid-column: \(output); grid-row: 1; min-width: 0;}
        pluto-editor pluto-cell.show_input > pluto-logs-container {grid-column: \(input); grid-row: 2; min-width: 0;}
        pluto-editor pluto-cell.show_input > pluto-runarea {grid-column: \(input); grid-row: 3; position: relative !important; justify-self: end;}
        pluto-editor pluto-cell.show_input > span[id] {position: absolute;}
      }
      """)
    }
    return rules.isEmpty ? "" : "@media screen {\n" + rules.joined(separator: "\n") + "\n}"
  }
}

extension Launcher {
  @objc func showAppearance() {
    if appearanceController == nil {
      appearanceController = AppearanceController(settings: appearance) { [weak self] value in
        guard let self = self else { return }
        self.appearance = value
        if value == AppearanceSettings() {
          UserDefaults.standard.removeObject(forKey: AppearanceSettings.key)
        } else {
          UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: AppearanceSettings.key)
        }
        if self.baseURL != nil { self.send("appearance", value.css) }
      }
    }
    appearanceController?.showWindow(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func openNotebookURL(_ url: URL) {
    guard let path = appearance.browserPath else { NSWorkspace.shared.open(url); return }
    let app = URL(fileURLWithPath: path)
    NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
      if let error = error {
        DispatchQueue.main.async {
          self?.alert("Could not open browser", "\(error.localizedDescription)\nChoose a browser in Settings.")
        }
      }
    }
  }
}
