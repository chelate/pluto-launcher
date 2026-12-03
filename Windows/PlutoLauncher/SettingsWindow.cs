using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace PlutoLauncher;
public sealed class SettingsWindow : Window
{
    private Appearance settings;
    private readonly Action<Appearance> changed;
    private readonly StackPanel panel = new() { Margin = new Thickness(20) };
    public SettingsWindow(Appearance value, Action<Appearance> onChange)
    {
        settings = value; changed = onChange;
        Title = "Settings"; Width = 470; Height = 430; ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterOwner; Content = panel; Build();
    }
    private void Build()
    {
        panel.Children.Clear();
        Number("Width", settings.Width, v => settings.Width = v, 320, 6000, true);
        Number("Text size", settings.Text, v => settings.Text = v, 8, 72);
        Number("Code size", settings.Code, v => settings.Code = v, 8, 72);
        Number("Cell spacing", settings.Spacing, v => settings.Spacing = v, 0, 200);
        Number("Side margins", settings.Margins, v => settings.Margins = v, 0, 300);
        var layout = new ComboBox { ItemsSource = new[] { "Pluto default", "Code | Output", "Output | Code" }, SelectedIndex = settings.Columns, Margin = new Thickness(0,10,0,10) };
        layout.SelectionChanged += (_, _) => { settings.Columns = layout.SelectedIndex; changed(settings); }; panel.Children.Add(layout);
        var reset = new Button { Content = "Reset to defaults", HorizontalAlignment = HorizontalAlignment.Right };
        reset.Click += (_, _) => { settings = new(); changed(settings); Build(); }; panel.Children.Add(reset);
    }
    private void Number(string title, int? value, Action<int?> set, int min, int max, bool zero = false)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0,5,0,5) };
        row.Children.Add(new TextBlock { Text = title, Width = 115, VerticalAlignment = VerticalAlignment.Center });
        var input = new TextBox { Text = value?.ToString() ?? "", Width = 70, Padding = new Thickness(5), IsEnabled = value != null, ToolTip = zero ? "0: full width; otherwise 320–6000 px" : $"{min}–{max} px" };
        var useDefault = new CheckBox { Content = "Use Pluto default", IsChecked = value == null, Margin = new Thickness(16,0,0,0), VerticalAlignment = VerticalAlignment.Center };
        input.TextChanged += (_, _) => {
            if (useDefault.IsChecked == true) return;
            bool valid = int.TryParse(input.Text, out var n) && ((n >= min && n <= max) || (zero && n == 0));
            input.BorderBrush = valid ? SystemColors.ControlDarkBrush : Brushes.Firebrick;
            if (valid) { set(n); changed(settings); }
        };
        useDefault.Checked += (_, _) => { input.IsEnabled = false; set(null); changed(settings); };
        useDefault.Unchecked += (_, _) => { input.IsEnabled = true; input.Text = (zero ? 0 : min).ToString(); input.Focus(); };
        row.Children.Add(input); row.Children.Add(useDefault); panel.Children.Add(row);
    }
}
