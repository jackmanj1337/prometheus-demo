using Avalonia.Controls;
using Avalonia.Media;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>How each alliance wins and loses, with each problem beside its rule.</summary>
/// <param name="pickTile">Asks for a click on the map, to move a seize rule or, without an index, to add one.</param>
internal sealed class RulesForm(WorkingCopy copy, Action<string, int?> pickTile) : StackPanel
{
    private readonly List<(string Path, Control Control)> _places = [];
    private readonly List<Action> _refresh = [];
    private string? _shape;

    /// <summary>The control that fixes a problem, or null when it is not about a rule.</summary>
    public Control? PlaceOf(Problem problem) =>
        _places.Find(place => IsAt(problem, place.Path)).Control;

    public void Refresh()
    {
        var alliances = PlayRules.PlayedAlliances(copy.Pack).Union(copy.Pack.Objectives.Keys).ToList();
        // Keep the controls while the rules are of the same kinds, so a field being typed in keeps its focus.
        var shape = string.Join("\n", alliances.SelectMany(a => RulesOf(a).Victory.Cast<object>().Concat(RulesOf(a).Defeat)
            .Select(rule => rule.GetType().Name).Prepend(a)));
        if (shape != _shape)
        {
            _shape = shape;
            Children.Clear();
            _places.Clear();
            _refresh.Clear();
            foreach (var alliance in alliances) Build(alliance);
        }
        foreach (var refresh in _refresh) refresh();
    }

    private Objectives RulesOf(string alliance) =>
        copy.Pack.Objectives.GetValueOrDefault(alliance) ?? new Objectives([], []);

    private void Build(string alliance)
    {
        Heading($"{alliance} win by");
        var victory = Problem.Path("objectives", alliance, "victory");
        if (RulesOf(alliance).Victory.Count == 0)
        {
            Note(victory);
            PickButton("Add a Seize objective…", victory, () => pickTile(alliance, null));
        }
        foreach (var (i, rule) in RulesOf(alliance).Victory.Index())
            if (rule is SeizeRule)
            {
                var text = new TextBlock();
                _refresh.Add(() => text.Text = $"Seizing tile ({((SeizeRule)RulesOf(alliance).Victory[i]).Tile})");
                Children.Add(text);
                var path = victory + Problem.Path(i);
                Note(path);
                PickButton("Move objective on map…", path, () => pickTile(alliance, i));
            }

        if (RulesOf(alliance).Defeat.Count > 0) Heading($"{alliance} lose when");
        foreach (var (i, rule) in RulesOf(alliance).Defeat.Index())
        {
            var path = Problem.Path("objectives", alliance, "defeat", i);
            void Set(string name, DefeatRule next) => copy.Edit(name, copy.Pack.SetDefeat(alliance, i, next), path);
            switch (rule)
            {
                case ProtectRule:
                    Add(path, Field.Choice("This unit falls", () => copy.Pack.Units.Select(u => u.Id),
                        () => ((ProtectRule)RulesOf(alliance).Defeat[i]).Unit, v => Set("Protected unit", new ProtectRule(v))));
                    break;
                case TurnLimitRule:
                    Add(path, Field.Number("This turn is over", 1, 999, () => ((TurnLimitRule)RulesOf(alliance).Defeat[i]).Turns,
                        v => Set("Turn limit", new TurnLimitRule(v)), copy.EndStroke));
                    break;
            }
        }
    }

    private static bool IsAt(Problem problem, string path) => (problem.At + "/").StartsWith(path + "/", StringComparison.Ordinal);

    private void Heading(string text) =>
        Children.Add(new TextBlock { Text = text, FontWeight = FontWeight.SemiBold, Margin = new(0, 8, 0, 4) });

    private void Note(string path)
    {
        var note = new TextBlock { Foreground = Brushes.Salmon, TextWrapping = TextWrapping.Wrap, FontSize = 12 };
        Children.Add(note);
        _refresh.Add(() =>
        {
            note.Text = string.Join("\n", copy.Problems.Where(p => IsAt(p, path)).Select(p => p.Explain()));
            note.IsVisible = note.Text.Length > 0;
        });
    }

    private void PickButton(string text, string path, Action press)
    {
        var button = new Button { Content = text, Margin = new(0, 2, 0, 4) };
        button.Click += (_, _) => press();
        Children.Add(button);
        _places.Add((path, button));
    }

    private void Add(string path, Field field)
    {
        Children.Add(field);
        _places.Add((path, field.Input));
        _refresh.Add(() => field.Refresh(copy.Problems.Where(p => IsAt(p, path))));
    }
}
