using System.Diagnostics;
using System.Text.Json;
using System.Text.Json.Nodes;
using Prometheus.Simulation;

namespace Prometheus.Browser.Tests;

public enum Hand { Mouse, Touch, Gamepad, Keyboard }

internal sealed record SeenItem(string Text, double[] Box, bool Button, bool Enabled, bool Focused);

/// <summary>What Inspector.cs in the browser app reports.</summary>
internal sealed record Seen(double Width, double Height, IReadOnlyList<SeenItem> Items, string? Seed, string? Step, int[]? Cursor, double? Tile, double[]? Corner)
{
    public string Text => string.Join("\n", Items.Where(i => !i.Button).Select(i => i.Text));
    public IEnumerable<string> Labels => Items.Where(i => i.Button).Select(i => i.Text);

    public SeenItem? Button(string label) => Items.FirstOrDefault(i => i.Button && i.Text == label)
        ?? Items.FirstOrDefault(i => i.Button && i.Text.StartsWith(label, StringComparison.Ordinal));
}

/// <summary>
/// The player app in a browser tab, used through one device at a time. Mouse, touch and keys are sent to the browser
/// itself. Only the gamepad is made up inside the page, because DevTools has none.
/// </summary>
internal sealed class PageScreen
{
    private static readonly Dictionary<string, (int Pad, string Key, int Code)> Presses = new()
    {
        ["Up"] = (12, "ArrowUp", 38), ["Down"] = (13, "ArrowDown", 40), ["Left"] = (14, "ArrowLeft", 37), ["Right"] = (15, "ArrowRight", 39),
        ["Confirm"] = (0, "Enter", 13), ["Back"] = (1, "Escape", 27), ["EndTurn"] = (3, "e", 69), ["Menu"] = (9, "m", 77),
    };

    private const string FakePad = """
        const pad = { connected: true, mapping: "standard", axes: [0, 0, 0, 0], buttons: Array.from({ length: 17 }, () => ({ pressed: false })) };
        let reads = 0;
        navigator.getGamepads = () => { reads++; return [pad, null, null, null]; };
        // Hold a button until the app has surely read it, then let go and wait for that too.
        globalThis.pressPad = async number => {
            const read = async () => { const from = reads; while (reads < from + 2) await new Promise(done => setTimeout(done, 5)); };
            pad.buttons[number].pressed = true;
            await read();
            pad.buttons[number].pressed = false;
            await read();
        };
        """;

    private readonly WebBrowser _browser;
    private readonly string _session;
    private readonly string _downloads = Directory.CreateTempSubdirectory("prometheus-downloads-").FullName;

    private PageScreen(WebBrowser browser, string session, Hand hand) => (_browser, _session, Hand) = (browser, session, hand);

    public Hand Hand { get; }
    private bool Pointing => Hand is Hand.Mouse or Hand.Touch;

    /// <param name="scale">Screen pixels for each CSS pixel to imitate, or 0 to keep the display's own.</param>
    /// <param name="side">Space a notch takes on the left and right.</param>
    /// <param name="bottom">Space the home bar takes.</param>
    /// <param name="slower">Slow the processor by this much, as a rough stand-in for a phone.</param>
    public static async Task<PageScreen> Open(
        WebBrowser browser, Uri address, Hand hand, int width, int height, double scale = 1, int side = 0, int bottom = 0, double slower = 1)
    {
        var screen = new PageScreen(browser, await browser.Open(), hand);
        await screen.Send("Runtime.enable");
        await screen.Send("Page.enable");
        await screen.Send("Emulation.setFocusEmulationEnabled", new { enabled = true });
        await screen.Send("Emulation.setDeviceMetricsOverride", new { width, height, deviceScaleFactor = scale, mobile = hand == Hand.Touch });
        await screen.Send("Emulation.setTouchEmulationEnabled", new { enabled = hand == Hand.Touch });
        await screen.Send("Emulation.setSafeAreaInsetsOverride", new { insets = new { left = side, right = side, bottom, top = 0 } });
        // Safari has no such size, and the one Chrome gives ignores an emulated scale, so hide it as on an iPhone.
        if (scale is not (0 or 1)) await screen.Send("Page.addScriptToEvaluateOnNewDocument", new { source = "delete ResizeObserverEntry.prototype.devicePixelContentBoxSize;" });
        if (hand == Hand.Gamepad) await screen.Send("Page.addScriptToEvaluateOnNewDocument", new { source = FakePad });
        await browser.Send("Browser.setDownloadBehavior", new { behavior = "allow", downloadPath = screen._downloads });
        if (slower != 1) await screen.Send("Emulation.setCPUThrottlingRate", new { rate = slower });
        await screen.Send("Page.navigate", new { url = address.ToString() });
        await screen.WaitFor(seen => seen.Labels.Contains("Start battle"), "the start screen", 60);
        return screen;
    }

