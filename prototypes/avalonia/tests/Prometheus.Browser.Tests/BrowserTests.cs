using System.Text.Json;
using Prometheus.Simulation;
using Json = Prometheus.Simulation.Json;

namespace Prometheus.Browser.Tests;

/// <summary>One browser and one server for all tests. Each test opens a new tab.</summary>
public sealed class Running : IAsyncLifetime
{
    internal Site Site { get; } = new();
    internal WebBrowser Browser { get; private set; } = null!;

    public async ValueTask InitializeAsync()
    {
        Browser = await WebBrowser.Start(Directory.CreateTempSubdirectory("prometheus-browser-").FullName);
        Console.WriteLine($"Testing in {await Browser.Version()}");
    }

    public async ValueTask DisposeAsync()
    {
        await Browser.DisposeAsync();
        Site.Dispose();
    }
}

public sealed class BrowserTests(Running running) : IClassFixture<Running>
{
    private static readonly Pack Reference = PackFile.Open(Shared.PackText).Pack!;
    private static readonly IReadOnlyList<Script> Scripts = Json.ReadScripts(Shared.ScriptsText);
    private static readonly Script Full = Scripts.Single(s => s.Id == "FULL_win_from_start");

    private static string Expected(Script script) => Json.Write(script.Play(Reference));

    private Task<PageScreen> Open(Hand hand, int width, int height, double scale = 1, int side = 0, int bottom = 0) =>
        PageScreen.Open(running.Browser, running.Site.Address, hand, width, height, scale, side, bottom);

    /// <summary>Keep a log for check.py, which compares it with the shared answers.</summary>
    private static async Task Keep(string folder, string id, string log)
    {
        if (Environment.GetEnvironmentVariable("PROMETHEUS_BROWSER_LOGS") is not { Length: > 0 } root) return;
        Directory.CreateDirectory(Path.Combine(root, folder));
        await File.WriteAllTextAsync(Path.Combine(root, folder, id + ".json"), log);
    }

    [Theory]
    [InlineData(Hand.Mouse, 1280, 800)]
    [InlineData(Hand.Touch, 844, 390)]
    [InlineData(Hand.Gamepad, 1280, 800)]
    [InlineData(Hand.Keyboard, 844, 390)]
    public async Task U4_and_A8_the_full_battle_by_one_device_alone_gives_the_expected_log(Hand hand, int width, int height)
    {
        var screen = await Open(hand, width, height);
        await screen.Begin(Full);
        await screen.Play(Full);
        Assert.Contains("VICTORY", (await screen.Look()).Text);
        await screen.Capture($"{width}-won-by-{hand}");
        Assert.Equal(Expected(Full), await screen.SaveLog());
    }

    /// <summary>Every script that a person could play, since the menus never offer an illegal action.</summary>
    [Fact]
    public async Task U4_every_legal_script_played_by_touch_gives_the_runners_log()
    {
        var played = 0;
        foreach (var script in Scripts)
        {
            var expected = script.Play(Reference);
            if (expected.Rejected.Count > 0) continue;
            var screen = await Open(Hand.Touch, 844, 390, scale: 3);
            await screen.Begin(script);
            await screen.Play(script);
            var log = await screen.SaveLog();
            Assert.Equal(Json.Write(expected), log);
            await Keep("played", script.Id, log);
            played++;
        }
        Assert.Equal(16, played);
    }

    /// <summary>All of them, with the illegal actions too, given straight to the rules in the page.</summary>
    [Fact]
    public async Task U4_the_rules_in_the_page_give_every_runner_log()
    {
        var screen = await Open(Hand.Mouse, 1280, 800);
        var (pack, scripts) = (JsonSerializer.Serialize(Shared.PackText), JsonSerializer.Serialize(Shared.ScriptsText));
        foreach (var script in Scripts)
        {
            var log = (string)(await screen.Run($"prometheus.RunScript({pack}, {scripts}, '{script.Id}')"))!;
            Assert.Equal(Expected(script), log);
            await Keep("rules", script.Id, log);
        }
    }

    /// <summary>Walk through every kind of screen at both sizes, and on a phone with a notch.</summary>
    [Theory]
    [InlineData("1280", Hand.Mouse, 1280, 800, 1.0, 0, 0)]
    [InlineData("844", Hand.Touch, 844, 390, 3.0, 0, 0)]
    [InlineData("844-notch", Hand.Touch, 844, 390, 3.0, 47, 21)]
    [InlineData("upright", Hand.Touch, 390, 844, 3.0, 0, 34)]
    public async Task U1_no_button_is_cut_off(string name, Hand hand, int width, int height, double scale, int side, int bottom)
    {
        var screen = await Open(hand, width, height, scale, side, bottom);
        async Task Look(string what)
        {
            await screen.Capture($"{name}-{what}");
            await screen.NothingIsCutOff(side, bottom);
        }
        await Look("start");
        await screen.Click("Start battle");
        await screen.SkipEvents();
        await Look("pick-unit");
        await screen.Choose(new Tile(1, 6));
        await Look("pick-tile");
        await screen.Choose(new Tile(3, 4));
        await Look("pick-action");
        await screen.Click("Attack Lancer");
        await Look("forecast");
        await screen.Click("Attack");
        await Look("strike");
        await screen.SkipEvents();
        await screen.Click("Menu");
        await Look("menu");
        await screen.Click("Back to battle");
        await screen.Click("End turn");
        await Look("end-turn");
    }

