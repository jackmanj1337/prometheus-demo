using Avalonia;
using Avalonia.Browser;
using Prometheus.Player;
using Prometheus.Player.Browser;

App.Platform = new Platform
{
    ReadPad = Page.ReadPad,
    SaveLog = Page.SaveFile,
    LoadBattle = Page.LoadBattle,
    KeepBattle = Page.KeepBattle,
};
// The page has its own service worker, for playing offline.
await AppBuilder.Configure<App>().WithInterFont()
    .StartBrowserAppAsync("app", new BrowserPlatformOptions { RegisterAvaloniaServiceWorker = false });
