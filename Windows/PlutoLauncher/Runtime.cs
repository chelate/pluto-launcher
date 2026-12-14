using System.Diagnostics;
using System.IO;

namespace PlutoLauncher;
public static class Runtime
{
    public static readonly string Support = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Pluto Launcher");
    public static string? Preferred
    {
        get { try { return File.ReadAllText(Path.Combine(Support, "julia-path.txt")); } catch { return null; } }
        set { Directory.CreateDirectory(Support); File.WriteAllText(Path.Combine(Support, "julia-path.txt"), value ?? ""); }
    }
    public static async Task<string?> FindAsync()
    {
        var paths = new List<string?> { Preferred,
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Microsoft", "WindowsApps", "julia.exe") };
        paths.AddRange((Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)
            .Where(Path.IsPathFullyQualified).Select(p => Path.Combine(p, "julia.exe")));
        var programs = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs");
        if (Directory.Exists(programs))
            paths.AddRange(Directory.GetDirectories(programs, "Julia*").Select(p => Path.Combine(p, "bin", "julia.exe")));
        foreach (var path in paths.Where(p => !string.IsNullOrWhiteSpace(p)).Distinct(StringComparer.OrdinalIgnoreCase))
            if (await InspectAsync(path!)) return path;
        return null;
    }
    public static async Task<bool> InspectAsync(string path)
    {
        try
        {
            using var process = new Process { StartInfo = StartInfo(path) };
            foreach (var argument in new[] { "--startup-file=no", "--history-file=no", "-e",
                "v\"1.10\" <= VERSION < v\"2\" || exit(2); print(\"PLUTO_JULIA_OK\")" })
                process.StartInfo.ArgumentList.Add(argument);
            process.Start();
            var output = process.StandardOutput.ReadToEndAsync();
            var errors = process.StandardError.ReadToEndAsync();
            using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(5));
            try { await process.WaitForExitAsync(timeout.Token); }
            catch (OperationCanceledException) { process.Kill(true); await process.WaitForExitAsync(); return false; }
            await errors;
            return process.ExitCode == 0 && (await output).Contains("PLUTO_JULIA_OK");
        }
        catch { return false; }
    }
    public static ProcessStartInfo StartInfo(string executable)
    {
        var info = new ProcessStartInfo(executable) { UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
            WorkingDirectory = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile) };
        info.Environment["JULIA_PROJECT"] = "@stdlib";
        info.Environment["JULIA_LOAD_PATH"] = "@" + Path.PathSeparator + "@stdlib";
        info.Environment["JULIA_NUM_THREADS"] = "auto";
        return info;
    }
    public static void OpenUrl(string url)
    {
        Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
    }
}
