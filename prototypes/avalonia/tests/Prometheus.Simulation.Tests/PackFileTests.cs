using System.Text.Json;
using System.Text.Json.Nodes;
using Prometheus.Runner;

namespace Prometheus.Simulation.Tests;

public sealed class PackFileTests
{
    private static string ReferenceText => File.ReadAllText(Shared.PackFile);

    /// <summary>Change the reference pack's JSON, then open it.</summary>
    private static PackCheck Open(Action<JsonNode> change)
    {
        var json = JsonNode.Parse(ReferenceText)!;
        change(json);
        return PackFile.Open(json.ToJsonString());
    }

    private static string Refusal(Action<JsonNode> change)
    {
        var check = Open(change);
        Assert.Null(check.Pack);
        return Text(Assert.Single(check.Problems));
    }

    private static string Text(Problem problem) =>
        $"{JsonNamingPolicy.SnakeCaseLower.ConvertName(problem.Code.ToString())} {problem.At}";

    public static TheoryData<string> BrokenPacks => new(
        Directory.GetFiles(Path.Combine(Shared.Folder, "broken-packs")).Select(f => Path.GetFileName(f)!)
            .Where(name => name != "expected.json"));

    [Theory]
    [MemberData(nameof(BrokenPacks))]
    public void Every_broken_pack_gives_its_expected_code_and_location(string name)
    {
        var folder = Path.Combine(Shared.Folder, "broken-packs");
        var expected = JsonNode.Parse(File.ReadAllText(Path.Combine(folder, "expected.json")))![name]!;
        var output = new StringWriter();
        Assert.Equal(1, PackCheckCommand.Run(Path.Combine(folder, name), output, TextWriter.Null));
        var actual = JsonNode.Parse(output.ToString());
        Assert.True(JsonNode.DeepEquals(expected, actual), $"Expected {expected}, got {actual}");
    }

    [Fact]
    public void The_reference_pack_can_be_played()
    {
        var output = new StringWriter();
        Assert.Equal(0, PackCheckCommand.Run(Shared.PackFile, output, TextWriter.Null));
        Assert.Empty(JsonNode.Parse(output.ToString())!["problems"]!.AsArray());
    }

    [Fact]
    public void A_file_that_cannot_be_read_is_not_reported_as_a_pack_problem()
    {
        var output = new StringWriter();
        Assert.Equal(2, PackCheckCommand.Run(Path.Combine(Shared.Folder, "absent.json"), output, TextWriter.Null));
        Assert.Equal("", output.ToString());
    }

    [Theory]
    [InlineData("")]
    [InlineData("{")]
    [InlineData("""{"format_version": 1, "format_version": 1}""")]
    [InlineData("""{"format_version": 1} extra""")]
    [InlineData("""{"format_version": 1, "\ud800": 1}""")]
    public void Text_that_is_not_sound_json_is_refused(string text)
    {
        var check = PackFile.Open(text);
        Assert.Null(check.Pack);
        Assert.Equal(new Problem(ProblemCode.InvalidJson, ""), Assert.Single(check.Problems));
    }

    [Theory]
    [InlineData("[]", "wrong_type ")]
    [InlineData("{}", "missing_field /format_version")]
    [InlineData("""{"format_version": 2}""", "unknown_version /format_version")]
    [InlineData("""{"format_version": "1", "extra": 0}""", "unknown_version /format_version")]
    [InlineData("""{"format_version": 1.0}""", "unknown_version /format_version")]
    public void The_version_is_checked_first(string text, string expected) =>
        Assert.Equal(expected, Text(Assert.Single(PackFile.Open(text).Problems)));

    [Theory]
    [InlineData("/units/0/hp", "6.0")]
    [InlineData("/units/0/hp", "null")]
    [InlineData("/units/0/hp", "99999999999")]
    [InlineData("/units/0/can_seize", "1")]
    [InlineData("/units/0/name", "null")]
    [InlineData("/units/0/tile", "[1]")]
    [InlineData("/units/0/tile", "[1, 2.0]")]
    [InlineData("/units/0", "null")]
    [InlineData("/units", "{}")]
    [InlineData("/terrain/F/cost", "\"2\"")]
    [InlineData("/weapons/lance/range", "[1]")]
    [InlineData("/weapons/lance/attack", "1")]
    [InlineData("/grid/2", "3")]
    [InlineData("/objectives/allies/victory", "null")]
    [InlineData("/objectives/allies/victory/0/type", "1")]
    [InlineData("/objectives/allies/defeat/1/turns", "8.5")]
    public void Wrong_types_are_located(string at, string value) =>
        Assert.Equal($"wrong_type {at}", Refusal(json => Set(json, at, value)));

    [Theory]
    [InlineData("/grid/2", "\"...?.#..\"")]
    [InlineData("/units/0/faction", "\"nobody\"")]
    [InlineData("/interactions/1/against", "\"axe\"")]
    [InlineData("/weapons/lance/attack", "\"STR\"")]
    [InlineData("/weapons/lance/defense", "\"mag\"")]
    [InlineData("/factions/1/controller", "\"robot\"")]
    [InlineData("/objectives/allies/victory/0/type", "\"rout\"")]
    [InlineData("/objectives/allies/defeat/0/type", "\"seize\"")]
    [InlineData("/objectives/strangers", """{"victory": [], "defeat": []}""")]
    public void Unknown_names_and_choices_are_located(string at, string value) =>
        Assert.Equal($"unknown_reference {at}", Refusal(json => Set(json, at, value)));

