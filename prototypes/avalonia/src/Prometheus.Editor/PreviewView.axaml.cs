using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>A plain way to play the pack being edited. It only reads the pack, so nothing here can change it.</summary>
public sealed partial class PreviewView : UserControl
{
    private readonly Pack _pack;
    private readonly BattleText _text;
    private BattleSession _session;
    private string? _failure;

    public PreviewView() : this(SuppliedContent.ReferencePack(), 1) { } // For the XAML previewer.

    public PreviewView(Pack pack, long seed)
    {
        _pack = pack;
        _text = new BattleText(pack);
        _session = new BattleSession(pack, seed);
        InitializeComponent();
        SeedBox.Text = $"{seed}";
        SeedBox.KeyDown += (_, e) => { if (e.Key == Key.Enter) Restart(); };
        ResetButton.Click += (_, _) => Restart();
        CancelButton.Click += (_, _) => Cancel();
        EndButton.Click += (_, _) => Try(() => _session.EndPhase());
        SaveLogButton.Click += (_, _) => SaveLog?.Invoke(Json.Write(_session.Log));
        Board.TilePressed += tile => Try(() => _session.Choose(tile));
        Refresh();
    }

    /// <summary>Asks the window to save a log, already in its final form.</summary>
    public event Action<string>? SaveLog;

    public BattleSession Session => _session;
    public Skin? Skin { get => Board.Skin; set => Board.Skin = value; }

    public void Cancel()
    {
        _session.Cancel();
        Refresh();
    }

    private void Restart()
    {
        var valid = long.TryParse(SeedBox.Text, out var seed);
        SeedNote.IsVisible = !valid;
        if (!valid) return;
        _failure = null;
        Try(() => _session = new BattleSession(_pack, seed));
    }

    /// <summary>Absurd numbers in a pack can overflow the rules. That stops the battle, not the editor.</summary>
    private void Try(Action action)
    {
        if (_failure is not null) return;
        try
        {
            action();
        }
        catch (OverflowException)
        {
            _failure = "This battle stopped because a number in the pack is too large.";
            _session.Cancel();
        }
        Refresh();
    }

    private void Refresh()
    {
        var battle = _session.Battle;
        var playing = battle.Result is null && _failure is null;
        Status.Text = _failure
            ?? (battle.Result is { } result ? _text.Describe(result) : $"Turn {battle.Turn}: {battle.CurrentFaction.Id}");
        Prompt.Text = !playing ? "Reset to play again, or return to the editor."
            : _session.Selected is { } unit ? $"{unit.Unit.Name}: click a blue tile to move there, then choose."
            : "Click one of your units.";

        ChoiceList.Children.Clear();
        if (playing)
            foreach (var choice in _session.Choices)
            {
                var button = new Button
                {
                    Tag = choice, HorizontalAlignment = HorizontalAlignment.Stretch,
                    Content = new TextBlock { Text = _text.Describe(choice), TextWrapping = TextWrapping.Wrap },
                };
                button.Click += (_, _) => Try(() => _session.Commit(choice.Action));
                ChoiceList.Children.Add(button);
            }
        CancelButton.IsVisible = playing && _session.Selected is not null;
        EndButton.IsEnabled = playing;

        Board.Scene = _session.Scene;
        LogText.Text = string.Join("\n", battle.Events.Select(_text.Describe));
        Dispatcher.UIThread.Post(LogScroll.ScrollToEnd, DispatcherPriority.Background);
    }
}
