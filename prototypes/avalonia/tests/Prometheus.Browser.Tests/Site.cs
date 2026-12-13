using System.Diagnostics;

namespace Prometheus.Browser.Tests;

/// <summary>The page, served by serve.py exactly as the README says, and stopped to play offline.</summary>
internal sealed class Site : IDisposable
{
    private readonly Process _server;

    public Site()
    {
        var python = Environment.GetEnvironmentVariable("PROMETHEUS_PYTHON") is { Length: > 0 } named ? named
            : OperatingSystem.IsWindows() ? "python" : "python3";
        var info = new ProcessStartInfo(python) { RedirectStandardOutput = true };
        foreach (var option in (string[])[Path.Combine(Shared.Prototype, "serve.py"), "--port", "0"]) info.ArgumentList.Add(option);
        _server = Process.Start(info)!;
        var line = _server.StandardOutput.ReadLine() ?? throw new InvalidOperationException("serve.py did not start. Run build.py web first.");
        Address = new Uri(line.Split(' ')[1]);
    }

    public Uri Address { get; }

    public void Dispose()
    {
        if (!_server.HasExited) _server.Kill(entireProcessTree: true);
        _server.WaitForExit();
        _server.Dispose();
    }
}

/// <summary>The frozen inputs. Never opens the expected logs.</summary>
internal static class Shared
{
    private static readonly string Root = FindRoot();
    public static string Prototype => Path.Combine(Root, "prototypes", "avalonia");
    public static string PackText { get; } = Read("reference-battle.json");
    public static string ScriptsText { get; } = Read("action-scripts.json");

    private static string Read(string name) => File.ReadAllText(Path.Combine(Root, "milestone-0", name));

    private static string FindRoot()
    {
        for (var folder = new DirectoryInfo(AppContext.BaseDirectory); folder is not null; folder = folder.Parent)
            if (Directory.Exists(Path.Combine(folder.FullName, "milestone-0"))) return folder.FullName;
        throw new DirectoryNotFoundException("Run the tests from inside the repository.");
    }
}
