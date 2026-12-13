using Avalonia;
using Avalonia.Controls;
using Avalonia.Threading;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player;

/// <summary>Choose a pack, a seed, a skin and where to start. The digits are on screen for touch and gamepads.</summary>
public sealed partial class StartView : CommandPage
{
    private readonly PlayerView _player;

    public StartView() : this(new PlayerView(new Platform())) { } // For the XAML previewer.

    public StartView(PlayerView player)
    {
        _player = player;
        InitializeComponent();
        StartButton.Click += (_, _) => Start();
        ContinueButton.Click += (_, _) => player.Continue();
        OpenButton.Click += async (_, _) => await player.OpenAsync();
        FromButton.Click += (_, _) => ShowStarts(true);
        SkinButton.Click += (_, _) => { player.NextSkin(); Show(); };
        foreach (var key in (string[])["1", "2", "3", "4", "5", "6", "7", "8", "9", "+/-", "0", "Delete"])
        {
            var button = new Button { Content = key };
            button.Click += (_, _) => Type(key);
            Keys.Children.Add(button);
        }
        SeedBox.Text = $"{player.Seed}";
        Show();
    }

    protected override Control Buttons => FromPage.IsVisible ? FromPage : MainPage;

    protected override void DeviceChanged() { }

    protected override void Handle(Command command)
    {
        if (command == Command.Back && FromPage.IsVisible) ShowStarts(false);
        else if (command == Command.Menu && !FromPage.IsVisible) Start();
        else base.Handle(command);
    }

    /// <summary>Show the player's current choices, and a message if something went wrong.</summary>
    public void Show(string message = "")
    {
        var check = _player.Check;
        PackName.Text = check.Pack!.Name;
        PackNote.Text = check.CanPlay ? new Person(check.Pack).Goals
            : "This pack cannot be played until these are fixed in the editor:\n"
              + string.Join("\n", check.Problems.Select(p => $"{p.At}: {p.Explain()}"));
        StartButton.IsEnabled = check.CanPlay;
        ContinueButton.IsVisible = _player.Kept is not null;
        if (_player.Kept is { } kept) ContinueButton.Content = $"Continue seed {kept.Seed}";
        FromButton.Content = $"Start from: {_player.From?.Id ?? "the beginning"}";
        SkinButton.Content = $"Skin: {_player.SkinName}";
        Message.Text = string.Join("\n", new[] { message, _player.SkinNote }.Where(text => text.Length > 0));
        Message.IsVisible = Message.Text.Length > 0;
    }

    private void Start()
    {
        if (!_player.Check.CanPlay) return;
        if (!long.TryParse(SeedBox.Text, out var seed))
        {
            Show("The seed must be a whole number.");
            return;
        }
        _player.Start(seed);
    }

    private void Type(string key)
    {
        var text = SeedBox.Text ?? "";
        SeedBox.Text = key switch
        {
            "Delete" => text.Length > 0 ? text[..^1] : "",
            "+/-" => text.StartsWith('-') ? text[1..] : "-" + text,
            _ => text + key,
        };
    }

    private void ShowStarts(bool visible)
    {
        FromList.Children.Clear();
        if (visible)
        {
            AddStart("The beginning", null);
            foreach (var script in SuppliedContent.TestStarts()) AddStart(script.Id, script);
        }
        FromPage.IsVisible = visible;
        MainPage.IsVisible = !visible;
        FocusWhenReady();
    }

    private void AddStart(string label, Script? script)
    {
        var button = new Button { Content = label };
        button.Click += (_, _) =>
        {
            _player.From = script;
            if (script is not null) SeedBox.Text = $"{script.Seed}";
            ShowStarts(false);
            Show();
        };
        FromList.Children.Add(button);
    }

    /// <summary>After the layout, because only visible buttons can be focused.</summary>
    private void FocusWhenReady()
    {
        if (Device != Device.Pointer) Dispatcher.UIThread.Post(FocusFirst, DispatcherPriority.Loaded);
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        Focus();
        FocusWhenReady();
    }
}
