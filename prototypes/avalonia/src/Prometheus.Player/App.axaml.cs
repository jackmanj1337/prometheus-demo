using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Markup.Xaml;

namespace Prometheus.Player;

/// <summary>The player app without anything that belongs to one platform. A host sets <see cref="Platform"/> first.</summary>
public sealed partial class App : Application
{
    public static Platform Platform { get; set; } = new();

    public override void Initialize() => AvaloniaXamlLoader.Load(this);

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
            desktop.MainWindow = new Window
            {
                Title = "Prometheus Player", MinWidth = 360, MinHeight = 340,
                Width = Platform.Width, Height = Platform.Height, Content = new PlayerView(Platform),
            };
        else if (ApplicationLifetime is ISingleViewApplicationLifetime single)
            single.MainView = new PlayerView(Platform);
        base.OnFrameworkInitializationCompleted();
    }
}