    [Theory]
    [InlineData("/extra")]
    [InlineData("/terrain/F/extra")]
    [InlineData("/objectives/allies/defeat/1/extra")]
    [InlineData("/objectives/allies/defeat/1/a~1b~0c")]
    public void Unknown_fields_are_located(string at) =>
        Assert.Equal($"unknown_field {at}", Refusal(json => Set(json, at, "1")));

    [Theory]
    [InlineData("status")]
    [InlineData("interactions")]
    public void Missing_fields_are_located(string field) =>
        Assert.Equal($"missing_field /{field}", Refusal(json => json.AsObject().Remove(field)));

    [Theory]
    [InlineData("[]", "/grid")]
    [InlineData("""["", "", ""]""", "/grid/0")]
    [InlineData("""["..", "...", ".."]""", "/grid/1")]
    public void Uneven_grids_are_located(string grid, string at) =>
        Assert.Equal($"uneven_grid {at}", Refusal(json => Set(json, "/grid", grid)));

    [Fact]
    public void Duplicate_factions_are_located() =>
        Assert.Equal("duplicate_id /factions/1/id", Refusal(json => Set(json, "/factions/1/id", "\"player\"").Parent!.Root["units"] = new JsonArray()));

    [Fact]
    public void Format_comes_before_grid_then_references_then_duplicates()
    {
        void Break(JsonNode json, int from)
        {
            if (from <= 3) Set(json, "/units/1/id", "\"captain\"");
            if (from <= 2) Set(json, "/weapons/lance/attack", "\"STR\"");
            if (from <= 1) Set(json, "/grid/5", "\".\"");
            if (from <= 0) Set(json, "/units/5/hp", "\"a\"");
        }
        Assert.Equal("wrong_type /units/5/hp", Refusal(json => Break(json, 0)));
        Assert.Equal("uneven_grid /grid/5", Refusal(json => Break(json, 1)));
        Assert.Equal("unknown_reference /weapons/lance/attack", Refusal(json => Break(json, 2)));
        Assert.Equal("duplicate_id /units/1/id", Refusal(json => Break(json, 3)));
    }

    [Fact]
    public void Every_play_blocking_problem_is_reported()
    {
        var check = Open(json =>
        {
            Set(json, "/units/0/can_seize", "false");
            Set(json, "/units/1/tile", "[9, 9]");
            Set(json, "/units/2/tile", "[9, 9]");
            Set(json, "/units/3/tile", "[2, 3]");
            Set(json, "/objectives/allies/victory/0/tile", "[-1, 0]");
            Set(json, "/objectives/allies/defeat/0/unit", "\"nobody\"");
        });
        Assert.NotNull(check.Pack);
        Assert.Equal(
        [
            "invalid_objective_tile /objectives/allies/victory/0/tile",
            "missing_protected_unit /objectives/allies/defeat/0/unit",
            "no_eligible_unit /objectives/allies/victory/0",
            "overlapping_units /units/2/tile",
            "unit_on_wall /units/3/tile",
            "unit_outside_map /units/1/tile",
            "unit_outside_map /units/2/tile",
        ], check.Problems.Select(Text).Order(StringComparer.Ordinal));
    }

    [Fact]
    public void An_enemy_who_can_seize_does_not_count() =>
        Assert.Equal("no_eligible_unit /objectives/allies/victory/0", Text(Assert.Single(Open(json =>
        {
            Set(json, "/units/0/can_seize", "false");
            Set(json, "/units/3/can_seize", "true");
        }).Problems)));

    [Fact]
    public void Other_alliances_need_no_objective_but_the_persons_does()
    {
        Assert.Empty(Open(json => Set(json, "/objectives/foes", """{"victory": [], "defeat": []}""")).Problems);
        Assert.Equal("missing_objective /objectives/allies/victory",
            Text(Assert.Single(Open(json => Set(json, "/objectives", "{}")).Problems)));
        Assert.Equal("missing_objective /factions",
            Text(Assert.Single(Open(json => Set(json, "/factions/0/controller", "\"ai\"")).Problems)));
    }

    [Fact]
    public void Writing_a_pack_preserves_its_meaning()
    {
        var text = ReferenceText.Replace("\"Captain\"", "\"Capitán + \\\"O'Neil\\\" 🏰\"");
        var written = Json.Write(PackFile.Open(text).Pack!);
        Assert.True(JsonElement.DeepEquals(JsonDocument.Parse(text).RootElement, JsonDocument.Parse(written).RootElement));
        Assert.Contains("Capitán +", written);
        Assert.Equal(written, Json.Write(PackFile.Open(written).Pack!)); // Opening refuses 6.0, so numbers stayed whole.
    }

    /// <summary>Put a value at a path, adding the last field when it is absent. Returns the changed parent.</summary>
    private static JsonNode Set(JsonNode root, string at, string value)
    {
        var parts = at.Split('/')[1..];
        var node = parts[..^1].Aggregate(root, (n, part) => n is JsonArray ? n[int.Parse(part)]! : n[part]!);
        var last = parts[^1].Replace("~1", "/").Replace("~0", "~");
        if (node is JsonArray) node[int.Parse(last)] = JsonNode.Parse(value);
        else node[last] = JsonNode.Parse(value);
        return node;
    }
}
