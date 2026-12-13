using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Documents;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Threading;
using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>An entry the surrounding app adds to the battle menu. The label is asked for each time it is shown.</summary>
public sealed record MenuEntry(Func<string> Label, Action Chosen);

/// <summary>
/// A whole battle on one screen, for the player app and the editor preview. Pointer, keyboard and gamepad all drive
/// the same <see cref="BattleSession"/>.
/// </summary>
public sealed partial class BattleView : CommandPage
{
    private enum Page { Battle, Menu, Question }

    private readonly Pack _pack;
    private readonly BattleText _text;
    private readonly Person _person;
    private readonly DispatcherTimer _clock = new() { Interval = TimeSpan.FromMilliseconds(33) };
    private readonly Stopwatch _shownFor = new();
    private Page _page;
    private Tile _cursor;
    private bool _fast;
    private string? _failure;

    public BattleView() : this(SuppliedContent.ReferencePack(), 1) { } // For the XAML previewer.

    /// <exception cref="OverflowException">A number in the pack is too large to play.</exception>
    public BattleView(Pack pack, long seed, BattleSetup? setup = null, IReadOnlyList<BattleAction>? played = null)
    {
        _pack = pack;
        _text = new BattleText(pack);
        _person = new Person(pack);
        Session = new BattleSession(pack, seed, setup, played);
        InitializeComponent();
        Goals.Text = _person.Goals;
        EndButton.Click += (_, _) => AskToEndTurn();
        MenuButton.Click += (_, _) => Show(Page.Menu);
        Board.TilePressed += tile => { _cursor = tile; Choose(tile, pointer: true); };
        Board.Hovered += tile => { if (tile is { } over && over != _cursor) MoveCursor(over); };
        SizeChanged += (_, _) => Arrange();
        // After the layout, when the log's new length is known.
        LogText.SizeChanged += (_, _) => LogScroll.ScrollToEnd();
        LogScroll.SizeChanged += (_, _) => LogScroll.ScrollToEnd();
        _clock.Tick += (_, _) => Tick();
        GoToReadyUnit(0);
        Refresh();
    }

    public BattleSession Session { get; private set; }
    public Skin? Skin { get => Board.Skin; set => Board.Skin = value; }
    public IReadOnlyList<MenuEntry> MenuEntries { get; set; } = [];

    /// <summary>Something worth knowing for the whole battle, such as missing art. Shown whenever nothing else is being asked.</summary>
    public string Note { get; set { field = value; Refresh(); } } = "";

    /// <summary>Asks the surrounding app to save a log, already in its final form.</summary>
    public event Action<string>? SaveLog;

    /// <summary>The person has just committed an action or ended a phase.</summary>
    public event Action? Committed;

    /// <summary>Show a message until the next step.</summary>
    public void Tell(string message)
    {
        Notice.Text = message;
        Notice.IsVisible = message.Length > 0;
    }

    public void Restart(long seed)
    {
        _failure = null;
        _page = Page.Battle;
        Focus();
        Try(() => Session = new BattleSession(_pack, seed, Session.Setup));
        GoToReadyUnit(0);
        DrawBoard();
    }

    protected override Control Buttons => Actions;

    private bool Playing => _failure is null && Session.Battle.Result is null;

    protected override void Handle(Command command)
    {
        var step = Session.Step;
        if (command is Command.ScrollUp or Command.ScrollDown)
        {
            var to = LogScroll.Offset.Y + (command == Command.ScrollUp ? -40 : 40);
            LogScroll.Offset = new Vector(0, Math.Clamp(to, 0, Math.Max(0, LogScroll.Extent.Height - LogScroll.Viewport.Height)));
            return;
        }
        if (_page != Page.Battle)
        {
            if (command is Command.Back or Command.Menu) Show(Page.Battle);
            else base.Handle(command);
            return;
        }
        if (_failure is null && step == PlayStep.Watching)
        {
            if (command == Command.Confirm) ShowNext();
            else if (command is Command.Back or Command.Menu) SkipToEnd();
            return;
        }
        var onMap = Playing && step is PlayStep.PickUnit or PlayStep.PickTile;
        switch (command)
        {
            case Command.Menu:
                Show(Page.Menu);
                break;
            case Command.EndTurn when Playing:
                AskToEndTurn();
                break;
            case Command.Next or Command.Previous when onMap:
                Session.Cancel();
                GoToReadyUnit(command == Command.Next ? 1 : -1);
                Refresh();
                break;
            case Command.Next or Command.Previous when step == PlayStep.Forecast:
                Session.AimAtNext(command == Command.Next ? 1 : -1);
                Refresh();
                break;
            case Command.Back:
                if (step is PlayStep.PickTile or PlayStep.PickAction or PlayStep.Forecast) GoBack();
                break;
            case Command.Up or Command.Down or Command.Left or Command.Right when onMap:
                MoveCursor(command switch
                {
                    Command.Up => _cursor with { Row = _cursor.Row - 1 },
                    Command.Down => _cursor with { Row = _cursor.Row + 1 },
                    Command.Left => _cursor with { Column = _cursor.Column - 1 },
                    _ => _cursor with { Column = _cursor.Column + 1 },
                });
                break;
            case Command.Confirm when onMap:
                Choose(_cursor, pointer: false);
                break;
            default:
                base.Handle(command);
                break;
        }
    }

