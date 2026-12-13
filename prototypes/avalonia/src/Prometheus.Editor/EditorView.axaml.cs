using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>The map, its tools and the property forms. Every change goes through the working copy.</summary>
public sealed partial class EditorView : UserControl
{
    /// <summary>What a press on the map does.</summary>
    private abstract record Tool;
    private sealed record Choose : Tool;
    private sealed record Paint(string Symbol) : Tool;
    private sealed record Add : Tool;
    private sealed record MoveUnit(string Id) : Tool;
    /// <summary>Move a seize rule. Without an index, add one.</summary>
    private sealed record PlaceObjective(string Alliance, int? Index) : Tool;

    private readonly WorkingCopy _copy;
    private readonly RulesForm _rules;
    private UnitForm? _unitForm;
    private string? _selected;
    private Tool _tool = new Choose();
    private bool _pressSelected;
    private Tile? _dragFrom;
    private Tile? _dragTo;
    private Tile? _hovered;
    private bool _refreshing;
    private string? _paletteShape;

    public EditorView() : this(new WorkingCopy(SuppliedContent.ReferencePack())) { } // For the XAML previewer.

    public EditorView(WorkingCopy copy)
    {
        _copy = copy;
        _rules = new RulesForm(copy, (alliance, index) => Use(new PlaceObjective(alliance, index)));
        InitializeComponent();
        RulesHost.Content = _rules;

        SelectTool.Click += (_, _) => Use(new Choose());
        AddTool.Click += (_, _) => Use(new Add());
        ObjectiveTool.Click += (_, _) => PlaceFirstObjective();
        MoveButton.Click += (_, _) => { if (_selected is not null) Use(new MoveUnit(_selected)); };
        DeleteButton.Click += (_, _) => DeleteSelected();
        UnitList.SelectionChanged += (_, _) =>
        {
            if (!_refreshing && UnitList.SelectedItem is ListBoxItem { Tag: string id }) Select(id);
        };

        Board.TilePressed += Press;
        Board.TileDragged += Drag;
        Board.Released += Release;
        Board.Cancelled += CancelDrag;
        Board.Hovered += tile => { _hovered = tile; ShowHint(); };

        _copy.Changed += Refresh;
        Refresh();
    }

    public string? SelectedUnit => _selected;

    public Skin? Skin
    {
        get => Board.Skin;
        set
        {
            Board.Skin = value;
            _paletteShape = null;
            Refresh();
        }
    }

    public void Select(string? id)
    {
        _copy.EndStroke();
        _selected = id;
        Refresh();
    }

    /// <summary>Drop any half-finished drag and go back to selecting.</summary>
    public void CancelTool()
    {
        CancelDrag();
        Use(new Choose());
    }

    public void DeleteSelected()
    {
        if (_copy.Pack.Units.FirstOrDefault(u => u.Id == _selected) is { } unit)
            _copy.Edit($"Delete {unit.Name}", _copy.Pack.RemoveUnit(unit.Id));
    }

    /// <summary>Go to the place to fix a problem.</summary>
    public void Visit(Problem problem)
    {
        if (UnitOf(problem) is { } unit)
        {
            Select(unit.Id);
            UnitTitle.BringIntoView();
        }
        else if (_rules.PlaceOf(problem) is { } place)
        {
            place.BringIntoView();
            place.Focus();
        }
    }

    private void Use(Tool tool)
    {
        _copy.EndStroke();
        _tool = tool;
        Refresh();
    }

    /// <summary>Move the player's first objective, or add one if there is none.</summary>
    private void PlaceFirstObjective()
    {
        foreach (var alliance in PlayRules.PlayedAlliances(_copy.Pack))
        {
            var rules = _copy.Pack.Objectives.GetValueOrDefault(alliance)?.Victory ?? [];
            Use(new PlaceObjective(alliance, rules.Count > 0 ? 0 : null));
            return;
        }
        Use(new Choose());
    }

    private void Press(Tile tile)
    {
        switch (_tool)
        {
            case Choose:
                // Keep the selected unit if it is here, so one of two overlapping units can be dragged away.
                var here = UnitsAt(tile);
                _pressSelected = _selected is null || !here.Contains(_selected);
                if (_pressSelected) Select(here.FirstOrDefault());
                _dragFrom = _selected is null ? null : tile;
                break;
            case Paint paint:
                PaintTile(tile, paint);
                break;
            case Add when _copy.Pack.CanAddUnit():
                var (pack, id) = _copy.Pack.AddUnit(Selected, tile);
                _tool = new Choose();
                _selected = id;
                _copy.Edit("Add unit", pack);
                break;
            case MoveUnit move:
                Use(new Choose());
                MoveTo(move.Id, tile);
                break;
            case PlaceObjective place:
                Use(new Choose());
                var rule = new SeizeRule(tile);
                if (place.Index is { } index) _copy.Edit("Move objective", _copy.Pack.SetVictory(place.Alliance, index, rule));
                else _copy.Edit("Add objective", _copy.Pack.AddVictory(place.Alliance, rule));
                break;
        }
    }

