using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Input;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Prometheus.Presentation;
using Prometheus.Simulation;

[assembly: AvaloniaTestApplication(typeof(Prometheus.Player.Tests.TestApp))]

namespace Prometheus.Player.Tests;

public static class TestApp
{
    public static AppBuilder BuildAvaloniaApp() => AppBuilder.Configure<App>()
        .UseSkia().WithInterFont().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false });
}

public enum Hand { Mouse, Touch, Gamepad, Keyboard }

/// <summary>Where a battle is kept for later, as a browser would. It outlives a screen.</summary>
internal sealed class Kept
{
    public string? Text { get; set; }
    public bool Full { get; init; }
    public void Keep(string text) => Text = Full ? throw new IOException("There is no room.") : text;
}

/// <summary>
/// Uses the real window with simulated input from one device at a time, finding controls by what they say. Only the
/// device in <see cref="Hand"/> is ever used, so a battle finished here was finished with that device alone.
/// </summary>
internal sealed class Screen : IDisposable
{
    private static readonly Dictionary<Command, (PadButtons Pad, Key Key)> Presses = new()
    {
        [Command.Up] = (PadButtons.Up, Key.Up), [Command.Down] = (PadButtons.Down, Key.Down),
        [Command.Left] = (PadButtons.Left, Key.Left), [Command.Right] = (PadButtons.Right, Key.Right),
        [Command.Confirm] = (PadButtons.A, Key.Enter), [Command.Back] = (PadButtons.B, Key.Escape),
        [Command.EndTurn] = (PadButtons.Y, Key.E), [Command.Menu] = (PadButtons.Start, Key.M),
        [Command.Next] = (PadButtons.RightShoulder, Key.Tab), [Command.Previous] = (PadButtons.LeftShoulder, Key.None),
    };

    private readonly string _folder = Directory.CreateTempSubdirectory("prometheus-player-").FullName;
    private PadButtons _held;
    private long _padReads;

    public Screen(Hand hand = Hand.Mouse, int width = 1280, int height = 800, (string, string)? pack = null, Kept? kept = null)
    {
        Hand = hand;
        Player = new PlayerView(new Platform
        {
            ReadPad = () => { _padReads++; return new PadState(_held); },
            SaveLog = async (name, text) =>
            {
                SavedAs = Path.Combine(_folder, name);
                await File.WriteAllTextAsync(SavedAs, text);
                return SavedAs;
            },
            Pack = pack,
            LoadBattle = () => kept?.Text,
            KeepBattle = kept is null ? null : kept.Keep,
        });
        Window = new Window { Width = width, Height = height, Content = Player };
        Window.Show();
        Window.Activate();
        Settle();
    }

    public Hand Hand { get; set; }
    public PlayerView Player { get; }
    public Window Window { get; }
    public string? SavedAs { get; private set; }

    public BattleSession Session => ((BattleView)Player.Content!).Session;
    public BoardView Board => All<BoardView>().Single();
    private bool Pointing => Hand is Hand.Mouse or Hand.Touch;

    public void Dispose()
    {
        Window.Close();
        Directory.Delete(_folder, recursive: true);
    }

    public static string Shared(params string[] parts)
    {
        for (var folder = new DirectoryInfo(AppContext.BaseDirectory); folder is not null; folder = folder.Parent)
            if (Directory.Exists(Path.Combine(folder.FullName, "milestone-0")))
                return Path.Combine([folder.FullName, "milestone-0", .. parts]);
        throw new DirectoryNotFoundException("Run the tests from inside the repository.");
    }

    public static IReadOnlyList<Script> Scripts { get; } = Json.ReadScripts(File.ReadAllText(Shared("action-scripts.json")));

    public static Script Script(string id) => Scripts.Single(s => s.Id == id);

    public static void Settle()
    {
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        Dispatcher.UIThread.RunJobs();
    }

    public IEnumerable<T> All<T>() where T : Control => Window.GetVisualDescendants().OfType<T>().Where(c => c.IsEffectivelyVisible);

    public string Text => string.Join("\n", All<TextBlock>().Select(t => t.Text));

    private IEnumerable<Button> Buttons => All<Button>().Where(b => b.FindAncestorOfType<TextBox>() is null && Label(b).Length > 0);

    /// <summary>What the visible buttons say.</summary>
    public IReadOnlyList<string> Labels => Buttons.Select(Label).ToList();

    private static string Label(Button button) => button.Content as string ?? (button.Content as TextBlock)?.Text ?? "";

