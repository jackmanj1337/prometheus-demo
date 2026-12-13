using Avalonia.Automation.Peers;
using Avalonia.Headless.XUnit;

namespace Prometheus.Editor.Tests;

/// <summary>What a screen reader is told about the window. Windows adds a layer of its own, which needs the real window.</summary>
public sealed class AccessibilityTests
{
    private static List<string> Names(AutomationPeer peer) =>
        [peer.GetName() ?? "", .. peer.GetChildren().SelectMany(Names)];

    [AvaloniaFact]
    public void A_screen_reader_can_follow_into_the_preview_and_back()
    {
        using var screen = new Screen();
        var window = ControlAutomationPeer.CreatePeerForElement(screen.Window);
        Assert.Contains("Play", Names(window));
        screen.Click("Play");
        Assert.Contains("Return to editor", Names(window));
        Assert.Contains("Reset battle", Names(window));
        screen.Click("Return to editor");
        Assert.Contains("Play", Names(window));
    }
}
