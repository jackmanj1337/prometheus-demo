using System.Text.Json;
using System.Text.Json.Serialization;
using Avalonia;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>A skin file: images and colours for the names a pack uses. Image paths start at the file's folder.</summary>
public sealed record SkinFile(
    int FormatVersion, string Name, int TileSize, UnitFrame UnitFrame,
    IReadOnlyDictionary<string, string> Terrain, string Objective,
    IReadOnlyDictionary<string, string> TeamRings, IReadOnlyDictionary<string, string> Sprites);

/// <param name="GroundLine">The frame line that sits on the bottom edge of the unit's tile.</param>
/// <param name="Rows">The direction each row of a unit image shows.</param>
public sealed record UnitFrame(int Width, int Height, int GroundLine, IReadOnlyList<string> Rows);

/// <summary>
/// Loaded art. Anything missing gives null, which the board draws as an obvious placeholder, so art can never stop play.
/// </summary>
public sealed class Skin
{
    private readonly SkinFile _file;
    private readonly Dictionary<string, Bitmap> _images = [];
    private readonly List<string> _missingImages = [];

    /// <param name="open">Opens an image by its path in the skin file. Any failure means it is missing.</param>
    public Skin(string json, Func<string, Stream> open)
    {
        _file = JsonSerializer.Deserialize(json, SkinJson.Default.SkinFile) ?? throw new JsonException("The skin is empty.");
        if (_file.FormatVersion != 1) throw new InvalidDataException("This skin uses an unknown format version.");
        if (_file.TileSize < 1 || _file.UnitFrame.Width < 1 || _file.UnitFrame.Height < 1)
            throw new InvalidDataException("Tile and frame sizes must be at least 1.");

        foreach (var path in _file.Terrain.Values.Concat(_file.Sprites.Values).Append(_file.Objective).Distinct())
        {
            try
            {
                using var stream = open(path);
                _images[path] = new Bitmap(stream);
            }
            catch (Exception)
            {
                _missingImages.Add(path);
            }
        }
    }

    public string Name => _file.Name;
    public int TileSize => _file.TileSize;
    public UnitFrame Frame => _file.UnitFrame;
    public IEnumerable<string> SpriteNames => _file.Sprites.Keys;
    public Bitmap? Objective => Image(_file.Objective);

    /// <summary>The first frame of the row that faces the viewer.</summary>
    public Rect FrontFrame => new(
        0, Math.Max(0, Frame.Rows.Index().FirstOrDefault(row => row.Item == "down").Index) * Frame.Height,
        Frame.Width, Frame.Height);

    public Bitmap? Terrain(string id) => Image(_file.Terrain.GetValueOrDefault(id));

    public Bitmap? Sprite(string name) =>
        Image(_file.Sprites.GetValueOrDefault(name)) is { } image && new Rect(image.Size).Contains(FrontFrame) ? image : null;

    public Color? Ring(string faction) =>
        _file.TeamRings.TryGetValue(faction, out var text) && Color.TryParse(text, out var color) ? color : null;

    /// <summary>What this skin cannot show for a pack, in words for the person using it.</summary>
    public IReadOnlyList<string> Missing(Pack pack)
    {
        var messages = _missingImages.Select(path => $"The image {path} could not be loaded.").ToList();
        void Need(bool found, string what)
        {
            if (!found) messages.Add($"This skin has no {what}.");
        }
        foreach (var id in pack.Terrain.Values.Select(t => t.Id).Distinct()) Need(_file.Terrain.ContainsKey(id), $"terrain called {id}");
        foreach (var name in pack.Units.Select(u => u.Sprite).Distinct()) Need(_file.Sprites.ContainsKey(name), $"sprite called {name}");
        foreach (var id in pack.Factions.Select(f => f.Id)) Need(Ring(id) is not null, $"usable ring colour for {id}");
        return messages;
    }

    private Bitmap? Image(string? path) => path is null ? null : _images.GetValueOrDefault(path);
}

[JsonSourceGenerationOptions(
    PropertyNamingPolicy = JsonKnownNamingPolicy.SnakeCaseLower,
    RespectNullableAnnotations = true,
    RespectRequiredConstructorParameters = true)]
[JsonSerializable(typeof(SkinFile))]
internal sealed partial class SkinJson : JsonSerializerContext;
