using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>
/// A labelled control tied to one value. It applies each valid change at once, so there is never text on screen
/// that Save or Play would miss, and shows problems underneath.
/// </summary>
internal sealed class Field : StackPanel
{
    private readonly TextBlock _note = new()
    {
        Foreground = Brushes.Salmon, TextWrapping = TextWrapping.Wrap, IsVisible = false, FontSize = 12,
    };
    private readonly Action _show;
    private string? _inputNote;
    private string? _problemNote;

    private Field(string label, Control input, Action show)
    {
        _show = show;
        Input = input;
        Margin = new Thickness(0, 0, 8, 6);
        AutomationProperties.SetName(input, label);
        if (input is not CheckBox) Children.Add(new TextBlock { Text = label, FontSize = 12, Opacity = 0.8 });
        Children.Add(input);
        Children.Add(_note);
    }

    public Control Input { get; }

    /// <summary>Show the pack's value and any problems at this field.</summary>
    public void Refresh(IEnumerable<Problem> problems)
    {
        _show();
        _problemNote = string.Join("\n", problems.Select(p => p.Explain()));
        ShowNote();
    }

    private void ShowNote()
    {
        _note.Text = _inputNote ?? _problemNote;
        _note.IsVisible = !string.IsNullOrEmpty(_note.Text);
    }

    /// <param name="done">Called when the person leaves the field, so that the next visit is a separate undo step.</param>
    public static Field Number(string label, int least, int most, Func<int> get, Action<int> set, Action done) => Typed(
        label, () => $"{get()}", text => int.TryParse(text, out var value) && value >= least && value <= most ? $"{value}" : null,
        value => set(int.Parse(value)), $"Whole number, {least} to {most}", done);

    public static Field Text(string label, Func<string> get, Action<string> set, Action done) =>
        Typed(label, get, text => text, set, "", done);

    /// <param name="read">Turns typed text into the value's usual form, or null when it is not valid.</param>
    private static Field Typed(
        string label, Func<string> get, Func<string, string?> read, Action<string> set, string hint, Action done)
    {
        var box = new TextBox { MinHeight = 28, Padding = new Thickness(6, 3) };
        var showing = false;
        var shown = "";
        Field field = null!;

        void Put(string text)
        {
            showing = true;
            box.Text = text;
            showing = false;
            field._inputNote = null;
        }

        field = new Field(label, box, () =>
        {
            shown = get();
            // Leave the text alone while it already means this value, so typing is not disturbed.
            if (!box.IsFocused || read(box.Text ?? "") != shown) Put(shown);
        });
        box.TextChanging += (_, _) =>
        {
            if (showing) return;
            var value = read(box.Text ?? "");
            field._inputNote = value is null ? hint : null;
            field.ShowNote();
            if (value is not null) set(value);
        };
        box.LostFocus += (_, _) =>
        {
            done();
            Put(shown); // Not get(): the value may be gone by now, with its unit.
            field.ShowNote();
        };
        return field;
    }

    /// <summary>A choice from a list. A value that is not on the list is still shown.</summary>
    public static Field Choice(string label, Func<IEnumerable<string>> options, Func<string> get, Action<string> set)
    {
        var box = new ComboBox { HorizontalAlignment = HorizontalAlignment.Stretch, MinHeight = 28 };
        var showing = false;
        box.SelectionChanged += (_, _) =>
        {
            if (!showing && box.SelectedItem is string value) set(value);
        };
        return new Field(label, box, () =>
        {
            showing = true;
            var items = options().Append(get()).Distinct().ToList();
            if (box.ItemsSource is not List<string> old || !old.SequenceEqual(items)) box.ItemsSource = items;
            box.SelectedItem = get();
            showing = false;
        });
    }

    public static Field Tick(string label, Func<bool> get, Action<bool> set)
    {
        var box = new CheckBox { Content = label };
        box.IsCheckedChanged += (_, _) =>
        {
            if (box.IsChecked is { } value && value != get()) set(value);
        };
        return new Field(label, box, () => box.IsChecked = get());
    }
}