    [Fact]
    public async Task L1_the_skin_can_change_during_a_battle()
    {
        var screen = await Open(Hand.Mouse, 1280, 800);
        await screen.Begin(Full);
        foreach (var skin in (string[])["alternate", "missing-image"])
        {
            await screen.Click("Menu");
            var seen = await screen.Click("Skin:");
            Assert.Contains($"Skin: {skin}", seen.Labels);
            Assert.Equal(skin == "missing-image", seen.Text.Contains("could not be loaded"));
            await screen.Click("Back to battle");
            await screen.Capture($"1280-skin-{skin}");
        }
        await screen.Play(Full);
        Assert.Equal(Expected(Full), await screen.SaveLog());
    }

    /// <summary>Windows often shows everything at 125 percent. Here the browser itself does, with nothing imitated.</summary>
    [Fact]
    public async Task U1_a_press_lands_where_it_should_on_a_scaled_display()
    {
        await using var browser = await WebBrowser.Start(Directory.CreateTempSubdirectory("prometheus-scaled-").FullName, display: 1.25);
        var screen = await PageScreen.Open(browser, running.Site.Address, Hand.Mouse, 1280, 800, scale: 0);
        var seen = await screen.Look();
        Assert.Equal((1280, 800), (seen.Width, seen.Height));
        await screen.Begin(Full);
        await screen.Play(Full);
        Assert.Equal(Expected(Full), await screen.SaveLog());
    }

    /// <summary>Not a check. Writes how long starting takes, how much is downloaded and how much memory a battle uses.</summary>
    [Fact]
    public async Task Measure_starting_and_memory()
    {
        List<string> lines = [];
        using var site = new Site();
        foreach (var slower in (double[])[1, 4])
        {
            await using var browser = await WebBrowser.Start(Directory.CreateTempSubdirectory("prometheus-measure-").FullName);
            foreach (var visit in (string[])["first visit", "second visit"])
            {
                var screen = await PageScreen.Open(browser, site.Address, Hand.Touch, 844, 390, 3, slower: slower);
                await screen.Run("navigator.serviceWorker.ready.then(() => true)");
                var milliseconds = (double)(await screen.Run("performance.getEntriesByName('started')[0].startTime"))!;
                var bytes = (double)(await screen.Run("performance.getEntriesByType('resource').reduce((sum, r) => sum + r.transferSize, 0)"))!;
                lines.Add($"Processor slowed {slower} times, {visit}: started in {milliseconds:0} ms, downloaded {bytes / 1e6:0.0} MB");
                if (visit == "second visit")
                {
                    await screen.Begin(Full);
                    await screen.EndTurn();
                    lines.Add($"Private memory of the page during a battle: {await browser.PageMemory()} MB");
                }
                await screen.Close();
            }
        }
        await Keep("measured", "starting", string.Join("\n", lines));
    }

    /// <summary>U5 without an iPhone: play, close the browser, stop the server, open it again and finish the battle.</summary>
    [Fact]
    public async Task U5_a_battle_goes_on_offline_after_closing_the_browser()
    {
        var profile = Directory.CreateTempSubdirectory("prometheus-offline-").FullName;
        var half = Full.Actions.Count / 2;
        Uri address;
        using (var site = new Site())
        {
            address = site.Address;
            await using var browser = await WebBrowser.Start(profile);
            var screen = await PageScreen.Open(browser, address, Hand.Touch, 844, 390, 3);
            await screen.Run("navigator.serviceWorker.ready.then(() => true)"); // Every file is kept.
            await screen.Begin(Full);
            await screen.Play(Full, 0, half);
        }
        await using var again = await WebBrowser.Start(profile);
        var offline = await PageScreen.Open(again, address, Hand.Touch, 844, 390, 3);
        await offline.Capture("844-continue");
        await offline.NothingIsCutOff();
        await offline.Click("Continue battle");
        await offline.Play(Full, half);
        Assert.Contains("VICTORY", (await offline.Look()).Text);
        Assert.Equal(Expected(Full), await offline.SaveLog());
    }
}
