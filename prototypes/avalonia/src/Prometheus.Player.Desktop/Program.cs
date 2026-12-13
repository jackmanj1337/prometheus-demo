using System.Text;
using Avalonia;

namespace Prometheus.Player.Desktop;

internal static class Program
{
    private const string Usage = "Options: [pack.json] [--seed <number>] [--size <width>x<height>] [--logs <folder>]";

    [STAThread]
    public static int Main(string[] args)
    {
        using var pads = new SdlPads();
        try
        {
            App.Platform = Read(args) with { ReadPad = pads.Read };
        }
        catch (Exception problem)
        {
            Console.Error.WriteLine($"{problem.Message}\n{Usage}");
            return 2;
        }
        return BuildAvaloniaApp().StartWithClassicDesktopLifetime([]);
    }

    public static AppBuilder BuildAvaloniaApp() =>
        AppBuilder.Configure<App>().UsePlatformDetect().WithInterFont().LogToTrace();

    internal static Platform Read(string[] args)
    {
        var logs = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "Prometheus logs");
        var platform = new Platform();
        for (var i = 0; i < args.Length; i++)
        {
            string Value(string option) => ++i < args.Length ? args[i] : throw new ArgumentException($"{option} needs a value.");
            switch (args[i])
            {
                case "--seed":
                    platform = platform with { Seed = long.Parse(Value("--seed")) };
                    break;
                case "--size":
                    var size = Value("--size").Split('x').Select(int.Parse).ToArray();
                    platform = platform with { Width = size[0], Height = size[1] };
                    break;
                case "--logs":
                    logs = Path.GetFullPath(Value("--logs"));
                    break;
                case var option when option.StartsWith('-'):
                    throw new ArgumentException($"Unknown option {option}.");
                case var file:
                    platform = platform with { Pack = (Path.GetFileName(file), File.ReadAllText(file)) };
                    break;
            }
        }
        return platform with { SaveLog = (name, text) => Save(logs, name, text) };
    }

    private static async Task<string> Save(string folder, string name, string text)
    {
        Directory.CreateDirectory(folder);
        var file = Path.Combine(folder, name);
        for (var i = 2; File.Exists(file); i++) file = Path.Combine(folder, $"{Path.GetFileNameWithoutExtension(name)}-{i}.json");
        await File.WriteAllTextAsync(file, text, new UTF8Encoding(false));
        return file;
    }
}
