using Avalonia.Controls;
using Avalonia.Input;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>
/// The player app's own battle screen, playing the pack being edited, with a seed to set. It only reads the pack,
/// so nothing here can change it.
/// </summary>
public sealed partial class PreviewView : UserControl
{
    private readonly BattleView _battle;

    public PreviewView() : this(SuppliedContent.ReferencePack(), 1) { } // For the XAML previewer.

    /// <exception cref="OverflowException">A number in the pack is too large to play.</exception>
    public PreviewView(Pack pack, long seed)
    {
        _battle = new BattleView(pack, seed);
        InitializeComponent();
        Host.Content = _battle;
        SeedBox.Text = $"{seed}";
        SeedBox.KeyDown += (_, e) => { if (e.Key == Key.Enter) Restart(); };
        ResetButton.Click += (_, _) => Restart();
        SaveLogButton.Click += (_, _) => SaveLog?.Invoke(Json.Write(Session.Log));
        _battle.SaveLog += log => SaveLog?.Invoke(log);
    }

    /// <summary>Asks the window to save a log, already in its final form.</summary>
    public event Action<string>? SaveLog;

    public BattleSession Session => _battle.Session;
    public Skin? Skin { get => _battle.Skin; set => _battle.Skin = value; }

    private void Restart()
    {
        var valid = long.TryParse(SeedBox.Text, out var seed);
        SeedNote.IsVisible = !valid;
        if (valid) _battle.Restart(seed);
    }
}
