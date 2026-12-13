using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.Net.WebSockets;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Prometheus.Browser.Tests;

/// <summary>
/// A real Chrome or Edge with a new profile, driven through its own DevTools protocol, so no other package is needed.
/// PROMETHEUS_BROWSER names the program, and PROMETHEUS_BROWSER_VISIBLE shows its window.
/// </summary>
internal sealed class WebBrowser : IAsyncDisposable
{
    private readonly Process _process;
    private readonly ClientWebSocket _socket = new();
    private readonly SemaphoreSlim _sending = new(1);
    private readonly ConcurrentDictionary<int, TaskCompletionSource<JsonNode>> _waiting = [];
    private int _next;

    private WebBrowser(Process process) => _process = process;

    /// <summary>What went wrong in any page: uncaught errors and console errors.</summary>
    public ConcurrentQueue<string> Errors { get; } = [];

    private static string Program
    {
        get
        {
            if (Environment.GetEnvironmentVariable("PROMETHEUS_BROWSER") is { Length: > 0 } named) return named;
            string[] folders = ["ProgramFiles", "ProgramFiles(x86)", "LocalAppData"];
            string[] windows = ["Google/Chrome/Application/chrome.exe", "Microsoft/Edge/Application/msedge.exe"];
            string[] linux = ["/usr/bin/google-chrome", "/usr/bin/chromium", "/usr/bin/microsoft-edge"];
            return windows.SelectMany(w => folders.Select(f => Path.Combine(Environment.GetEnvironmentVariable(f) ?? "", w)))
                .Concat(linux).FirstOrDefault(File.Exists)
                ?? throw new FileNotFoundException("Set PROMETHEUS_BROWSER to the program file of Chrome or Edge.");
        }
    }

    /// <param name="display">The real scale of the display, whatever this computer uses. Pages can imitate another.</param>
    public static async Task<WebBrowser> Start(string profile, double display = 1)
    {
        var info = new ProcessStartInfo(Program) { RedirectStandardError = true };
        string[] options =
        [
            "--remote-debugging-port=0", $"--user-data-dir={profile}", "--no-first-run", "--no-default-browser-check",
            "--disable-sync", "--disable-background-networking",
            string.Create(CultureInfo.InvariantCulture, $"--force-device-scale-factor={display}"), "--window-size=1400,1000",
            "about:blank",
        ];
        foreach (var option in options) info.ArgumentList.Add(option);
        if (Environment.GetEnvironmentVariable("PROMETHEUS_BROWSER_VISIBLE") is not { Length: > 0 }) info.ArgumentList.Add("--headless=new");
        var browser = new WebBrowser(Process.Start(info)!);
        const string announcement = "DevTools listening on ";
        while (await browser._process.StandardError.ReadLineAsync() is { } line)
        {
            if (!line.StartsWith(announcement, StringComparison.Ordinal)) continue;
            _ = browser._process.StandardError.ReadToEndAsync();
            await browser._socket.ConnectAsync(new Uri(line[announcement.Length..]), default);
            _ = browser.Listen();
            return browser;
        }
        throw new InvalidOperationException("The browser closed before it was ready. Is the profile already in use?");
    }

    public async Task<string> Version() => (string)(await Send("Browser.getVersion"))["product"]!;

    /// <summary>Private memory of the processes that run pages, in millions of bytes.</summary>
    public async Task<long> PageMemory()
    {
        var processes = (await Send("SystemInfo.getProcessInfo"))["processInfo"]!.AsArray();
        return processes.Where(p => (string?)p!["type"] == "renderer").Sum(p =>
        {
            using var process = Process.GetProcessById((int)p!["id"]!);
            return process.PrivateMemorySize64;
        }) / 1_000_000;
    }

    /// <summary>Open an empty tab and give the session that controls it.</summary>
    public async Task<string> Open()
    {
        var target = await Send("Target.createTarget", new { url = "about:blank" });
        var session = await Send("Target.attachToTarget", new { targetId = (string)target["targetId"]!, flatten = true });
        return (string)session["sessionId"]!;
    }

    public async Task<JsonNode> Send(string method, object? parameters = null, string? session = null)
    {
        var id = Interlocked.Increment(ref _next);
        var answer = _waiting[id] = new(TaskCreationOptions.RunContinuationsAsynchronously);
        var message = new Dictionary<string, object?> { ["id"] = id, ["method"] = method, ["params"] = parameters ?? new { } };
        if (session is not null) message["sessionId"] = session;
        await _sending.WaitAsync();
        try
        {
            await _socket.SendAsync(JsonSerializer.SerializeToUtf8Bytes(message), WebSocketMessageType.Text, true, default);
        }
        finally
        {
            _sending.Release();
        }
        return await answer.Task.WaitAsync(TimeSpan.FromSeconds(60));
    }

    private async Task Listen()
    {
        var buffer = new byte[1 << 16];
        using var message = new MemoryStream();
        try
        {
            while (_socket.State == WebSocketState.Open)
            {
                var part = await _socket.ReceiveAsync(buffer, default);
                message.Write(buffer, 0, part.Count);
                if (!part.EndOfMessage) continue;
                if (message.Length > 0) Received(JsonNode.Parse(message.GetBuffer().AsSpan(0, (int)message.Length))!);
                message.SetLength(0);
            }
        }
        catch (WebSocketException) { } // The browser has closed.
        foreach (var answer in _waiting.Values) answer.TrySetException(new IOException("The browser has closed."));
    }

    private void Received(JsonNode message)
    {
        if ((int?)message["id"] is { } id)
        {
            if (!_waiting.TryRemove(id, out var answer)) return;
            if (message["error"] is { } error) answer.SetException(new InvalidOperationException(error.ToJsonString()));
            else answer.SetResult(message["result"]!);
        }
        else if ((string?)message["method"] == "Runtime.exceptionThrown"
                 || (string?)message["method"] == "Runtime.consoleAPICalled" && (string?)message["params"]!["type"] == "error")
            Errors.Enqueue(message["params"]!.ToJsonString());
    }

    /// <summary>Close it as a person would, so that it writes what pages have stored.</summary>
    public async ValueTask DisposeAsync()
    {
        try
        {
            await Send("Browser.close");
            await _process.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(20));
        }
        catch (Exception problem) when (problem is IOException or TimeoutException or WebSocketException)
        {
            if (!_process.WaitForExit(5000)) _process.Kill(entireProcessTree: true);
        }
        _socket.Dispose();
        _process.Dispose();
    }
}
