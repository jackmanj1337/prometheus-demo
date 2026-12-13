using System.Text;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>
/// The pack being edited, with its history and file. Packs never change in place, so undo keeps whole packs
/// and a battle launched from one cannot alter it. Knows nothing about the interface.
/// </summary>
public sealed class WorkingCopy
{
    private sealed record Step(string Name, Pack Before, Pack After);

    private readonly List<Step> _steps = [];
    private int _done;
    private string? _stroke;
    private string _text = "";
    private string _savedText = "";

    public WorkingCopy(Pack pack)
    {
        Pack = pack;
        Load(pack, null);
    }

    public Pack Pack { get; private set; }
    public IReadOnlyList<Problem> Problems { get; private set; } = [];
    /// <summary>Where Save writes, or null when a place must be chosen first.</summary>
    public string? SavedAs { get; private set; }
    public bool HasUnsavedChanges => _text != _savedText;
    public bool CanPlay => Problems.Count == 0;
    /// <summary>What Undo would reverse, or null when there is nothing.</summary>
    public string? UndoName => _done > 0 ? _steps[_done - 1].Name : null;
    public string? RedoName => _done < _steps.Count ? _steps[_done].Name : null;

    public event Action? Changed;

    /// <summary>Open a file. If it is refused or unreadable, this copy, its history and its file stay as they were.</summary>
    public PackCheck Open(string file)
    {
        var check = PackFile.Open(ReadText(file));
        if (check.Pack is not null) Load(check.Pack, file);
        return check;
    }

    /// <summary>
    /// Make an edit. Consecutive edits with the same stroke, such as one drag of the brush or one visit to a
    /// field, are undone together.
    /// </summary>
    public void Edit(string name, Pack next, string? stroke = null)
    {
        var text = Json.Write(next);
        if (text == _text) return;
        _steps.RemoveRange(_done, _steps.Count - _done);
        if (stroke is not null && stroke == _stroke && _done > 0)
        {
            // Typing a value and then the old one again leaves nothing to undo.
            if (Json.Write(_steps[^1].Before) == text)
            {
                _steps.RemoveAt(_steps.Count - 1);
                _stroke = null;
            }
            else _steps[^1] = _steps[^1] with { After = next };
        }
        else
        {
            _steps.Add(new Step(name, Pack, next));
            _stroke = stroke;
        }
        _done = _steps.Count;
        Show(next);
    }

    public void EndStroke() => _stroke = null;

    public void Undo()
    {
        if (_done == 0) return;
        EndStroke();
        Show(_steps[--_done].Before);
    }

    public void Redo()
    {
        if (_done == _steps.Count) return;
        EndStroke();
        Show(_steps[_done++].After);
    }

    /// <summary>Write beside the file and then swap, so a failure leaves the old file whole.</summary>
    public void Save(string file)
    {
        var part = file + ".part";
        try
        {
            File.WriteAllText(part, _text);
            File.Move(part, file, overwrite: true);
        }
        catch
        {
            if (File.Exists(part)) File.Delete(part);
            throw;
        }
        SavedAs = file;
        _savedText = _text;
        EndStroke();
        Changed?.Invoke();
    }

    /// <summary>Refuses damaged text, which would otherwise be replaced silently and then saved.</summary>
    private static string ReadText(string file)
    {
        using var reader = new StreamReader(file, new UTF8Encoding(false, throwOnInvalidBytes: true));
        return reader.ReadToEnd();
    }

    private void Load(Pack pack, string? file)
    {
        _steps.Clear();
        _done = 0;
        EndStroke();
        SavedAs = file;
        _savedText = Json.Write(pack);
        Show(pack);
    }

    private void Show(Pack pack)
    {
        Pack = pack;
        _text = Json.Write(pack);
        Problems = PlayRules.Check(pack);
        Changed?.Invoke();
    }
}
