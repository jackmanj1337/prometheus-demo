using Avalonia;

namespace Prometheus.Editor;

internal static class Program
{
    /// <summary>Pass a pack file to open it. Otherwise a new copy of the reference battle opens.</summary>
    [STAThread]
    public static int Main(string[] args) => BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);

    public static AppBuilder BuildAvaloniaApp() =>
        AppBuilder.Configure<App>().UsePlatformDetect().WithInterFont().LogToTrace();
}