    public Task Close() => Send("Page.close");

    private Task<JsonNode> Send(string method, object? parameters = null) => _browser.Send(method, parameters, _session);

    public async Task<JsonNode?> Run(string script)
    {
        var answer = await Send("Runtime.evaluate", new { expression = script, awaitPromise = true, returnByValue = true, userGesture = true });
        return answer["exceptionDetails"] is { } problem ? throw new InvalidOperationException(problem.ToJsonString()) : answer["result"]!["value"];
    }

    /// <summary>
    /// What is on the screen, or null while the page is loading. Asks again until two frames in a row are the same,
    /// because a button can be listed one frame before it is drawn and can be pressed.
    /// </summary>
    public async Task<Seen?> TryLook() =>
        (string?)await Run("""
            (async () => {
                if (!globalThis.prometheus || document.getElementById("loading")) return null;
                for (let before = null, tries = 0; ; tries++) {
                    const now = prometheus.Look();
                    if (now === before || tries > 60) return now;
                    before = now;
                    // A hidden or busy page may draw no frames for a while, so never wait for one for ever.
                    await new Promise(done => { requestAnimationFrame(() => requestAnimationFrame(done)); setTimeout(done, 250); });
                }
            })()
            """) is { } text ? JsonSerializer.Deserialize<Seen>(text) : null;

    public async Task<Seen> Look() => await TryLook() ?? throw new InvalidOperationException("The app is not running.");

    public async Task<Seen> WaitFor(Func<Seen, bool> wanted, string what, int seconds = 20)
    {
        var waited = Stopwatch.StartNew();
        Seen? seen;
        while ((seen = await TryLook()) is null || !wanted(seen))
        {
            if (waited.Elapsed.TotalSeconds > seconds)
                throw new TimeoutException($"Waited for {what}.\nPage: {await Run("document.readyState + ' ' + document.body?.innerText")}\nButtons: {string.Join(", ", seen?.Labels ?? [])}\n{seen?.Text}\n{string.Join("\n", _browser.Errors)}");
            await Task.Delay(10);
        }
        return seen;
    }

    /// <summary>Do something and wait until the screen is different.</summary>
    private async Task<Seen> Change(Func<Task> act, string what)
    {
        static string Print(Seen seen) => JsonSerializer.Serialize(seen);
        var before = Print(await Look());
        await act();
        return await WaitFor(seen => Print(seen) != before, $"something to change after {what}", 5);
    }

    /// <summary>Press and let go of one point, after the screen has shown that the mouse is over it.</summary>
    private async Task<Seen> TapAt(double x, double y, string what)
    {
        if (Hand == Hand.Mouse)
        {
            await Send("Input.dispatchMouseEvent", new { type = "mouseMoved", x, y });
            await Run("new Promise(done => setTimeout(done, 50)).then(() => true)");
        }
        return await Change(() => Tap(x, y), what);
    }

    private async Task Tap(double x, double y)
    {
        if (Hand == Hand.Touch)
        {
            await Send("Input.dispatchTouchEvent", new { type = "touchStart", touchPoints = new[] { new { x, y } } });
            await Send("Input.dispatchTouchEvent", new { type = "touchEnd", touchPoints = Array.Empty<object>() });
            return;
        }
        foreach (var type in (string[])["mousePressed", "mouseReleased"])
            await Send("Input.dispatchMouseEvent", new { type, x, y, button = "left", clickCount = 1 });
    }

