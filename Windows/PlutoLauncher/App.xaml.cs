using System.IO;
using System.IO.Pipes;
using System.Text.Json;
using System.Windows;

namespace PlutoLauncher;
public partial class App : Application
{
    // A per-user pipe forwards subsequent Finder-equivalent file opens to one server.
    private Mutex? singleton;
    private readonly CancellationTokenSource stopping = new();
    private static string PipeName => "PlutoLauncher-" + System.Security.Principal.WindowsIdentity.GetCurrent().User!.Value;
    protected override async void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        singleton = new Mutex(true, @"Local\" + PipeName, out bool first);
        if (!first)
        {
            try
            {
                using var pipe = new NamedPipeClientStream(".", PipeName, PipeDirection.Out);
                await pipe.ConnectAsync(10000);
                using var writer = new StreamWriter(pipe);
                await writer.WriteLineAsync(JsonSerializer.Serialize(e.Args));
            }
            catch (Exception error) { MessageBox.Show(error.Message, "Could not contact Pluto Launcher"); }
            Shutdown(); return;
        }
        var window = new MainWindow(); MainWindow = window; window.Show();
        _ = ListenAsync(window);
        await window.OpenFilesAsync(e.Args);
    }
    private async Task ListenAsync(MainWindow window)
    {
        while (!stopping.IsCancellationRequested)
        {
            try
            {
                using var pipe = new NamedPipeServerStream(PipeName, PipeDirection.In, 1,
                    PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
                await pipe.WaitForConnectionAsync(stopping.Token);
                using var reader = new StreamReader(pipe);
                var line = await reader.ReadLineAsync(stopping.Token);
                var paths = JsonSerializer.Deserialize<string[]>(line ?? "[]") ?? [];
                window.Show(); window.WindowState = WindowState.Normal; window.Activate();
                await window.OpenFilesAsync(paths);
            }
            catch (OperationCanceledException) { break; }
            catch (Exception error) { window.ShowError(error.Message); }
        }
    }
    protected override void OnExit(ExitEventArgs e)
    {
        stopping.Cancel(); singleton?.Dispose(); base.OnExit(e);
    }
}