    private Point Middle(Control control) =>
        control.TranslatePoint(new Point(control.Bounds.Width / 2, control.Bounds.Height / 2), Window)!.Value;

    /// <summary>Press a button by its label, or by the start of one.</summary>
    public void Press(string label)
    {
        Settle();
        var button = Buttons.FirstOrDefault(b => Label(b) == label)
            ?? Buttons.FirstOrDefault(b => Label(b).StartsWith(label, StringComparison.Ordinal))
            ?? throw new InvalidOperationException($"No button says '{label}'. Buttons: {string.Join(", ", Labels)}");
        Assert.True(button.IsEffectivelyEnabled, $"{label} is disabled.");
        if (Pointing)
        {
            button.BringIntoView();
            Settle();
            Tap(Middle(button));
            return;
        }
        if (Player.Content is BattleView { Session.Step: PlayStep.Watching } && label is "Next" or "Skip to end")
        {
            Send(label == "Next" ? Command.Confirm : Command.Back); // While watching, buttons of their own.
            return;
        }
        for (var steps = 0; !button.IsFocused; steps++)
        {
            Assert.True(steps < 40, $"Could not get to '{label}'. Buttons: {string.Join(", ", Labels)}");
            var from = Buttons.FirstOrDefault(b => b.IsFocused);
            var (to, at) = (Middle(button), from is null ? default : Middle(from));
            var (across, down) = (to.X - at.X, to.Y - at.Y);
            Send(Math.Abs(down) > 8 ? down > 0 ? Command.Down : Command.Up : across > 0 ? Command.Right : Command.Left);
        }
        Send(Command.Confirm);
    }

    /// <summary>Choose a tile, moving the cursor there first when there is no pointer.</summary>
    public void Choose(Tile tile)
    {
        Settle();
        if (Pointing)
        {
            Tap(Board.TranslatePoint(Board.CentreOf(tile), Window)!.Value);
            return;
        }
        for (var steps = 0; Board.Scene!.Cursor is { } at && at != tile; steps++)
        {
            Assert.True(steps < 40, $"The cursor is stuck at {at} on the way to {tile}.");
            Send(at.Column < tile.Column ? Command.Right : at.Column > tile.Column ? Command.Left
                : at.Row < tile.Row ? Command.Down : Command.Up);
        }
        Send(Command.Confirm);
    }

    private void Tap(Point point)
    {
        Assert.True(new Rect(Window.ClientSize).Contains(point), $"{point} is outside the window.");
        if (Hand == Hand.Touch) Window.TouchEnd(Window.TouchBegin(point), point);
        else
        {
            Window.MouseMove(point);
            Window.MouseDown(point, MouseButton.Left);
            Window.MouseUp(point, MouseButton.Left);
        }
        Settle();
    }

    /// <summary>Press and release one button of the gamepad or keyboard.</summary>
    public void Send(Command command)
    {
        Assert.False(Pointing, "A pointer has no commands.");
        var (pad, key) = Presses[command];
        if (Hand == Hand.Gamepad)
        {
            Hold(pad);
            Hold(PadButtons.None);
            return;
        }
        Window.KeyPress(key, RawInputModifiers.None, PhysicalKey.None, null);
        Window.KeyRelease(key, RawInputModifiers.None, PhysicalKey.None, null);
        Settle();
    }

    /// <summary>Keep a gamepad state until the app has read it.</summary>
    private void Hold(PadButtons buttons)
    {
        _held = buttons;
        var (wanted, waited) = (_padReads + 1, Stopwatch.StartNew());
        while (_padReads < wanted)
        {
            Assert.True(waited.ElapsedMilliseconds < 5000, $"The app has stopped reading the gamepad. Window active: {Window.IsActive}, reads: {_padReads}");
            // Timers only run inside a real message loop, so run one for a moment.
            using var moment = new CancellationTokenSource(5);
            Dispatcher.UIThread.MainLoop(moment.Token);
        }
        Settle();
    }

    /// <summary>Start a script's battle from the start screen, using the digits and list on it.</summary>
    public void Begin(Script script)
    {
        if (script.Setup is not null)
        {
            Press("Start from:");
            Press(script.Id);
        }
        else
        {
            foreach (var _ in All<TextBox>().Single().Text!) Press("Delete");
            foreach (var digit in $"{script.Seed}") Press($"{digit}");
        }
        Press("Start battle");
        SkipEvents();
    }

    /// <summary>Start from the beginning with a seed.</summary>
    public void Begin(long seed) => Begin(new Script("", seed, []));

