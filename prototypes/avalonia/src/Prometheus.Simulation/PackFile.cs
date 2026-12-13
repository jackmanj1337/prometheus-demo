using System.Text.Json;
using System.Text.Json.Serialization.Metadata;

namespace Prometheus.Simulation;

/// <summary>The result of reading a pack: the pack and what blocks play, or the one reason it cannot open.</summary>
public sealed record PackCheck(Pack? Pack, IReadOnlyList<Problem> Problems)
{
    public bool CanPlay => Pack is not null && Problems.Count == 0;
    public PackReport Report => new(Pack is not null, Problems);
}

/// <summary>The headless command's output, named like the shared broken-pack answers.</summary>
public sealed record PackReport(bool OpensForEditing, IReadOnlyList<Problem> Problems);

/// <summary>
/// Opens a pack's text and reports the first problem that stops it. Field names and types come from the
/// <see cref="Pack"/> records, so a new field is checked here without another list to update.
/// </summary>
public static class PackFile
{
    public static PackCheck Open(string text)
    {
        try
        {
            using var document = JsonDocument.Parse(text, new JsonDocumentOptions { AllowDuplicateProperties = false });
            CheckVersion(document.RootElement);
            CheckFormat(document.RootElement);
            var pack = Json.ReadPack(text);
            CheckReferences(pack);
            CheckDuplicates(pack);
            return new PackCheck(pack, PlayRules.Check(pack));
        }
        catch (RefusedException refusal)
        {
            return new PackCheck(null, [refusal.Problem]);
        }
        // InvalidOperationException: text holding half of a surrogate pair parses, but cannot be read.
        catch (Exception problem) when (problem is JsonException or InvalidOperationException)
        {
            return new PackCheck(null, [new Problem(ProblemCode.InvalidJson, "")]);
        }
    }

    private sealed class RefusedException(ProblemCode code, string at) : Exception
    {
        public Problem Problem { get; } = new(code, at);
    }

    private static void CheckVersion(JsonElement root)
    {
        if (root.ValueKind != JsonValueKind.Object) throw new RefusedException(ProblemCode.WrongType, "");
        if (!root.TryGetProperty("format_version", out var version))
            throw new RefusedException(ProblemCode.MissingField, "/format_version");
        if (version.ValueKind != JsonValueKind.Number || !version.TryGetInt32(out var number) || number != 1)
            throw new RefusedException(ProblemCode.UnknownVersion, "/format_version");
    }

    private static void CheckFormat(JsonElement root)
    {
        // A wrong choice is an unknown reference, which is reported only once the format and grid are sound.
        var wrongChoices = new List<string>();
        CheckValue(root, typeof(Pack), "", wrongChoices);

        foreach (var weapon in root.GetProperty("weapons").EnumerateObject())
            if (weapon.Value.GetProperty("range").GetArrayLength() != 2)
                throw new RefusedException(ProblemCode.WrongType, Problem.Path("weapons", weapon.Name, "range"));

        var rows = root.GetProperty("grid").EnumerateArray().Select(row => row.GetString()!.Length).ToList();
        if (rows.Count == 0) throw new RefusedException(ProblemCode.UnevenGrid, "/grid");
        for (var i = 0; i < rows.Count; i++)
            if (rows[i] == 0 || rows[i] != rows[0])
                throw new RefusedException(ProblemCode.UnevenGrid, Problem.Path("grid", i));

        if (wrongChoices.Count > 0) throw new RefusedException(ProblemCode.UnknownReference, wrongChoices[0]);
    }

