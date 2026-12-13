using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;

namespace Prometheus.Simulation;

/// <summary>
/// Reads and writes the shared files. Uses generated code, not reflection, so a trimmed browser build can work.
/// </summary>
public static class Json
{
    public static Pack ReadPack(string json) => Read(json, JsonTypes.Default.Pack);

    public static IReadOnlyList<Script> ReadScripts(string json) =>
        Read(json, JsonTypes.Default.IReadOnlyListScript);

    public static string Write(BattleLog log) => JsonSerializer.Serialize(log, JsonTypes.Default.BattleLog) + "\n";

    private static T Read<T>(string json, JsonTypeInfo<T> type) =>
        JsonSerializer.Deserialize(json, type) ?? throw new JsonException("The file holds only null.");
}

[JsonSourceGenerationOptions(
    PropertyNamingPolicy = JsonKnownNamingPolicy.SnakeCaseLower,
    UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow,
    RespectNullableAnnotations = true,
    RespectRequiredConstructorParameters = true,
    AllowOutOfOrderMetadataProperties = true,
    AllowDuplicateProperties = false,
    WriteIndented = true,
    NewLine = "\n",
    Converters =
    [
        typeof(TileConverter),
        typeof(SnakeCase<AttackStat>), typeof(SnakeCase<DefenseStat>), typeof(SnakeCase<Controller>),
        typeof(SnakeCase<ActionKind>), typeof(SnakeCase<RejectReason>),
        typeof(SnakeCase<Outcome>), typeof(SnakeCase<EndReason>),
    ])]
[JsonSerializable(typeof(Pack))]
[JsonSerializable(typeof(IReadOnlyList<Script>))]
[JsonSerializable(typeof(BattleLog))]
internal sealed partial class JsonTypes : JsonSerializerContext;

internal sealed class SnakeCase<T>()
    : JsonStringEnumConverter<T>(JsonNamingPolicy.SnakeCaseLower, allowIntegerValues: false)
    where T : struct, Enum;

internal sealed class TileConverter : JsonConverter<Tile>
{
    public override Tile Read(ref Utf8JsonReader reader, Type type, JsonSerializerOptions options)
    {
        if (reader.TokenType != JsonTokenType.StartArray) throw new JsonException("A tile is [column, row].");
        var column = Number(ref reader);
        var row = Number(ref reader);
        if (!reader.Read() || reader.TokenType != JsonTokenType.EndArray)
            throw new JsonException("A tile is [column, row].");
        return new Tile(column, row);
    }

    public override void Write(Utf8JsonWriter writer, Tile tile, JsonSerializerOptions options)
    {
        writer.WriteStartArray();
        writer.WriteNumberValue(tile.Column);
        writer.WriteNumberValue(tile.Row);
        writer.WriteEndArray();
    }

    private static int Number(ref Utf8JsonReader reader) =>
        reader.Read() && reader.TokenType == JsonTokenType.Number && reader.TryGetInt32(out var value)
            ? value
            : throw new JsonException("A tile is two whole numbers.");
}