    /// <summary>Drag a finger up the middle of the screen, or turn the wheel there.</summary>
    private async Task ScrollDown(Seen seen)
    {
        var (x, y) = (seen.Width / 2, seen.Height * 0.7);
        if (Hand == Hand.Mouse)
        {
            await Send("Input.dispatchMouseEvent", new { type = "mouseWheel", x, y, deltaX = 0, deltaY = 120 });
            return;
        }
        await Send("Input.dispatchTouchEvent", new { type = "touchStart", touchPoints = new[] { new { x, y } } });
        for (var moved = 10; moved <= 120; moved += 10)
        {
            await Send("Input.dispatchTouchEvent", new { type = "touchMove", touchPoints = new[] { new { x, y = y - moved } } });
            await Task.Delay(16);
        }
        await Send("Input.dispatchTouchEvent", new { type = "touchEnd", touchPoints = Array.Empty<object>() });
    }

    /// <summary>One press of the gamepad or keyboard.</summary>
    public Task<Seen> Press(string command) => Change(async () =>
    {
        Assert.False(Pointing, "A pointer has no commands.");
        var (pad, key, code) = Presses[command];
        if (Hand == Hand.Gamepad)
        {
            await Run($"pressPad({pad})");
            return;
        }
        var letter = key.Length == 1;
        var name = letter ? $"Key{key.ToUpperInvariant()}" : key;
        await Send("Input.dispatchKeyEvent", new { type = letter ? "keyDown" : "rawKeyDown", key, code = name, text = letter ? key : "", windowsVirtualKeyCode = code });
        await Send("Input.dispatchKeyEvent", new { type = "keyUp", key, code = name, windowsVirtualKeyCode = code });
    }, command);

    /// <summary>Press a button on the screen by its label, or by the start of one.</summary>
    public async Task<Seen> Click(string label)
    {
        var seen = await WaitFor(s => s.Button(label) is { Enabled: true }, $"a button that says {label}");
        var button = seen.Button(label)!;
        for (var swipes = 0; Pointing && button.Box[1] + button.Box[3] > seen.Height; swipes++)
        {
            Assert.True(swipes < 20, $"'{label}' does not scroll into view.");
            seen = await Change(() => ScrollDown(seen), "scrolling");
            button = seen.Button(label)!;
        }
        if (Pointing)
            return await TapAt(button.Box[0] + button.Box[2] / 2, button.Box[1] + button.Box[3] / 2, label);
        if (seen.Step == "Watching" && label is "Next" or "Skip to end") return await Press(label == "Next" ? "Confirm" : "Back");
        for (var steps = 0; !(button = seen.Button(label)!).Focused; steps++)
        {
            Assert.True(steps < 40, $"Could not get to '{label}'.");
            var from = seen.Items.FirstOrDefault(i => i.Focused)?.Box ?? [0, 0, 0, 0];
            var across = button.Box[0] + button.Box[2] / 2 - from[0] - from[2] / 2;
            var down = button.Box[1] + button.Box[3] / 2 - from[1] - from[3] / 2;
            seen = await Press(Math.Abs(down) > 8 ? down > 0 ? "Down" : "Up" : across > 0 ? "Right" : "Left");
        }
        return await Press("Confirm");
    }

    /// <summary>Choose a tile, moving the cursor there first when there is no pointer.</summary>
    public async Task<Seen> Choose(Tile tile)
    {
        var seen = await WaitFor(s => s.Corner is not null && s.Step != "Watching", "the map");
        if (Pointing)
            return await TapAt(seen.Corner![0] + tile.Column * seen.Tile!.Value, seen.Corner[1] + tile.Row * seen.Tile.Value, $"tile {tile}");
        for (var steps = 0; seen.Cursor is [var column, var row] && (column, row) != (tile.Column, tile.Row); steps++)
        {
            Assert.True(steps < 40, $"The cursor is stuck on the way to {tile}.");
            seen = await Press(column < tile.Column ? "Right" : column > tile.Column ? "Left" : row < tile.Row ? "Down" : "Up");
        }
        return await Press("Confirm");
    }

    /// <summary>Start a script's battle from the start screen.</summary>
    public async Task Begin(Script script)
    {
        if (script.Setup is not null)
        {
            await Click("Start from:");
            await Click(script.Id);
        }
        else
        {
            foreach (var _ in (await Look()).Seed!) await Click("Delete");
            foreach (var digit in $"{script.Seed}") await Click($"{digit}");
        }
        await Click("Start battle");
        await SkipEvents();
    }

