using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;

namespace PlutoLauncher;
public partial class MainWindow : Window
{
    private readonly Session session = new();
    private readonly SemaphoreSlim starting = new(1);
    private readonly List<string> waiting = [];
    private readonly Dictionary<string, TextBlock> usageLabels = [];
    private readonly Dictionary<int, (DateTime Start, TimeSpan Cpu, long Stamp)> samples = [];
    private Notebook[] notebooks = [];
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(5) };
    private Appearance appearance = Appearance.Load();
    private bool closing;
    private bool closed;
    public MainWindow()
    {
        InitializeComponent();
        session.Status += value => Dispatcher.InvokeAsync(() => StatusLabel.Text = value);
        session.Notebooks += value => Dispatcher.InvokeAsync(() => Render(value));
        session.Error += value => Dispatcher.InvokeAsync(() => ShowError(value));
        session.Open += value => Dispatcher.InvokeAsync(() => { try { Runtime.OpenUrl(value); } catch (Exception e) { ShowError(e.Message); } });
        timer.Tick += (_, _) => SampleUsage();
        IsVisibleChanged += (_, _) => UpdateTimer(); StateChanged += (_, _) => UpdateTimer();
        Closing += OnClosing; timer.Start();
    }
    public void ShowError(string message) { if (!closed) MessageBox.Show(this, message, "Pluto Launcher", MessageBoxButton.OK, MessageBoxImage.Warning); }
    public async Task OpenFilesAsync(IEnumerable<string> files)
    {
        foreach (var file in files)
        {
            try
            {
                using var reader = File.OpenText(file);
                if (await reader.ReadLineAsync() != "### A Pluto.jl notebook ###") throw new IOException("Not a Pluto notebook: " + Path.GetFileName(file));
                waiting.Add(Path.GetFullPath(file));
            }
            catch (Exception error) { ShowError(error.Message); }
        }
        await EnsureSessionAsync();
    }
    private async Task<bool> EnsureSessionAsync()
    {
        await starting.WaitAsync();
        try
        {
            if (closing) return false;
            if (!session.Running)
            {
                StatusLabel.Text = "Finding Julia…";
                var julia = await Runtime.FindAsync();
                if (closing) return false;
                if (julia == null) { ShowJuliaSetup(); return false; }
                StatusLabel.Text = "Preparing Pluto…";
                await session.StartAsync(julia, appearance.Css());
            }
            foreach (var path in waiting.ToArray()) { await session.SendAsync("open", path); waiting.Remove(path); }
            return true;
        }
        catch (Exception error) { ShowError(error.Message); StatusLabel.Text = "Setup failed — use Julia setup to retry"; return false; }
        finally { starting.Release(); }
    }
    private void ShowJuliaSetup()
    {
        StatusLabel.Text = "Julia required — install it, then click Julia setup to retry";
        var dialog = new Window { Title = "Set up Julia", Width = 470, Height = 240, Owner = this, WindowStartupLocation = WindowStartupLocation.CenterOwner, ResizeMode = ResizeMode.NoResize };
        var panel = new StackPanel { Margin = new Thickness(20) }; dialog.Content = panel;
        panel.Children.Add(new TextBlock { Text = "Julia 1.10 or newer is required. Get Julia from the Microsoft Store, then return here and retry. Pluto is prepared automatically; waiting notebooks are kept.", TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0,0,0,16) });
        panel.Children.Add(Button("Get Julia from Microsoft Store", () => { Runtime.OpenUrl("ms-windows-store://pdp/?ProductId=9NJNWW8PVKMN"); dialog.Close(); }));
        panel.Children.Add(Button("Choose existing Julia…", async () => {
            var picker = new OpenFileDialog { Filter = "Julia executable|julia.exe|Executables|*.exe" };
            if (picker.ShowDialog(dialog) != true) return;
            if (await Runtime.InspectAsync(picker.FileName)) { Runtime.Preferred = picker.FileName; dialog.Close(); }
            else MessageBox.Show(dialog, "Choose a working Julia 1.10 or newer executable.");
        }));
        dialog.ShowDialog();
    }
    private static Button Button(string text, Action action) { var button = new Button { Content = text }; button.Click += (_, _) => action(); return button; }
    private async void OpenClicked(object sender, RoutedEventArgs e)
    {
        var picker = new OpenFileDialog { Filter = "Pluto notebooks|*.jl", Multiselect = true };
        if (picker.ShowDialog(this) == true) await OpenFilesAsync(picker.FileNames);
    }
    private async void NewClicked(object sender, RoutedEventArgs e) { if (await EnsureSessionAsync()) await Command("new"); }
    private async void JuliaClicked(object sender, RoutedEventArgs e) { await EnsureSessionAsync(); }
    private void SettingsClicked(object sender, RoutedEventArgs e)
    {
        new SettingsWindow(appearance, async value => {
            appearance = value;
            try { appearance.Save(); if (session.Running) await session.SendAsync("appearance", appearance.Css()); }
            catch (Exception error) { ShowError(error.Message); }
        }) { Owner = this }.ShowDialog();
    }
    private async Task Command(string command, string id = "") { try { await session.SendAsync(command, id); } catch (Exception error) { ShowError(error.Message); } }
    private void Render(Notebook[] value)
    {
        if (notebooks.SequenceEqual(value)) return;
        notebooks = value; Rows.Children.Clear(); usageLabels.Clear();
        foreach (var nb in notebooks)
        {
            var content = new StackPanel { Margin = new Thickness(16) };
            var card = new Border { Background = Brushes.White, CornerRadius = new CornerRadius(8), Margin = new Thickness(0,0,0,12), Child = content };
            content.Children.Add(new TextBlock { Text = Path.GetFileName(nb.Path), FontSize = 18, FontWeight = FontWeights.SemiBold });
            content.Children.Add(new TextBlock { Text = nb.Path, Margin = new Thickness(0,5,0,5), TextWrapping = TextWrapping.Wrap });
            var state = new TextBlock { Text = nb.State, Foreground = Brushes.DimGray }; usageLabels[nb.Id] = state; content.Children.Add(state);
            content.Children.Add(new TextBox { Text = nb.Link, IsReadOnly = true, BorderThickness = new Thickness(0), Background = Brushes.Transparent, Foreground = Brushes.SteelBlue, Margin = new Thickness(0,6,0,4) });
            var buttons = new StackPanel { Orientation = Orientation.Horizontal };
            buttons.Children.Add(Button("Open", () => { try { Runtime.OpenUrl(nb.Link); } catch (Exception error) { ShowError(error.Message); } }));
            buttons.Children.Add(Button("Copy link", () => { try { Clipboard.SetText(nb.Link); } catch (Exception error) { ShowError(error.Message); } }));
            buttons.Children.Add(Button("Ⅱ Interrupt", async () => await Command("interrupt", nb.Id)));
            var stop = Button("■ Stop", async () => await Command("stop", nb.Id)); stop.Foreground = Brushes.Firebrick; buttons.Children.Add(stop);
            content.Children.Add(buttons); Rows.Children.Add(card);
        }
        var active = notebooks.Where(n => n.Pid != null).Select(n => n.Pid!.Value).ToHashSet();
        foreach (var pid in samples.Keys.Where(p => !active.Contains(p)).ToArray()) samples.Remove(pid);
    }
    private void UpdateTimer()
    {
        if (IsVisible && WindowState != WindowState.Minimized && !closing) timer.Start();
        else { timer.Stop(); samples.Clear(); }
    }
    private void SampleUsage()
    {
        foreach (var nb in notebooks)
        {
            if (nb.Pid is not int pid || !usageLabels.TryGetValue(nb.Id, out var label)) continue;
            try
            {
                using var p = Process.GetProcessById(pid);
                var cpu = p.TotalProcessorTime; var start = p.StartTime.ToUniversalTime(); var now = Stopwatch.GetTimestamp();
                string percent = "—";
                if (samples.TryGetValue(pid, out var last) && last.Start == start)
                    percent = Math.Max(0, (cpu - last.Cpu).TotalSeconds / Stopwatch.GetElapsedTime(last.Stamp, now).TotalSeconds * 100).ToString("F0") + "%";
                samples[pid] = (start, cpu, now);
                label.Text = $"{nb.State} · {p.WorkingSet64 / 1048576.0:F1} MB · CPU {percent}";
            }
            catch { samples.Remove(pid); label.Text = nb.State; }
        }
    }
    private async void OnClosing(object? sender, CancelEventArgs e)
    {
        if (closed) return;
        e.Cancel = true; if (closing) return;
        closing = true; timer.Stop(); IsEnabled = false; StatusLabel.Text = "Stopping notebooks…";
        try { await session.StopAsync(); }
        catch (Exception error) { ShowError(error.Message); }
        closed = true; Close();
    }
}