    private void Drag(Tile tile)
    {
        if (_tool is Paint paint) PaintTile(tile, paint);
        else if (_dragFrom is not null)
        {
            _dragTo = tile;
            ShowBoard();
        }
    }

    private void Release(Tile? tile)
    {
        var (from, dragged) = (_dragFrom, _dragTo is not null);
        (_dragFrom, _dragTo) = (null, null);
        _copy.EndStroke();
        if (from is { } start && tile is { } end && _selected is { } id)
        {
            if (end != start) MoveTo(id, end);
            else if (!dragged && UnitsAt(end) is { Count: > 1 } stack) SelectNext(stack, id);
        }
        ShowBoard();
    }

    /// <summary>A plain click on overlapping units goes round them, starting with the one on top.</summary>
    private void SelectNext(List<string> stack, string current)
    {
        // The press may have just selected this one, in which case the click has done its work.
        if (_pressSelected) return;
        Select(stack[(stack.IndexOf(current) + 1) % stack.Count]);
    }

    private void CancelDrag()
    {
        (_dragFrom, _dragTo) = (null, null);
        _copy.EndStroke();
        ShowBoard();
    }

    private void PaintTile(Tile tile, Paint paint) =>
        _copy.Edit($"Paint {_copy.Pack.Terrain[paint.Symbol].Id}", _copy.Pack.Paint(tile, paint.Symbol), "paint");

    private void MoveTo(string id, Tile tile) => _copy.Edit(
        $"Move {_copy.Pack.Units.Single(u => u.Id == id).Name}", _copy.Pack.ChangeUnit(id, u => u with { Tile = tile }));

    private Unit? Selected => _copy.Pack.Units.FirstOrDefault(u => u.Id == _selected);

    private List<string> UnitsAt(Tile tile) => _copy.Pack.Units.Where(u => u.Tile == tile).Select(u => u.Id).ToList();

    private Unit? UnitOf(Problem problem) =>
        _copy.Pack.Units.Index().FirstOrDefault(u => problem.At == Problem.Path("units", u.Index, "tile")).Item;

    private void Refresh()
    {
        if (Selected is null) _selected = null;
        if (_tool is MoveUnit move && _copy.Pack.Units.All(u => u.Id != move.Id)
            || _tool is Paint paint && !_copy.Pack.Terrain.ContainsKey(paint.Symbol)
            || _tool is PlaceObjective place && (_copy.Pack.Objectives.GetValueOrDefault(place.Alliance)?.Victory.Count ?? 0) <= (place.Index ?? -1))
            _tool = new Choose();

        _refreshing = true;
        ShowTools();
        ShowUnits();
        ShowProblems();
        ShowForms();
        _refreshing = false;
        ShowBoard();
        ShowHint();
    }

    private void ShowTools()
    {
        var shape = string.Join("\n", _copy.Pack.Terrain.Select(t => t.Key + t.Value.Id));
        if (shape != _paletteShape)
        {
            _paletteShape = shape;
            Palette.Children.Clear();
            // A longer symbol cannot appear in the grid, so it cannot be painted.
            foreach (var (symbol, terrain) in _copy.Pack.Terrain.Where(t => t.Key.Length == 1))
                Palette.Children.Add(PaintButton(symbol, terrain));
        }
        SelectTool.IsChecked = _tool is Choose or MoveUnit;
        AddTool.IsChecked = _tool is Add;
        AddTool.IsEnabled = _copy.Pack.CanAddUnit();
        ObjectiveTool.IsChecked = _tool is PlaceObjective;
        foreach (var button in Palette.Children.OfType<RadioButton>())
            button.IsChecked = _tool is Paint paint && paint.Symbol == (string)button.Tag!;
    }

    private RadioButton PaintButton(string symbol, Terrain terrain)
    {
        var image = new Image { Source = Skin?.Terrain(terrain.Id), Width = 24, Height = 24 };
        RenderOptions.SetBitmapInterpolationMode(image, BitmapInterpolationMode.None);
        var button = new RadioButton
        {
            GroupName = "Tools", Tag = symbol,
            Content = new StackPanel
            {
                Orientation = Orientation.Horizontal, Spacing = 6,
                Children = { image, new TextBlock { Text = terrain.Id, VerticalAlignment = VerticalAlignment.Center } },
            },
        };
        button.Click += (_, _) => Use(new Paint(symbol));
        return button;
    }