    private static void CheckValue(JsonElement value, Type type, string at, List<string> wrongChoices)
    {
        void Require(bool holds)
        {
            if (!holds) throw new RefusedException(ProblemCode.WrongType, at);
        }

        if (Nullable.GetUnderlyingType(type) is { } inner)
        {
            if (value.ValueKind == JsonValueKind.Null) return;
            type = inner;
        }

        if (type == typeof(string)) Require(value.ValueKind == JsonValueKind.String && value.GetString() is not null);
        else if (type == typeof(bool)) Require(value.ValueKind is JsonValueKind.True or JsonValueKind.False);
        else if (type == typeof(int)) Require(IsWhole(value));
        else if (type == typeof(Tile))
            Require(value.ValueKind == JsonValueKind.Array && value.GetArrayLength() == 2 && value.EnumerateArray().All(IsWhole));
        else if (type.IsEnum)
        {
            Require(value.ValueKind == JsonValueKind.String);
            if (!Enum.GetNames(type).Any(name => JsonNamingPolicy.SnakeCaseLower.ConvertName(name) == value.GetString()))
                wrongChoices.Add(at);
        }
        else
        {
            var format = Json.FormatOf(type);
            switch (format.Kind)
            {
                case JsonTypeInfoKind.Enumerable:
                    Require(value.ValueKind == JsonValueKind.Array);
                    var index = 0;
                    foreach (var item in value.EnumerateArray())
                        CheckValue(item, format.ElementType!, at + Problem.Path(index++), wrongChoices);
                    break;
                case JsonTypeInfoKind.Dictionary:
                    Require(value.ValueKind == JsonValueKind.Object);
                    foreach (var entry in value.EnumerateObject())
                        CheckValue(entry.Value, format.ElementType!, at + Problem.Path(entry.Name), wrongChoices);
                    break;
                case JsonTypeInfoKind.Object:
                    Require(value.ValueKind == JsonValueKind.Object);
                    CheckFields(value, format, at, wrongChoices);
                    break;
                default:
                    throw new NotSupportedException($"The pack format has no check for {type}.");
            }
        }
    }

    private static void CheckFields(JsonElement value, JsonTypeInfo format, string at, List<string> wrongChoices)
    {
        string? kindField = null;
        if (format.PolymorphismOptions is { } kinds)
        {
            // The kind of rule decides which other fields belong to it.
            kindField = kinds.TypeDiscriminatorPropertyName;
            var kindAt = at + Problem.Path(kindField);
            if (!value.TryGetProperty(kindField, out var kind)) throw new RefusedException(ProblemCode.MissingField, kindAt);
            if (kind.ValueKind != JsonValueKind.String) throw new RefusedException(ProblemCode.WrongType, kindAt);
            var match = kinds.DerivedTypes.FirstOrDefault(k => (string?)k.TypeDiscriminator == kind.GetString());
            if (match.DerivedType is null)
            {
                wrongChoices.Add(kindAt);
                return;
            }
            format = Json.FormatOf(match.DerivedType);
        }

        var fields = format.Properties.Where(field => field.Name != kindField).ToList();
        foreach (var entry in value.EnumerateObject())
            if (entry.Name != kindField && fields.All(field => field.Name != entry.Name))
                throw new RefusedException(ProblemCode.UnknownField, at + Problem.Path(entry.Name));
        foreach (var field in fields)
            if (!value.TryGetProperty(field.Name, out _))
                throw new RefusedException(ProblemCode.MissingField, at + Problem.Path(field.Name));
        foreach (var field in fields)
            CheckValue(value.GetProperty(field.Name), field.PropertyType, at + Problem.Path(field.Name), wrongChoices);
    }

    /// <summary>6 is whole. 6.0 is refused, so that saving can never need to change it.</summary>
    private static bool IsWhole(JsonElement value) =>
        value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out _);

    private static void CheckReferences(Pack pack)
    {
        static void Require(bool known, params object[] at)
        {
            if (!known) throw new RefusedException(ProblemCode.UnknownReference, Problem.Path(at));
        }

        for (var i = 0; i < pack.Grid.Count; i++)
            Require(pack.Grid[i].All(symbol => pack.Terrain.ContainsKey(symbol.ToString())), "grid", i);
        for (var i = 0; i < pack.Interactions.Count; i++)
        {
            Require(pack.Weapons.ContainsKey(pack.Interactions[i].Weapon), "interactions", i, "weapon");
            Require(pack.Weapons.ContainsKey(pack.Interactions[i].Against), "interactions", i, "against");
        }
        for (var i = 0; i < pack.Units.Count; i++)
        {
            Require(pack.Factions.Any(f => f.Id == pack.Units[i].Faction), "units", i, "faction");
            Require(pack.Weapons.ContainsKey(pack.Units[i].Weapon), "units", i, "weapon");
        }
        foreach (var alliance in pack.Objectives.Keys)
            Require(pack.Factions.Any(f => f.Alliance == alliance), "objectives", alliance);
    }

    private static void CheckDuplicates(Pack pack)
    {
        static void Distinct(string list, IEnumerable<string> ids)
        {
            var seen = new HashSet<string>();
            foreach (var (i, id) in ids.Index())
                if (!seen.Add(id)) throw new RefusedException(ProblemCode.DuplicateId, Problem.Path(list, i, "id"));
        }

        Distinct("factions", pack.Factions.Select(f => f.Id));
        Distinct("units", pack.Units.Select(u => u.Id));
    }
}
