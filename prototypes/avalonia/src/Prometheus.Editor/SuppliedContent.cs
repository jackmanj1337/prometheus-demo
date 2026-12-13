using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>The battle and skins supplied beside the app, and skins chosen from elsewhere.</summary>
public static class SuppliedContent
{
    private static string Folder => Path.Combine(AppContext.BaseDirectory, "content");

    public static Pack ReferencePack() => PackFile.Open(File.ReadAllText(Path.Combine(Folder, "reference-battle.json"))).Pack!;

    /// <summary>The supplied skin files, with the default first.</summary>
    public static IReadOnlyList<string> SkinFiles() =>
        Directory.GetFiles(Path.Combine(Folder, "art"), "skin-*.json")
            .OrderBy(file => Path.GetFileName(file) != "skin-default.json").ThenBy(file => file, StringComparer.Ordinal).ToList();

    public static Skin LoadSkin(string file)
    {
        var folder = Path.GetDirectoryName(Path.GetFullPath(file))! + Path.DirectorySeparatorChar;
        return new Skin(File.ReadAllText(file), image =>
        {
            var path = Path.GetFullPath(Path.Combine(folder, image));
            // A skin may come from someone else, so it may read only its own folder.
            return path.StartsWith(folder, StringComparison.Ordinal) ? File.OpenRead(path) : throw new FileNotFoundException();
        });
    }
}
