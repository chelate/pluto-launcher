using PlutoLauncher;
using System.Diagnostics;
using System.Text;

static string B64(string text) => Convert.ToBase64String(Encoding.UTF8.GetBytes(text));
static void Check(bool condition, string message) { if (!condition) throw new Exception(message); }
var path = @"C:\a folder\æ & test.jl";
var parsed = Session.ParseNotebooks(B64("id\t" + B64(path) + "\t" + B64("http://localhost:1234/edit?secret=demo") + "\tReady\t123"));
Check(parsed.Single().Path == path && parsed.Single().Pid == 123, "Unicode protocol parsing");
Check(Session.ParseNotebooks(B64("")).Length == 0, "Empty notebook list");
Check(new Appearance { Width = 0, Margins = 0, Columns = 1 }.Css().Contains("max-width: 100%"), "Full width");
Check(!new Appearance { Width = -1, Code = 999 }.Css().Contains("999"), "Invalid dimensions excluded");
Check(Runtime.StartInfo("julia").Environment["JULIA_LOAD_PATH"] == "@;@stdlib", "Windows Julia load-path separator");
Console.WriteLine("PASS: protocol, appearance and Windows runtime environment");
if (!args.Contains("--integration")) return;
var executable = await Runtime.FindAsync() ?? throw new Exception("Julia not found");
var session = new Session();
var latest = Array.Empty<Notebook>();
string? failure = null;
var opened = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
session.Notebooks += rows => Volatile.Write(ref latest, rows);
session.Open += _ => opened.TrySetResult();
session.Error += error => failure = error;
var folder = Path.Combine(Path.GetTempPath(), "Pluto Windows test " + Guid.NewGuid());
Directory.CreateDirectory(folder);
var notebook = Path.Combine(folder, "æ & test.jl");
await File.WriteAllTextAsync(notebook, """
### A Pluto.jl notebook ###
# v0.20.0
using Markdown
using InteractiveUtils
# ╔═╡ ebcffdb6-2344-4aa9-98ff-e1c2cc2f251c
1 + 1
# ╔═╡ Cell order:
# ╠═ebcffdb6-2344-4aa9-98ff-e1c2cc2f251c
""");
try
{
    await session.StartAsync(executable, "").WaitAsync(TimeSpan.FromMinutes(15));
    await session.SendAsync("open", notebook);
    await opened.Task.WaitAsync(TimeSpan.FromMinutes(3));
    var deadline = DateTime.UtcNow.AddMinutes(3);
    while ((!Volatile.Read(ref latest).Any(n => n.State.StartsWith("Ready") && n.Pid != null)) && DateTime.UtcNow < deadline)
        await Task.Delay(200);
    Check(latest.Length == 1 && latest[0].State.StartsWith("Ready") && latest[0].Pid != null, "Notebook must finish in its own worker");
    int pid = latest[0].Pid!.Value;
    using (var client = new HttpClient()) Check((await client.GetAsync(latest[0].Link)).IsSuccessStatusCode, "Authenticated notebook URL");
    await session.SendAsync("open", notebook); await Task.Delay(2000);
    Check(latest.Length == 1 && latest[0].Pid == pid, "Duplicate opens reuse worker");
    await session.SendAsync("appearance", new Appearance { Width = 0, Columns = 1 }.Css());
    await session.SendAsync("stop", latest[0].Id);
    deadline = DateTime.UtcNow.AddSeconds(45);
    while (latest.Length != 0 && DateTime.UtcNow < deadline) await Task.Delay(200);
    Check(latest.Length == 0, "Stop removes notebook");
    Check(failure == null, failure ?? "Unexpected error");
    Console.WriteLine("PASS: Windows Julia discovery, Pluto bootstrap, Unicode open, progress, worker PID, authenticated editor, duplicate reuse, appearance, stop");
}
finally { await session.StopAsync(); Directory.Delete(folder, true); }
Check(!session.Running, "Server shutdown");
Console.WriteLine("PASS: server shutdown");