    protected override void DeviceChanged() => Describe();

    private void Choose(Tile tile, bool pointer)
    {
        if (_page != Page.Battle) Show(Page.Battle); // A press outside a menu closes it and does nothing else.
        else if (_failure is not null) return;
        else if (Session.Step == PlayStep.Watching) ShowNext();
        else
        {
            var selecting = Session.Step == PlayStep.PickUnit;
            Session.Choose(tile);
            // With no pointer to press a button, an empty tile is the way to the menu.
            if (selecting && !pointer && Session.Selected is null && Session.Battle.Units.All(u => u.Tile != tile || u.HasActed)) Show(Page.Menu);
            else Refresh();
        }
    }

    private void GoBack()
    {
        var from = Session.Selected?.Tile;
        Session.Back();
        if (Session.Step == PlayStep.PickUnit && from is { } tile) _cursor = tile;
        Refresh();
    }

    private void MoveCursor(Tile to)
    {
        _cursor = new Tile(Math.Clamp(to.Column, 0, _pack.Grid[0].Length - 1), Math.Clamp(to.Row, 0, _pack.Grid.Count - 1));
        DrawBoard();
        Describe();
    }

    /// <summary>Put the cursor on a unit that can act: 0 for the first, 1 and -1 for the next and previous.</summary>
    private void GoToReadyUnit(int step)
    {
        var ready = Session.Ready.Select(u => u.Tile).ToList();
        if (ready.Count == 0) return;
        var now = ready.IndexOf(_cursor);
        _cursor = ready[step == 0 || now < 0 ? 0 : (now + step + ready.Count) % ready.Count];
    }

    private void AskToEndTurn()
    {
        if (!Playing || Session.Step == PlayStep.Watching) return;
        _page = Page.Battle;
        var ready = Session.Ready;
        if (ready.Count == 0) Commit(Session.EndPhase);
        else Ask($"End your turn? {string.Join(", ", ready.Select(u => u.Unit.Name))} can still act.", "End turn now", () => Commit(Session.EndPhase));
    }

    private void Ask(string question, string yes, Action act)
    {
        _page = Page.Question;
        Refresh();
        Prompt.Text = question;
        SetActions((yes, true, () => { _page = Page.Battle; act(); }), ("Keep playing", false, () => Show(Page.Battle)));
    }

    private void Commit(Action act)
    {
        Try(act);
        Committed?.Invoke();
    }

    /// <summary>Absurd numbers in a pack can overflow the rules. That stops the battle, not the app.</summary>
    private void Try(Action act)
    {
        try
        {
            act();
        }
        catch (OverflowException)
        {
            _failure = "This battle stopped because a number in the pack is too large.";
            Session.Cancel();
        }
        Refresh();
    }

    private void Show(Page page)
    {
        _page = page;
        Refresh();
    }

    private void ShowNext() => Advance(Session.Replay.Next);

    private void SkipToEnd() => Advance(Session.Replay.SkipToEnd);

    private void Advance(Action show)
    {
        var turn = Session.Replay.Turn;
        show();
        if (Session.Replay.Turn != turn) GoToReadyUnit(0);
        Refresh();
    }

    private void Tick()
    {
        var full = Session.Replay.Duration / (_fast ? 2.5 : 1);
        if (_shownFor.Elapsed >= full) ShowNext();
        else if (Session.Replay.Path.Count > 1) DrawBoard(_shownFor.Elapsed / full);
    }