    public async Task SkipEvents()
    {
        while ((await Look()).Step == "Watching") await Click("Skip to end");
    }

    public async Task EndTurn()
    {
        var seen = Pointing ? await Click("End turn") : await Press("EndTurn");
        if (seen.Labels.Contains("End turn now")) await Click("End turn now");
        await SkipEvents();
    }

    /// <summary>Play one action. Before an attack, open its forecast, take the move back and do it again, as A8 asks.</summary>
    private async Task Act(BattleAction action, Battle battle)
    {
        if (action.Do == ActionKind.EndPhase)
        {
            await EndTurn();
            return;
        }
        await Choose(battle.Units.Single(u => u.Unit.Id == action.Unit).Tile);
        await Choose(action.To!.Value);
        if (action.Do == ActionKind.Attack)
        {
            var target = "Attack " + battle.Units.Single(u => u.Unit.Id == action.Target).Unit.Name;
            Assert.Contains("Hit chance", (await Click(target)).Text);
            await Click("Back");
            await Click("Cancel move");
            await Choose(action.To.Value);
            await Click(target);
        }
        await Click($"{action.Do}");
        await SkipEvents();
    }

    /// <summary>Play some of a script. A second battle follows along, only to know where units are and what they are called.</summary>
    public async Task Play(Script script, int from = 0, int to = int.MaxValue)
    {
        var battle = new Battle(PackFile.Open(Shared.PackText).Pack!, script.Seed, script.Setup);
        foreach (var (i, action) in script.Actions.Index())
        {
            if (i >= from && i < to) await Act(action, battle);
            battle.Submit(action);
        }
    }

    /// <summary>Press Save log and read the file that the browser downloaded.</summary>
    public async Task<string> SaveLog()
    {
        if (!(await Look()).Labels.Contains("Save log"))
        {
            if (Pointing) await Click("Menu");
            else await Press("Menu");
        }
        await Click("Save log");
        await WaitFor(s => s.Text.Contains("to your downloads"), "the app to say where the log went");
        var waited = Stopwatch.StartNew();
        string[] files;
        while ((files = Directory.GetFiles(_downloads, "*.json")).Length == 0)
        {
            Assert.True(waited.ElapsedMilliseconds < 10_000, "No file was downloaded.");
            await Task.Delay(20);
        }
        return await File.ReadAllTextAsync(files.Single());
    }

    /// <summary>U1: every button is wholly inside the safe part of the window, and buttons and tiles are large enough.</summary>
    public async Task NothingIsCutOff(int side = 0, int bottom = 0)
    {
        var seen = await Look();
        foreach (var item in seen.Items.Where(i => i.Box[2] > 0 && i.Button))
        {
            var (x, y, w, h) = (item.Box[0], item.Box[1], item.Box[2], item.Box[3]);
            Assert.True(x >= side - 1 && y >= -1 && x + w <= seen.Width - side + 1 && y + h <= seen.Height - bottom + 1,
                $"'{item.Text}' at {string.Join(", ", item.Box)} is cut off in {seen.Width} by {seen.Height}.");
            Assert.True(h >= 44, $"'{item.Text}' is too small to touch.");
        }
        if (seen.Tile is { } tile) Assert.True(tile >= 44, $"Tiles are only {tile} wide.");
    }

    /// <summary>Keep a picture when PROMETHEUS_SCREENSHOTS names a folder, for a person to look at.</summary>
    public async Task Capture(string name)
    {
        if (Environment.GetEnvironmentVariable("PROMETHEUS_SCREENSHOTS") is not { Length: > 0 } folder) return;
        await Run("new Promise(done => setTimeout(() => requestAnimationFrame(() => requestAnimationFrame(done)), 100)).then(() => true)");
        var picture = await Send("Page.captureScreenshot", new { format = "png" });
        Directory.CreateDirectory(folder);
        await File.WriteAllBytesAsync(Path.Combine(folder, $"browser-{name}.png"), Convert.FromBase64String((string)picture["data"]!));
    }
}
