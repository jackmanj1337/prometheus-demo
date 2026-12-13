using Prometheus.Presentation;

namespace Prometheus.Editor;

/// <summary>Skins chosen from a folder, beside the supplied ones.</summary>
public static class SkinFiles
{
    public static SkinSource From(string file) => new(SuppliedContent.SkinName(file), () => Load(file));

    private static Skin Load(string file)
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
