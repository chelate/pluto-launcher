using System.Diagnostics;
using System.IO;
using System.Text;

namespace PlutoLauncher;
public sealed record Notebook(string Id, string Path, string Link, string State, int? Pid);
public sealed class Session
{
    private Process? process;
    private readonly SemaphoreSlim writes = new(1);
    private readonly StringBuilder log = new();
    private readonly object logLock = new();
    private string LogText { get { lock (logLock) return log.ToString(); } }
    private TaskCompletionSource ready = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private bool stopping;
    public event Action<string>? Status;
    public event Action<Notebook[]>? Notebooks;
    public event Action<string>? Open;
    public event Action<string>? Error;
    public bool Running => process is { HasExited: false };
    public async Task StartAsync(string executable, string css)
    {
        ready = new(TaskCreationOptions.RunContinuationsAsynchronously); stopping = false; lock (logLock) log.Clear();
        var p = new Process { StartInfo = Runtime.StartInfo(executable) };
        p.StartInfo.Environment["PLUTO_LAUNCHER_CSS"] = css;
        foreach (var argument in new[] { "--startup-file=no", "--history-file=no",
            Path.Combine(AppContext.BaseDirectory, "Resources", "bootstrap.jl"), Runtime.Support })
            p.StartInfo.ArgumentList.Add(argument);
        p.Start(); process = p;
        _ = ReadAsync(p.StandardOutput, true);
        _ = ReadAsync(p.StandardError, false);
        _ = ObserveExitAsync(p);
        await ready.Task;
    }
    private async Task ObserveExitAsync(Process p)
    {
        await p.WaitForExitAsync();
        ready.TrySetException(new IOException("Julia stopped during setup. " + LogText));
        Notebooks?.Invoke([]); Status?.Invoke("Pluto stopped");
        if (!stopping && ready.Task.IsCompletedSuccessfully) Error?.Invoke("Julia stopped. " + LogText);
    }
    private async Task ReadAsync(StreamReader reader, bool protocol)
    {
        try
        {
            while (await reader.ReadLineAsync() is { } line)
            {
                if (!protocol || !line.StartsWith("PLUTO_"))
                { lock (logLock) { log.AppendLine(line); if (log.Length > 6000) log.Remove(0, log.Length - 3000); } continue; }
                var split = line.IndexOf('='); if (split < 0) continue;
                var value = line[(split + 1)..];
                switch (line[..split])
                {
                    case "PLUTO_READY": ready.TrySetResult(); Status?.Invoke("No notebooks"); break;
                    case "PLUTO_SETUP": Status?.Invoke(Decode(value)); break;
                    case "PLUTO_OPEN":
                        if (Uri.TryCreate(value, UriKind.Absolute, out var url) && url.IsLoopback && url.Scheme == "http") Open?.Invoke(value);
                        break;
                    case "PLUTO_STATE": Notebooks?.Invoke(ParseNotebooks(value)); break;
                    case "PLUTO_ERROR": Error?.Invoke(Decode(value)); break;
                }
            }
        }
        catch (Exception error) { if (!stopping) Error?.Invoke(error.Message); }
    }
    public static Notebook[] ParseNotebooks(string encoded) => Decode(encoded).Split('\n', StringSplitOptions.RemoveEmptyEntries)
        .Select(line => line.Split('\t')).Where(f => f.Length == 5)
        .Select(f => new Notebook(f[0], Decode(f[1]), Decode(f[2]), f[3], int.TryParse(f[4], out var pid) ? pid : null)).ToArray();
    private static string Decode(string value) => Encoding.UTF8.GetString(Convert.FromBase64String(value));
    public async Task SendAsync(string command, string value = "")
    {
        await ready.Task;
        await writes.WaitAsync();
        try
        {
            if (process == null || process.HasExited) throw new IOException("Pluto is not running.");
            await process.StandardInput.WriteLineAsync(command + "\t" + Convert.ToBase64String(Encoding.UTF8.GetBytes(value)));
            await process.StandardInput.FlushAsync();
        }
        finally { writes.Release(); }
    }
    public async Task StopAsync()
    {
        stopping = true;
        if (process is not { HasExited: false } p) return;
        p.StandardInput.Close();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        try { await p.WaitForExitAsync(timeout.Token); }
        catch (OperationCanceledException) { p.Kill(true); await p.WaitForExitAsync(); }
        p.Dispose(); process = null;
    }
}
