using System.Text;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Platform.Storage;
using Prometheus.Presentation;

namespace Prometheus.Editor;

/// <summary>Files, undo, skins, and switching between the editor and the battle preview.</summary>
public sealed partial class MainWindow : Window
{
    private static readonly FilePickerFileType JsonFiles = new("JSON files") { Patterns = ["*.json"] };

    private readonly List<string> _skinFiles = [.. SuppliedContent.SkinFiles()];
    private readonly EditorView _editor;
    private PreviewView? _preview;
    private Skin? _skin;
    private string? _skinFile;
    private bool _showingSkins;
    private long _seed = 1;
    private bool _mayClose;
    private TaskCompletionSource<string?>? _question;

    public MainWindow()
    {
        Copy = new WorkingCopy(SuppliedContent.ReferencePack());
        _editor = new EditorView(Copy);
        InitializeComponent();
        Host.Content = _editor;

        PickOpen = OpenPicker;
        PickSave = SavePicker;
        OpenButton.Click += async (_, _) => await OpenAsync();
        SaveButton.Click += async (_, _) => await SaveAsync(elsewhere: false);
        SaveAsButton.Click += async (_, _) => await SaveAsync(elsewhere: true);
        UndoButton.Click += (_, _) => Copy.Undo();
        RedoButton.Click += (_, _) => Copy.Redo();
        PlayButton.Click += (_, _) => Play();
        ReturnButton.Click += (_, _) => ReturnToEditor();
        SkinButton.Click += async (_, _) => await LoadOtherSkinAsync();
        SkinBox.SelectionChanged += (_, _) => { if (!_showingSkins && SkinBox.SelectedIndex >= 0) UseSkin(_skinFiles[SkinBox.SelectedIndex]); };
        // Before the focused control, because a text box has an undo of its own.
        AddHandler(KeyDownEvent, OnShortcut, RoutingStrategies.Tunnel);

        Copy.Changed += Refresh;
        UseSkin(_skinFiles[0]);
    }

    public WorkingCopy Copy { get; }

    /// <summary>Ask for a file to open, given a title. Tests replace this and <see cref="PickSave"/>.</summary>
    public Func<string, Task<string?>> PickOpen { get; set; }

    /// <summary>Ask where to save, given a title and a suggested name.</summary>
    public Func<string, string, Task<string?>> PickSave { get; set; }

    /// <summary>Open a pack now, whatever is unsaved. A refused file changes nothing but the message shown.</summary>
    public bool OpenPack(string file)
    {
        var name = Path.GetFileName(file);
        try
        {
            var check = Copy.Open(file);
            if (check.Pack is null)
            {
                var problem = check.Problems[0];
                var place = problem.At.Length > 0 ? $"Problem at {problem.At}: " : "";
                Tell($"{name} cannot open. {place}{problem.Explain()} The pack you already had open is unchanged.");
                return false;
            }
        }
        catch (Exception problem) when (IsFileProblem(problem))
        {
            Tell($"{name} could not be read. {problem.Message}");
            return false;
        }
        HideMessage();
        _editor.Select(null);
        _editor.CancelTool();
        return true;
    }

    public async Task OpenAsync()
    {
        if (await MayDiscardAsync("open another pack") && await PickOpen("Open a pack") is { } file) OpenPack(file);
    }

    /// <returns>Whether the pack is now saved.</returns>
    public async Task<bool> SaveAsync(bool elsewhere)
    {
        var file = elsewhere ? null : Copy.SavedAs;
        file ??= await PickSave("Save the pack", Copy.SavedAs is { } old ? Path.GetFileName(old) : "my-battle.json");
        return file is not null && Write(file, () => Copy.Save(file));
    }

    public void Play()
    {
        if (_preview is not null || !Copy.CanPlay) return;
        _editor.CancelTool();
        try
        {
            _preview = new PreviewView(Copy.Pack, _seed) { Skin = _skin };
        }
        catch (OverflowException)
        {
            Tell("This pack cannot be played because a number in it is too large.");
            return;
        }
        _preview.SaveLog += async log =>
        {
            if (await PickSave("Save the battle log", "battle-log.json") is { } file)
                Write(file, () => File.WriteAllText(file, log, new UTF8Encoding(false)));
        };
        HideMessage();
        Host.Content = _preview;
        Refresh();
    }

    public void ReturnToEditor()
    {
        if (_preview is null) return;
        _seed = _preview.Session.Seed;
        _preview = null;
        Host.Content = _editor;
        Refresh();
    }

    private void UseSkin(string file)
    {
        try
        {
            _skin = SuppliedContent.LoadSkin(file);
            _skinFile = file;
            if (!_skinFiles.Contains(file)) _skinFiles.Add(file);
            _editor.Skin = _skin;
            if (_preview is not null) _preview.Skin = _skin;
        }
        catch (Exception problem)
        {
            // Whatever is wrong with a skin, work continues with the current one.
            Tell($"{Path.GetFileName(file)} could not be used as a skin. {problem.Message}");
        }
        ShowSkins();
        Refresh();
    }

    private async Task LoadOtherSkinAsync()
    {
        if (await PickOpen("Load a skin") is { } file) UseSkin(file);
    }

