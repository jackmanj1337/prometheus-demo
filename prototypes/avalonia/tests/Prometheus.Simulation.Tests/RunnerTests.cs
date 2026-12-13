using Prometheus.Runner;

namespace Prometheus.Simulation.Tests;

public sealed class RunnerTests : IDisposable
{
    private readonly string _folder = Directory.CreateTempSubdirectory("prometheus-").FullName;

    public void Dispose() => Directory.Delete(_folder, recursive: true);

    private int Run(string scripts, out string errors, string? pack = null)
    {
        var scriptsFile = Path.Combine(_folder, "scripts.json");
        File.WriteAllText(scriptsFile, scripts);
        var writer = new StringWriter();
        var code = ScriptFiles.Run(pack ?? Shared.PackFile, scriptsFile, Path.Combine(_folder, "out"), TextWriter.Null, writer);
        errors = writer.ToString();
        return code;
    }

    private string Out(string id) => Path.Combine(_folder, "out", id + ".json");

    [Fact]
    public void Every_shared_script_runs_and_repeats_exactly()
    {
        var scripts = Json.ReadScripts(File.ReadAllText(Shared.ScriptsFile));
        Assert.Equal(0, Run(File.ReadAllText(Shared.ScriptsFile), out _));
        foreach (var script in scripts)
            Assert.Equal(File.ReadAllText(Out(script.Id)), Json.Write(script.Play(Shared.Reference)));
    }

    [Fact]
    public void One_bad_script_fails_the_run_without_stopping_the_rest()
    {
        Directory.CreateDirectory(Path.Combine(_folder, "out"));
        File.WriteAllText(Out("bad"), "an old log");
        var code = Run("""
            [{"id": "bad", "seed": 1, "setup": {"remove": ["nobody"]}, "actions": []},
             {"id": "incomplete", "seed": 1, "actions": [{"do": "wait", "unit": "captain"}]},
             {"id": "good", "seed": 1, "actions": []}]
            """, out var errors);
        Assert.Equal(1, code);
        Assert.Contains("bad could not run", errors);
        Assert.Contains("incomplete could not run", errors);
        Assert.False(File.Exists(Out("bad")));
        Assert.True(File.Exists(Out("good")));
    }

    [Theory]
    [InlineData("""[{"id": "../escape", "seed": 1, "actions": []}]""")]
    [InlineData("""[{"id": "a", "seed": 1, "actions": []}, {"id": "A", "seed": 1, "actions": []}]""")]
    [InlineData("""[{"id": "a", "seed": 1, "actions": [{"do": "dance"}]}]""")]
    [InlineData("""[{"id": "a", "seed": 1, "actions": [], "typo": 1}]""")]
    [InlineData("""[{"id": "a", "seed": 1.0, "actions": []}]""")]
    [InlineData("not JSON")]
    public void An_unusable_script_file_runs_nothing(string scripts)
    {
        Assert.Equal(1, Run(scripts, out var errors));
        Assert.Contains("Nothing was run", errors);
        Assert.False(Directory.Exists(Path.Combine(_folder, "out")));
    }

    [Fact]
    public void Only_a_script_with_a_setup_may_use_a_pack_that_blocks_play()
    {
        var pack = Path.Combine(Shared.Folder, "broken-packs", "overlapping_units.json");
        var scripts = """[{"id": "plain", "seed": 1, "actions": []}, {"id": "prepared", "seed": 1, "setup": {}, "actions": []}]""";
        Assert.Equal(1, Run(scripts, out var errors, pack));
        Assert.Contains("plain could not run", errors);
        Assert.False(File.Exists(Out("plain")));
        Assert.True(File.Exists(Out("prepared")));
    }

    [Fact]
    public void A_missing_pack_runs_nothing() =>
        Assert.Equal(1, Run("[]", out _, pack: Path.Combine(_folder, "absent.json")));
}
