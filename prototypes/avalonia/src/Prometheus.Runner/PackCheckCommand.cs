using Prometheus.Simulation;

namespace Prometheus.Runner;

public static class PackCheckCommand
{
    /// <summary>Print a pack's problems as JSON. Returns 0 when it can be played, 1 when it cannot, 2 when unread.</summary>
    public static int Run(string packFile, TextWriter output, TextWriter errors)
    {
        string text;
        try
        {
            text = File.ReadAllText(packFile);
        }
        catch (Exception problem) when (problem is IOException or UnauthorizedAccessException)
        {
            errors.WriteLine($"The pack could not be read: {problem.Message}");
            return 2;
        }

        var check = PackFile.Open(text);
        output.Write(Json.Write(check.Report));
        foreach (var problem in check.Problems) errors.WriteLine($"{problem.At}: {problem.Explain()}");
        return check.CanPlay ? 0 : 1;
    }
}