    private void ShowSkins()
    {
        _showingSkins = true;
        if (SkinBox.ItemCount != _skinFiles.Count)
            SkinBox.ItemsSource = _skinFiles.Select(file => Path.GetFileNameWithoutExtension(file).Replace("skin-", "")).ToList();
        SkinBox.SelectedIndex = _skinFile is null ? -1 : _skinFiles.IndexOf(_skinFile);
        _showingSkins = false;
    }

    private bool Write(string file, Action write)
    {
        try
        {
            write();
            HideMessage();
            return true;
        }
        catch (Exception problem) when (IsFileProblem(problem))
        {
            Tell($"{Path.GetFileName(file)} could not be saved. {problem.Message}");
            return false;
        }
    }

    private static bool IsFileProblem(Exception problem) =>
        problem is IOException or UnauthorizedAccessException or DecoderFallbackException or ArgumentException or NotSupportedException;

    private void Refresh()
    {
        var playing = _preview is not null;
        EditCommands.IsVisible = !playing;
        ReturnButton.IsVisible = playing;
        UndoButton.IsEnabled = Copy.UndoName is not null;
        RedoButton.IsEnabled = Copy.RedoName is not null;
        ToolTip.SetTip(UndoButton, $"{Copy.UndoName} (Ctrl+Z)");
        ToolTip.SetTip(RedoButton, $"{Copy.RedoName} (Ctrl+Y)");
        PlayButton.IsEnabled = Copy.CanPlay;
        ToolTip.SetTip(PlayButton, Copy.CanPlay ? "Try this battle (F5)" : "Fix the problems listed on the right first");

        var name = Copy.SavedAs is { } file ? Path.GetFileName(file) : "not saved yet";
        FileText.Text = $"{Copy.Pack.Name}: {name}{(Copy.HasUnsavedChanges ? ", changed" : "")}";
        Title = $"{(Copy.HasUnsavedChanges ? "*" : "")}{Copy.Pack.Name} - Prometheus Editor";

        var missing = _skin?.Missing(Copy.Pack) ?? [];
        SkinNoteText.Text = string.Join("\n", missing);
        SkinNote.IsVisible = missing.Count > 0;
    }

    private void OnShortcut(object? sender, KeyEventArgs e)
    {
        var command = e.KeyModifiers.HasFlag(KeyModifiers.Control) || e.KeyModifiers.HasFlag(KeyModifiers.Meta);
        var shift = e.KeyModifiers.HasFlag(KeyModifiers.Shift);
        Action? act = (command, shift, e.Key) switch
        {
            (false, false, Key.Escape) when _preview is not null => _preview.Cancel,
            _ when _preview is not null => null,
            (true, false, Key.O) => async () => await OpenAsync(),
            (true, _, Key.S) => async () => await SaveAsync(elsewhere: shift),
            (true, false, Key.Z) => Copy.Undo,
            (true, true, Key.Z) or (true, false, Key.Y) => Copy.Redo,
            (false, false, Key.F5) => Play,
            (false, false, Key.Escape) => _editor.CancelTool,
            (false, false, Key.Delete) when e.Source is not TextBox => _editor.DeleteSelected,
            _ => null,
        };
        if (act is null) return;
        e.Handled = true;
        act();
    }

    protected override async void OnClosing(WindowClosingEventArgs e)
    {
        base.OnClosing(e);
        if (_mayClose || !Copy.HasUnsavedChanges) return;
        e.Cancel = true;
        ReturnToEditor();
        if (!await MayDiscardAsync("close")) return;
        _mayClose = true;
        Close();
    }

    /// <summary>Offer to save unsaved changes. False means the person wants to stay.</summary>
    private async Task<bool> MayDiscardAsync(string purpose)
    {
        if (!Copy.HasUnsavedChanges) return true;
        return await AskAsync($"Save your changes before you {purpose}?", "Save", "Discard changes", "Cancel") switch
        {
            "Save" => await SaveAsync(elsewhere: false),
            "Discard changes" => true,
            _ => false,
        };
    }

    private void Tell(string message) => _ = AskAsync(message, "Dismiss");

    /// <summary>Show a message with buttons. Returns the one pressed, or null if another message took its place.</summary>
    private Task<string?> AskAsync(string message, params string[] answers)
    {
        HideMessage();
        var question = _question = new TaskCompletionSource<string?>();
        MessageText.Text = message;
        MessageButtons.Children.Clear();
        foreach (var answer in answers)
        {
            var button = new Button { Content = answer };
            button.Click += (_, _) =>
            {
                MessageBar.IsVisible = false; // First, because the answer may lead to another message.
                question.TrySetResult(answer);
            };
            MessageButtons.Children.Add(button);
        }
        MessageBar.IsVisible = true;
        return question.Task;
    }

    private void HideMessage()
    {
        MessageBar.IsVisible = false;
        _question?.TrySetResult(null);
    }

    private async Task<string?> OpenPicker(string title)
    {
        var files = await StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { Title = title, FileTypeFilter = [JsonFiles] });
        return files.Count > 0 ? files[0].TryGetLocalPath() : null;
    }

    private async Task<string?> SavePicker(string title, string name)
    {
        var file = await StorageProvider.SaveFilePickerAsync(new FilePickerSaveOptions
        {
            Title = title, SuggestedFileName = name, DefaultExtension = "json", FileTypeChoices = [JsonFiles],
        });
        return file?.TryGetLocalPath();
    }
}
