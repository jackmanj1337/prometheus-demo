using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using Avalonia.Threading;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player;

/// <summary>The whole player app: what has been chosen, the screen being shown, and the gamepad.</summary>
public sealed class PlayerView : UserControl
{
    private static readonly FilePickerFileType JsonFiles = new("JSON files") { Patterns = ["*.json"], MimeTypes = ["application/json"] };

    private readonly Platform _platform;
    private readonly PadReader _pad = new();
    private readonly Stopwatch _time = Stopwatch.StartNew();
    private readonly DispatcherTimer _padClock = new() { Interval = TimeSpan.FromMilliseconds(16) };
    private readonly Dictionary<int, Skin> _skins = [];
    private int _skin;

    public PlayerView(Platform platform)
    {
        _platform = platform;
        Seed = platform.Seed;
        PickPack = PickFile;
        _padClock.Tick += (_, _) => ReadPad();
        Kept = LoadKept();
        ShowStart();
        if (platform.Pack is var (name, text)) Open(name, text);
    }

    /// <summary>The open pack and any problems that stop it being played.</summary>
    public PackCheck Check { get; private set; } = PackFile.Open(SuppliedContent.ReferencePackText);
    public long Seed { get; private set; }
    /// <summary>A test start, or null for the pack's own.</summary>
    public Script? From { get; set; }

    /// <summary>The battle that can be continued.</summary>
    public KeptBattle? Kept { get; private set; }

    public string SkinName => SuppliedContent.Skins[_skin].Name;
    public string SkinNote => string.Join("\n", Skin.Missing(Check.Pack!));
    private Skin Skin => _skins.TryGetValue(_skin, out var skin) ? skin : _skins[_skin] = SuppliedContent.Skins[_skin].Load();

    /// <summary>Ask for a pack file and read it. Tests replace this.</summary>
    public Func<Task<(string Name, string Text)?>> PickPack { get; set; }

    private StartView? StartScreen => Content as StartView;

    public async Task OpenAsync()
    {
        try
        {
            if (await PickPack() is var (name, text)) Open(name, text);
        }
        catch (Exception problem)
        {
            StartScreen?.Show($"That file could not be read. {problem.Message}");
        }
    }

    /// <summary>A pack that cannot open leaves the current one in place.</summary>
    public void Open(string name, string text)
    {
        var check = PackFile.Open(text);
        if (check.Pack is null)
        {
            var problem = check.Problems[0];
            StartScreen?.Show($"{name} cannot open. {(problem.At.Length > 0 ? $"Problem at {problem.At}: " : "")}{problem.Explain()} "
                + "The pack you already had open is unchanged.");
            return;
        }
        (Check, From) = (check, null);
        StartScreen?.Show();
    }

    public void NextSkin()
    {
        _skin = (_skin + 1) % SuppliedContent.Skins.Count;
        if (Content is BattleView battle) (battle.Skin, battle.Note) = (Skin, SkinNote);
    }

    public void Start(long seed)
    {
        Seed = seed;
        BattleView battle;
        try
        {
            battle = new BattleView(Check.Pack!, seed, From?.Setup);
        }
        catch (OverflowException)
        {
            StartScreen?.Show("This pack cannot be played because a number in it is too large.");
            return;
        }
        catch (ArgumentException)
        {
            StartScreen?.Show("This test start needs a unit that the pack does not have.");
            return;
        }
        Show(battle);
    }

    /// <summary>Go on from the last committed action of the kept battle.</summary>
    public void Continue()
    {
        if (Kept is not { } kept) return;
        BattleView battle;
        try
        {
            battle = new BattleView(kept.Pack, kept.Seed, kept.Setup, kept.Actions);
        }
        catch (Exception) // Whatever is wrong with it, a new battle can still be played.
        {
            Kept = null;
            StartScreen?.Show("The kept battle could not be continued.");
            return;
        }
        (Check, From, Seed) = (new PackCheck(kept.Pack, []), null, kept.Seed);
        Show(battle);
    }

    private void Show(BattleView battle)
    {
        (battle.Skin, battle.Note) = (Skin, SkinNote);
        battle.MenuEntries =
        [
            new MenuEntry(() => $"Skin: {SkinName}", NextSkin),
            new MenuEntry(() => "New battle", () => battle.Leave("Leave this battle?", "Leave", ShowStart)),
        ];
        battle.Committed += () => Keep(battle);
        battle.SaveLog += async log => battle.Tell(await SaveAsync(battle.Session.Seed, log));
        Switch(battle);
    }

    private KeptBattle? LoadKept()
    {
        try
        {
            return _platform.LoadBattle() is { } text ? Json.ReadKeptBattle(text) : null;
        }
        catch (Exception)
        {
            return null; // Unreadable or out of reach. A new battle can still be played.
        }
    }

    private void Keep(BattleView battle)
    {
        if (_platform.KeepBattle is not { } keep) return;
        var session = battle.Session;
        Kept = new KeptBattle(session.Pack, session.Seed, [.. session.Actions], session.Setup);
        try
        {
            keep(Json.Write(Kept));
        }
        catch (Exception problem)
        {
            battle.Tell($"This battle could not be kept for later. {problem.Message}");
        }
    }

    private void ShowStart() => Switch(new StartView(this));

    /// <summary>Change screens without making the person pick up their device again.</summary>
    private void Switch(CommandPage page)
    {
        if (Content is CommandPage old) page.Use(old.Device);
        Content = page;
    }

    private async Task<string> SaveAsync(long seed, string log)
    {
        var id = string.Concat(Check.Pack!.Id.Select(c => char.IsAsciiLetterOrDigit(c) || c is '_' or '-' ? c : '-'));
        try
        {
            return $"Saved {await _platform.SaveLog($"{id}-seed{seed}-{DateTime.Now:yyyyMMdd-HHmmss}.json", log)}";
        }
        catch (Exception problem)
        {
            return $"The log could not be saved. {problem.Message}";
        }
    }

    private async Task<(string, string)?> PickFile()
    {
        var files = await TopLevel.GetTopLevel(this)!.StorageProvider
            .OpenFilePickerAsync(new FilePickerOpenOptions { Title = "Open a pack", FileTypeFilter = [JsonFiles] });
        if (files.Count == 0) return null;
        using var reader = new StreamReader(await files[0].OpenReadAsync());
        return (files[0].Name, await reader.ReadToEndAsync());
    }

    private void ReadPad()
    {
        // Buttons pressed for another window are not for this one.
        var state = TopLevel.GetTopLevel(this) is Window { IsActive: false } ? null : _platform.ReadPad();
        foreach (var command in _pad.Read(state, _time.Elapsed)) (Content as CommandPage)?.Send(command, Device.Gamepad);
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        // Shows beside a phone's notch, where the app puts nothing.
        if (TopLevel.GetTopLevel(this) is { } top) top.Background = new SolidColorBrush(Color.Parse("#1B1F24"));
        _padClock.Start();
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnDetachedFromVisualTree(e);
        _padClock.Stop();
    }
}