    /// <summary>Stop watching and go to the next decision.</summary>
    public void SkipEvents()
    {
        Settle();
        if (Session.Step == PlayStep.Watching) Press("Skip to end");
    }

    /// <summary>End the turn, confirming if asked. What the enemy does is left to be watched.</summary>
    public void EndTurn()
    {
        if (Pointing) Press("End turn");
        else Send(Command.EndTurn);
        if (Labels.Contains("End turn now")) Press("End turn now");
    }

    public void OpenMenu()
    {
        if (Pointing) Press("Menu");
        else Send(Command.Menu);
    }

    /// <summary>Play one action. Before an attack, open its forecast, go all the way back and do it again, as A8 asks.</summary>
    public void Act(BattleAction action)
    {
        if (action.Do == ActionKind.EndPhase)
        {
            EndTurn();
            SkipEvents();
            return;
        }
        var units = Session.Battle.Units;
        var unit = units.Single(u => u.Unit.Id == action.Unit);
        Choose(unit.Tile);
        Choose(action.To!.Value);
        if (action.Do != ActionKind.Attack)
        {
            Press(action.Do == ActionKind.Seize ? "Seize" : "Wait");
            SkipEvents();
            return;
        }
        var target = "Attack " + units.Single(u => u.Unit.Id == action.Target).Unit.Name;
        var before = Session.Battle.Events.Count;
        Tile Shown() => Board.Scene!.Units.Single(u => u.Sprite == unit.Unit.Sprite).Tile;
        Press(target);
        Assert.Equal(PlayStep.Forecast, Session.Step);
        Assert.Contains("Hit chance", Text);
        Assert.Equal(action.To, Shown());
        Press("Back");
        Press("Cancel move");
        Assert.Equal(unit.Tile, Shown());
        Assert.Equal(before, Session.Battle.Events.Count);
        Choose(action.To.Value);
        Press(target);
        Press("Attack");
        SkipEvents();
    }

    /// <summary>Save through the interface, wait to be told where it went, and read that file.</summary>
    public string SaveLog()
    {
        if (!Labels.Contains("Save log")) OpenMenu();
        Press("Save log");
        for (var i = 0; i < 400 && !Text.Contains("Saved "); i++)
        {
            Thread.Sleep(5);
            Settle();
        }
        Assert.Contains("Saved ", Text);
        return File.ReadAllText(SavedAs!);
    }

    /// <summary>Save what is on screen when PROMETHEUS_SCREENSHOTS names a folder, for a person to look at.</summary>
    public void Capture(string name)
    {
        Settle();
        Settle(); // Scrolling to the end of the log waits for a first layout.
        var frame = Window.CaptureRenderedFrame();
        Assert.NotNull(frame);
        if (Environment.GetEnvironmentVariable("PROMETHEUS_SCREENSHOTS") is not { Length: > 0 } folder) return;
        Directory.CreateDirectory(folder);
        frame.Save(Path.Combine(folder, $"player-{(int)Window.Width}-{name}.png"), new PngBitmapEncoderOptions());
    }

    /// <summary>U1: every visible word, button and tile is wholly on screen and large enough. Only the log may scroll.</summary>
    public void NothingIsCutOff()
    {
        Settle();
        var controls = All<TextBlock>().Where(t => t.Name != "LogText" && t.FindAncestorOfType<TextBox>() is null).Concat<Control>(Buttons);
        foreach (var control in controls.Where(c => c.Bounds is { Width: > 0, Height: > 0 }))
        {
            var what = control is Button button ? Label(button) : ((TextBlock)control).Text;
            if (control is Button) Assert.True(control.Bounds.Height >= 44, $"'{what}' is too small to touch.");
            for (var around = control.GetVisualParent(); around is not null; around = around.GetVisualParent())
            {
                if (!around.ClipToBounds && around != Window) continue;
                var box = new Rect(control.TranslatePoint(default, around)!.Value, control.Bounds.Size);
                Assert.True(new Rect(around.Bounds.Size).Inflate(1).Contains(box),
                    $"'{what}' at {box} is cut off by {around.GetType().Name} of {around.Bounds.Size}.");
            }
        }
        if (All<BoardView>().FirstOrDefault() is not { } board) return;
        var (first, last) = (board.CentreOf(new Tile(0, 0)), board.CentreOf(new Tile(7, 7)));
        var tile = (last.X - first.X) / 7;
        Assert.True(tile >= 44, $"Tiles are only {tile} wide.");
        Assert.True(new Rect(board.Bounds.Size).Inflate(0.5).Contains(new Rect(first, last).Inflate(tile / 2)), "The map is cut off.");
    }
}