    /// <summary>Rebuild the screen for the current step. Only called when something was chosen or shown.</summary>
    private void Refresh()
    {
        var step = Session.Step;
        // The battle waits while a menu is open, and while nobody can see it.
        var running = _failure is null && step == PlayStep.Watching && _page == Page.Battle && TopLevel.GetTopLevel(this) is not null;
        if (running) _shownFor.Restart();
        _clock.IsEnabled = running;

        Tell(_page == Page.Menu || _page == Page.Battle && step is PlayStep.PickUnit or PlayStep.Over ? Note : "");
        Table.Children.Clear();
        Card.IsVisible = _page == Page.Battle && _failure is null;
        Footer.IsVisible = _page == Page.Battle && step == PlayStep.PickUnit && Playing;
        Arrange();
        Describe();
        DrawBoard();
        if (_page == Page.Menu) ShowMenu();
        else if (_page == Page.Battle) ShowStep(step);

        LogText.Text = string.Join("\n", Session.Replay.Shown.Select(_text.Describe));
        MainScroll.Offset = default;
    }

    private void ShowStep(PlayStep step)
    {
        if (_failure is not null)
        {
            SetActions(("Menu", true, () => Show(Page.Menu)));
            return;
        }
        switch (step)
        {
            case PlayStep.PickUnit:
                SetActions();
                break;
            case PlayStep.PickTile:
                SetActions(
                    ("Stay here", false, () => { _cursor = Session.Selected!.Tile; Session.Choose(_cursor); Refresh(); }),
                    ("Cancel", false, GoBack));
                break;
            case PlayStep.PickAction:
                SetActions([
                    .. Session.Choices.Select(choice => (_text.Name(choice), choice.Action.Do != ActionKind.Wait, (Action)(() =>
                    {
                        if (choice.Action.Do == ActionKind.Attack) { Session.AimAt(choice); Refresh(); }
                        else Commit(() => Session.Commit(choice.Action));
                    }))),
                    ("Cancel move", false, GoBack)]);
                break;
            case PlayStep.Forecast:
                var aim = Session.Aim!;
                ShowForecast(aim);
                List<(string, bool, Action)> buttons = [("Attack", true, () => Commit(() => Session.Commit(aim.Action))), ("Back", false, GoBack)];
                if (Session.Targets.Count > 1) buttons.Add(("Next target", false, () => { Session.AimAtNext(1); Refresh(); }));
                SetActions([.. buttons]);
                break;
            case PlayStep.Watching:
                SetActions(("Next", false, ShowNext), ("Skip to end", false, SkipToEnd));
                break;
            case PlayStep.Over:
                SetActions(("Save log", true, Save), ("Play again", false, () => Restart(Session.Seed)), ("Menu", false, () => Show(Page.Menu)));
                break;
        }
    }

    private void ShowMenu()
    {
        List<(string, bool, Action)> entries = [("Back to battle", true, () => Show(Page.Battle))];
        if (Playing) entries.Add(("End turn", false, AskToEndTurn));
        entries.Add(("Save log", false, Save));
        var speed = entries.Count;
        entries.Add(($"Speed: {(_fast ? "fast" : "normal")}", false, () => { _fast = !_fast; Reopen(speed); }));
        entries.Add(("Restart battle", false, () => Leave("Start this battle again?", "Restart", () => Restart(Session.Seed))));
        foreach (var entry in MenuEntries)
        {
            var at = entries.Count;
            entries.Add((entry.Label(), false, () => { entry.Chosen(); if (_page == Page.Menu) Reopen(at); }));
        }
        SetActions([.. entries]);

        // Keep the focus on an entry that changes something, so that it can be pressed again.
        void Reopen(int entry)
        {
            Refresh();
            if (Device != Device.Pointer) Actions.Children.ElementAtOrDefault(entry)?.Focus(NavigationMethod.Directional);
        }
    }

    /// <summary>Ask first if a battle would be lost.</summary>
    public void Leave(string question, string yes, Action act)
    {
        if (Playing && Session.Battle.Events.Any(e => e is ActionCommitted or PhaseEnded)) Ask(question, yes, act);
        else act();
    }

    private void Save() => SaveLog?.Invoke(Json.Write(Session.Log));

