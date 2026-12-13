using System.Reflection;
using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <param name="Load">Throws when the skin file itself cannot be used. Missing images never throw.</param>
public sealed record SkinSource(string Name, Func<Skin> Load);

/// <summary>The shared battle, skins and test starts, built into the program so that a browser has them too.</summary>
public static class SuppliedContent
{
    private static readonly Assembly Home = typeof(SuppliedContent).Assembly;

    /// <summary>Embedded files by their path in milestone-0. Windows builds record back slashes.</summary>
    private static readonly Dictionary<string, string> Files =
        Home.GetManifestResourceNames().ToDictionary(name => name.Replace('\\', '/'));

    public static string ReferencePackText => ReadText("content/reference-battle.json");

    public static Pack ReferencePack() => PackFile.Open(ReferencePackText).Pack!;

    /// <summary>Scripts that begin from a prepared state, for trying one rule without playing up to it.</summary>
    public static IReadOnlyList<Script> TestStarts() =>
        Json.ReadScripts(ReadText("content/action-scripts.json")).Where(script => script.Setup is not null).ToList();

    /// <summary>The supplied skins, with the default first.</summary>
    public static IReadOnlyList<SkinSource> Skins { get; } = Files.Keys
        .Where(path => path.StartsWith("content/art/skin-", StringComparison.Ordinal) && path.EndsWith(".json", StringComparison.Ordinal))
        .OrderBy(path => path != "content/art/skin-default.json").ThenBy(path => path, StringComparer.Ordinal)
        .Select(path => new SkinSource(SkinName(path), () => new Skin(ReadText(path), image => Open("content/art/" + image))))
        .ToList();

    /// <summary>The short name for a skin file: skin-default.json is default.</summary>
    public static string SkinName(string path) => Path.GetFileNameWithoutExtension(path).Replace("skin-", "");

    private static Stream Open(string path) =>
        Files.TryGetValue(path, out var name) ? Home.GetManifestResourceStream(name)! : throw new FileNotFoundException(path);

    private static string ReadText(string path)
    {
        using var reader = new StreamReader(Open(path));
        return reader.ReadToEnd();
    }
}
