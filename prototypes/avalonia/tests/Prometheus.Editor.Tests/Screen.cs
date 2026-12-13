using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Input;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Prometheus.Presentation;
using Prometheus.Simulation;

[assembly: AvaloniaTestApplication(typeof(Prometheus.Editor.Tests.TestApp))]

namespace Prometheus.Editor.Tests;

public static class TestApp
{
    public static AppBuilder BuildAvaloniaApp() => AppBuilder.Configure<App>()
        .UseSkia().WithInterFont().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false });
}

/// <summary>Uses the real window as a person would: by pointer and keyboard, finding controls by what they say.</summary>
internal sealed class Screen : IDisposable
{
    private readonly string _folder = Directory.CreateTempSubdirectory("prometheus-editor-").FullName;

    public Screen()
    {
        Window = new MainWindow { PickOpen = _ => Task.FromResult(NextFile), PickSave = (_, _) => Task.FromResult(NextFile) };
        Window.Show();
        Settle();
    }

    public MainWindow Window { get; }
    public WorkingCopy Copy => Window.Copy;

    /// <summary>The answer to the next file dialog. Null means it was cancelled.</summary>
    public string? NextFile { get; set; }

    public static string Shared(params string[] parts)
    {
        for (var folder = new DirectoryInfo(AppContext.BaseDirectory); folder is not null; folder = folder.Parent)
            if (Directory.Exists(Path.Combine(folder.FullName, "milestone-0")))
                return Path.Combine([folder.FullName, "milestone-0", .. parts]);
        throw new DirectoryNotFoundException("Run the tests from inside the repository.");
    }

    public string Temp(string name) => Path.Combine(_folder, name);

    public void Dispose()
    {
        // Leave nothing unsaved, or the window would ask about it.
        if (Window.IsVisible)
        {
            Copy.Save(Temp("at-the-end.json"));
            Window.Close();
        }
        Directory.Delete(_folder, recursive: true);
    }

    /// <summary>Finish waiting work and draw, so that the next press lands on what is really there.</summary>
    public static void Settle()
    {
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        Dispatcher.UIThread.RunJobs();
    }

    public IEnumerable<T> All<T>() where T : Control => Window.GetVisualDescendants().OfType<T>().Where(c => c.IsEffectivelyVisible);

    /// <summary>All text that can be seen, for checking what a person is told.</summary>
    public string Text => string.Join("\n", All<TextBlock>().Select(t => t.Text));

    public BoardView Board => All<BoardView>().Single();

    /// <summary>A control by its label, or by the text on it.</summary>
    public T Find<T>(string label) where T : Control =>
        All<T>().FirstOrDefault(c => AutomationProperties.GetName(c) == label || c is ContentControl { Content: string text } && text == label
            || c.GetVisualDescendants().OfType<TextBlock>().Any(t => t.Text?.StartsWith(label, StringComparison.Ordinal) == true))
        ?? throw new InvalidOperationException($"No {typeof(T).Name} says '{label}'. Visible text:\n{Text}");

    public void Click(string label) => Click(Find<Button>(label));

    public void PickTool(string label) => Click(Find<RadioButton>(label));

    public void Click(Control control)
    {
        control.BringIntoView();
        Settle();
        var point = control.TranslatePoint(new Point(Math.Min(control.Bounds.Width / 2, 20), control.Bounds.Height / 2), Window)!.Value;
        Assert.True(new Rect(Window.ClientSize).Contains(point), $"{control} is outside the window.");
        Window.MouseDown(point, MouseButton.Left);
        Window.MouseUp(point, MouseButton.Left);
        Dispatcher.UIThread.RunJobs();
    }

    public void ClickTile(int column, int row) => Drag((column, row));

    /// <summary>Press on the first tile, pass straight to each of the others, and release on the last.</summary>
    public void Drag(params (int Column, int Row)[] tiles)
    {
        Settle();
        var points = tiles.Select(t => Board.TranslatePoint(Board.CentreOf(new Tile(t.Column, t.Row)), Window)!.Value).ToList();
        Window.MouseMove(points[0]);
        Window.MouseDown(points[0], MouseButton.Left);
        foreach (var point in points[1..]) Window.MouseMove(point);
        Window.MouseUp(points[^1], MouseButton.Left);
        Dispatcher.UIThread.RunJobs();
    }

    /// <summary>Click into a box, select all of it and type, one character at a time.</summary>
    public void Type(string label, string text)
    {
        Click(Find<TextBox>(label));
        Press(Key.A, RawInputModifiers.Control);
        foreach (var character in text) Window.KeyTextInput($"{character}");
        if (text.Length == 0) Press(Key.Back);
        Settle();
    }

    /// <summary>In the preview, stop watching and go to the next decision.</summary>
    public void SkipEvents()
    {
        Settle();
        if (All<Button>().Any(b => b.Content is TextBlock { Text: "Skip to end" })) Click("Skip to end");
    }

    /// <summary>End the turn, confirming if somebody can still act, and skip what the enemy does.</summary>
    public void EndTurn()
    {
        Click("End turn");
        Settle();
        if (All<Button>().Any(b => b.Content is TextBlock { Text: "End turn now" })) Click("End turn now");
        SkipEvents();
    }

    public void Press(Key key, RawInputModifiers modifiers = RawInputModifiers.None)
    {
        Window.KeyPress(key, modifiers, PhysicalKey.None, null);
        Window.KeyRelease(key, modifiers, PhysicalKey.None, null);
        Settle();
    }

    public void Choose(string label, string option)
    {
        Find<ComboBox>(label).SelectedItem = option;
        Settle();
    }

    /// <summary>Save what is on screen when PROMETHEUS_SCREENSHOTS names a folder, for a person to look at.</summary>
    public void Capture(string name)
    {
        Settle();
        var frame = Window.CaptureRenderedFrame();
        Assert.NotNull(frame);
        if (Environment.GetEnvironmentVariable("PROMETHEUS_SCREENSHOTS") is not { Length: > 0 } folder) return;
        Directory.CreateDirectory(folder);
        frame.Save(Path.Combine(folder, name + ".png"), new PngBitmapEncoderOptions());
    }
}