    private void SetActions(params (string Label, bool Main, Action Act)[] actions)
    {
        Actions.Children.Clear();
        foreach (var (label, main, act) in actions)
        {
            var button = new Button { Content = new TextBlock { Text = label, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center } };
            button.Classes.Set("main", main);
            button.Click += (_, _) => act();
            Actions.Children.Add(button);
        }
        // While a tile is being chosen, commands move on the map, so no button may look as if it would be pressed.
        if (Device != Device.Pointer && (_page != Page.Battle || Session.Step != PlayStep.PickTile)) FocusFirst();
    }

    /// <summary>Both sides of an exchange, side by side.</summary>
    private void ShowForecast(Choice attack)
    {
        var units = Session.Battle.Units;
        string[] Column(string id)
        {
            var unit = units.Single(u => u.Unit.Id == id);
            var strikes = attack.Forecast.Where(s => s.Attacker == id).ToList();
            return strikes is [var strike, ..]
                ? [unit.Unit.Name, $"{unit.Hp}", strikes.Count > 1 ? $"{strike.Damage} x {strikes.Count}" : $"{strike.Damage}", $"{strike.HitChance}%", $"{strike.CritChance}%"]
                : [unit.Unit.Name, $"{unit.Hp}", "no counter", "-", "-"];
        }
        string[][] columns =
        [
            ["", "Health", "Damage", "Hit chance", $"Critical (x{Combat.CriticalMultiplier})"],
            Column(attack.Action.Unit!), Column(attack.Action.Target!),
        ];
        Table.ColumnDefinitions = new ColumnDefinitions("1.1*,*,*");
        Table.RowDefinitions = new RowDefinitions("Auto,Auto,Auto,Auto,Auto");
        foreach (var (column, cells) in columns.Index())
            foreach (var (row, text) in cells.Index())
            {
                var cell = new TextBlock { Text = text, FontWeight = column > 0 ? FontWeight.Bold : FontWeight.Normal };
                if (row == 0 && column > 0) cell.Foreground = new SolidColorBrush(Color.Parse(column == 1 ? "#8FC4FF" : "#FF9C9C"));
                Grid.SetColumn(cell, column);
                Grid.SetRow(cell, row);
                Table.Children.Add(cell);
            }
    }

    private void DrawBoard(double progress = 0) => Board.Scene = Session.Scene(_cursor, progress);

    /// <summary>Words only, so this may run while a button is being pressed.</summary>
    private void Describe()
    {
        var (step, replay) = (Session.Step, Session.Replay);
        Status.Text = _failure is not null ? "Battle stopped"
            : step == PlayStep.Over ? Won(Session.Battle.Result!) ? "VICTORY" : "DEFEAT"
            : $"Turn {replay.Turn}: {_person.Turn(replay.Faction)}";
        Hint.Text = HintFor(step);
        Hint.IsVisible = Hint.Text.Length > 0;
        DescribeCard();
        if (_page == Page.Menu) Prompt.Text = "Menu";
        if (_page != Page.Battle) return;

        var press = Device == Device.Pointer ? "Press" : "Choose";
        Prompt.Text = _failure ?? step switch
        {
            PlayStep.PickUnit when Session.Ready.Count == 0 => "Every unit has acted. End your turn.",
            PlayStep.PickUnit => $"{press} one of your units. Ready: {string.Join(", ", Session.Ready.Select(u => u.Unit.Name))}.",
            PlayStep.PickTile => $"{press} a blue tile for {Session.Selected!.Unit.Name}." +
                (Session.Targets.Count > 0 ? $" Can attack: {string.Join(", ", Session.Targets.Select(_text.Name))}." : " No enemy in reach."),
            PlayStep.PickAction => $"What should {Session.Selected!.Unit.Name} do here?",
            PlayStep.Forecast => $"{Session.Selected!.Unit.Name} attacks {_text.Name(Session.Aim!.Action.Target!)}",
            PlayStep.Over => _text.Describe(Session.Battle.Result!),
            _ => string.Join("\n", replay.Exchange.Select(e => _text.Describe(e).Trim())),
        };
    }

    private bool Won(BattleResult result) => result.Alliance == _person.Alliance == (result.Outcome == Outcome.Victory);