    private void ShowUnits()
    {
        var wrong = _copy.Problems.Select(UnitOf).OfType<Unit>().Select(u => u.Id).ToHashSet();
        // Change the items in place: the list may be in the middle of reporting a click on one of them.
        while (UnitList.Items.Count > _copy.Pack.Units.Count) UnitList.Items.RemoveAt(UnitList.Items.Count - 1);
        while (UnitList.Items.Count < _copy.Pack.Units.Count) UnitList.Items.Add(new ListBoxItem { Padding = new(6, 3) });
        foreach (var (i, unit) in _copy.Pack.Units.Index())
        {
            var item = (ListBoxItem)UnitList.Items[i]!;
            item.Tag = unit.Id;
            item.Content = $"{(wrong.Contains(unit.Id) ? "! " : "")}{unit.Name} ({unit.Faction})";
            item.Foreground = wrong.Contains(unit.Id) ? Brushes.Salmon : Brushes.White;
        }
        UnitList.SelectedIndex = _copy.Pack.Units.Index().Where(u => u.Item.Id == _selected).Select(u => u.Index).DefaultIfEmpty(-1).First();
    }

    private void ShowProblems()
    {
        var count = _copy.Problems.Count;
        ProblemPanel.IsVisible = count > 0;
        ProblemTitle.Text = count == 1 ? "Fix 1 problem to play" : $"Fix {count} problems to play";
        ProblemList.Children.Clear();
        foreach (var problem in _copy.Problems)
        {
            var subject = UnitOf(problem) is { } unit ? $"{unit.Name}: " : "";
            var button = new Button
            {
                Tag = problem, HorizontalAlignment = HorizontalAlignment.Stretch,
                Content = new TextBlock { Text = subject + problem.Explain(), TextWrapping = TextWrapping.Wrap, FontSize = 12 },
            };
            ToolTip.SetTip(button, $"{problem.At}. Click to go there.");
            button.Click += (_, _) => Visit(problem);
            ProblemList.Children.Add(button);
        }
    }

    private void ShowForms()
    {
        var size = (_copy.Pack.Grid[0].Length, _copy.Pack.Grid.Count);
        if (_selected is null) _unitForm = null;
        else if (_unitForm?.Id != _selected || _unitForm.MapSize != size)
            _unitForm = new UnitForm(_copy, _selected, () => Skin?.SpriteNames ?? []);
        UnitHost.Content = _unitForm;
        _unitForm?.Refresh();
        UnitTitle.Text = Selected is { } unit ? $"Unit: {unit.Name}" : "Select a unit to edit it";
        UnitButtons.IsVisible = _selected is not null;
        _rules.Refresh();
    }

    private void ShowBoard()
    {
        var pack = _copy.Pack;
        var problems = _copy.Problems.Select(UnitOf).OfType<Unit>().Select(u => u.Tile).ToHashSet();
        foreach (var (alliance, rules) in pack.Objectives)
            foreach (var (i, rule) in rules.Victory.Index())
                if (rule is SeizeRule seize && _copy.Problems.Any(p =>
                        (p.At + "/").StartsWith(Problem.Path("objectives", alliance, "victory", i) + "/", StringComparison.Ordinal)))
                    problems.Add(seize.Tile);

        Board.Scene = new BoardScene(
            pack,
            pack.Units.Select(u => new BoardUnit(u.Sprite, u.Faction, u.Tile, u.Hp, u.Hp)).ToList(),
            BoardScene.ObjectivesOf(pack))
        {
            Selected = Selected?.Tile,
            Destination = _dragTo,
            Problems = problems,
        };
    }

    private void ShowHint()
    {
        var pack = _copy.Pack;
        var tool = _tool switch
        {
            Paint paint => $"Click or drag to paint {pack.Terrain[paint.Symbol].Id}.",
            Add => Selected is { } unit ? $"Click a tile to add a copy of {unit.Name}." : "Click a tile to add a unit.",
            MoveUnit => "Click the tile to move this unit to. Esc cancels.",
            PlaceObjective => "Click the tile that must be seized. Esc cancels.",
            _ => "Click a unit to select it, or drag it to move it.",
        };
        var place = _hovered is { } tile && tile.Row < pack.Grid.Count && tile.Column < pack.Grid[0].Length
            ? $"   Tile ({tile}) is {Ground(pack.Terrain[pack.Grid[tile.Row][tile.Column].ToString()])}."
            : "";
        Hint.Text = tool + place;
    }

    private static string Ground(Terrain terrain) => terrain.Cost is { } cost
        ? $"{terrain.Id}: cost {cost}, defence {terrain.Defense:+0;-0;0}, dodge {terrain.Dodge:+0;-0;0}"
        : $"{terrain.Id}: cannot be entered";
}
