using Prometheus.Simulation;

namespace Prometheus.Runner;

public static class ScriptFiles
{
    /// <summary>Play every script and write one log each. Returns 0 only when all of them ran.</summary>
    public static int Run(string packFile, string scriptsFile, string folder, TextWriter output, TextWriter errors)
    {
        PackCheck check;
        IReadOnlyList<Script> scripts;
        try
        {
            check = PackFile.Open(File.ReadAllText(packFile));
            if (check.Pack is null) throw new InvalidDataException($"the pack cannot open. {Describe(check)}");
            scripts = Json.ReadScripts(File.ReadAllText(scriptsFile));
            CheckNames(scripts);
            Directory.CreateDirectory(folder);
        }
        catch (Exception problem)
        {
            errors.WriteLine($"Nothing was run: {problem.Message}");
            return 1;
        }

        var failed = 0;
        foreach (var script in scripts)
        {
            var file = Path.Combine(folder, script.Id + ".json");
            try
            {
                File.Delete(file); // An old log must not pass for the result of a script that failed.
                if (script.Setup is null && !check.CanPlay)
                    throw new InvalidDataException($"the pack has problems that block play. {Describe(check)}");
                File.WriteAllText(file, Json.Write(script.Play(check.Pack)));
            }
            catch (Exception problem)
            {
                failed++;
                errors.WriteLine($"{script.Id} could not run: {problem.Message}");
            }
        }
        output.WriteLine($"{scripts.Count - failed} of {scripts.Count} scripts ran.");
        return failed == 0 ? 0 : 1;
    }

    private static string Describe(PackCheck check) => string.Join(" ", check.Problems.Select(p => $"{p.At}: {p.Explain()}"));

    /// <summary>IDs become file names, so they must be distinct and stay inside the output folder.</summary>
    private static void CheckNames(IReadOnlyList<Script> scripts)
    {
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var id in scripts.Select(s => s.Id))
        {
            if (id.Length == 0 || id.Any(c => !char.IsAsciiLetterOrDigit(c) && c is not ('_' or '-')))
                throw new InvalidDataException($"Script ID '{id}' may use only letters, digits, '_' and '-'.");
            if (!seen.Add(id)) throw new InvalidDataException($"Two scripts share the ID '{id}'.");
        }
    }
}