    /// <summary>Which buttons do what, once a pointer is not being used.</summary>
    private string HintFor(PlayStep step)
    {
        var pad = Device == Device.Gamepad;
        if (Device == Device.Pointer) return "";
        if (_page == Page.Battle && step == PlayStep.Watching) return pad ? "A next, B skip to end" : "Enter next, Esc skip to end";
        if (_page == Page.Battle && step is PlayStep.PickUnit or PlayStep.PickTile)
            return pad ? "A choose, B back, Y end turn, LB/RB next unit, Start menu" : "Enter choose, Esc back, E end turn, Tab next unit, M menu";
        return pad ? "A choose, B back" : "Enter choose, Esc back";
    }

    /// <summary>The unit that matters now, or the one under the cursor, and the ground it stands on.</summary>
    private void DescribeCard()
    {
        var tile = Session.Destination ?? _cursor;
        var units = Session.Replay.Units;
        ShownUnit? unit;
        if (Session.Step == PlayStep.Watching)
        {
            var id = Session.Replay.Current switch
            {
                StrikeMade e => e.Defender,
                UnitDefeated e => e.Unit,
                ActionCommitted e => e.Unit,
                _ => null,
            };
            unit = units.FirstOrDefault(u => u.Unit.Id == id);
            Card.IsVisible = unit is not null && _page == Page.Battle;
            if (unit is not null) tile = unit.Tile;
        }
        // An unfinished move has not reached the units shown, so look that one up by name.
        else unit = units.FirstOrDefault(u => Session.Destination is null ? u.Tile == tile : u.Unit.Id == Session.Selected!.Unit.Id);

        var ground = Session.Battle.Map.At(tile);
        var terrain = ground is null ? ""
            : ground.Cost is null ? $"{Capital(ground.Id)}: cannot be entered"
            : $"{Capital(ground.Id)}: costs {ground.Cost} to enter" +
              (ground.Dodge != 0 || ground.Defense != 0 ? $", {ground.Dodge:+0;-0;0} dodge, {ground.Defense:+0;-0;0} defence" : "");
        if (unit is null)
        {
            CardTitle.Text = "No unit here";
            CardText.Text = terrain;
            return;
        }
        var (u, weapon) = (unit.Unit, _pack.Weapons[unit.Unit.Weapon]);
        var range = weapon.Range[0] == weapon.Range[1] ? $"{weapon.Range[0]}" : $"{weapon.Range[0]} to {weapon.Range[1]}";
        var mov = Session.Battle.Units.FirstOrDefault(v => v.Unit.Id == u.Id)?.Mov ?? u.Mov;
        CardTitle.Text = $"{u.Name} ({_person.Side(u.Faction)}): {unit.Hp} of {u.Hp} HP";
        CardText.Text = $"{weapon.Name}, range {range}. Moves {mov}. {terrain}\nSTR {u.Str}  MAG {u.Mag}  DEF {u.Def}  RES {u.Res}  SKL {u.Skl}  SPD {u.Spd}  LUK {u.Luk}";
    }

    private static string Capital(string text) => text.Length == 0 ? text : char.ToUpperInvariant(text[0]) + text[1..];

    /// <summary>Give the map the space it can use and the words the rest. Runs at every size change.</summary>
    private void Arrange()
    {
        var (width, height) = (Bounds.Width, Bounds.Height);
        if (width <= 0 || height <= 0) return;
        var upright = height > width;
        DockPanel.SetDock(Side, upright ? Dock.Bottom : Dock.Right);
        Side.Width = upright ? double.NaN : Math.Clamp(width - height, Math.Min(320, width / 2), 440);
        Side.Height = upright ? Math.Max(height - width, height * 0.45) : double.NaN;
        var small = (upright ? Side.Height : height) < 560;
        TextElement.SetFontSize(Side, small ? 14 : 17);
        Status.FontSize = small ? 17 : 24;
        Goals.FontSize = Hint.FontSize = CardText.FontSize = small ? 12.5 : 15;
        LogText.FontSize = small ? 12.5 : 14;
        // A short screen needs its room for what is being asked.
        var asking = small && (_page != Page.Battle || Session.Step is not PlayStep.PickUnit and not PlayStep.Over);
        Goals.IsVisible = LogScroll.IsVisible = !asking;
        Middle.RowDefinitions = new RowDefinitions(asking ? "*,0" : "Auto,*");
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        // Not yet: a focus change halfway through attaching leaves Windows screen readers with a broken window.
        Dispatcher.UIThread.Post(() => { if (!IsKeyboardFocusWithin) Focus(); }, DispatcherPriority.Loaded);
        Refresh();
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnDetachedFromVisualTree(e);
        _clock.Stop();
    }
}
