using System.IO;
using System.Text.Json;

namespace PlutoLauncher;
public sealed class Appearance
{
    public int? Width { get; set; }
    public int? Text { get; set; }
    public int? Code { get; set; }
    public int? Spacing { get; set; }
    public int? Margins { get; set; }
    public int Columns { get; set; }
    private static string FilePath => Path.Combine(Runtime.Support, "appearance.json");
    public static Appearance Load() { try { return JsonSerializer.Deserialize<Appearance>(File.ReadAllText(FilePath)) ?? new(); } catch { return new(); } }
    public void Save() { Directory.CreateDirectory(Runtime.Support); File.WriteAllText(FilePath, JsonSerializer.Serialize(this)); }
    public string Css()
    {
        var rules = new List<string>();
        if (Width == 0 || Width is >= 320 and <= 6000) rules.Add($"pluto-editor > main {{max-width: {(Width == 0 ? "100%" : Width + "px")} !important; margin-inline: auto !important;}}");
        if (Text is >= 8 and <= 72) rules.Add($"pluto-editor pluto-output {{font-size: {Text}px !important;}}");
        if (Code is >= 8 and <= 72) rules.Add($"pluto-editor pluto-input .cm-editor, pluto-editor pluto-input .cm-content {{font-size: {Code}px !important;}}");
        if (Spacing is >= 0 and <= 200) rules.Add($"pluto-editor pluto-notebook {{--pluto-cell-spacing: {Spacing}px !important;}}");
        if (Margins is >= 0 and <= 300) rules.Add($"pluto-editor > main {{padding-inline: min({Margins}px, 8vw) !important;}}");
        if (Columns is 1 or 2)
        {
            var input = Columns; var output = 3 - Columns;
            rules.Add($$"""
            @media (min-width: 900px) {
              pluto-editor pluto-cell.show_input {display: grid !important; grid-template-columns: minmax(0,1fr) minmax(0,1fr); column-gap: 20px; align-items: start;}
              pluto-editor pluto-cell.show_input > pluto-input {grid-column: {{input}}; grid-row: 1; min-width: 0; margin-top: 0 !important;}
              pluto-editor pluto-cell.show_input > pluto-output {grid-column: {{output}}; grid-row: 1; min-width: 0;}
              pluto-editor pluto-cell.show_input > pluto-logs-container {grid-column: {{input}}; grid-row: 2; min-width: 0;}
              pluto-editor pluto-cell.show_input > pluto-runarea {grid-column: {{input}}; grid-row: 3; position: relative !important; justify-self: end;}
              pluto-editor pluto-cell.show_input > span[id] {position: absolute;}
            }
            """);
        }
        return "@media screen {" + string.Join("\n", rules) + "}";
    }
}
