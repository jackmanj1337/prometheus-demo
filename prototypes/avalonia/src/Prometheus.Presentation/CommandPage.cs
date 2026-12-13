using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.VisualTree;

namespace Prometheus.Presentation;

/// <summary>What a button press means. The keyboard and every gamepad are turned into these.</summary>
public enum Command { Up, Down, Left, Right, Confirm, Back, Next, Previous, EndTurn, Menu, ScrollUp, ScrollDown }

public enum Device { Pointer, Keyboard, Gamepad }

/// <summary>
/// A screen that can be used entirely by commands as well as by pointer. Commands move between whatever buttons
/// are visible, by where they are, so a screen needs no separate list of them.
/// </summary>
public abstract class CommandPage : UserControl
{
    private TopLevel? _top;

    protected CommandPage() => Focusable = true;

    /// <summary>What the person used last. Prompts follow it, and devices can be mixed freely.</summary>
    public Device Device { get; private set; }

    /// <summary>The area whose buttons commands move between.</summary>
    protected abstract Control Buttons { get; }

    /// <summary>Change wording only. A pointer may be halfway through pressing a button.</summary>
    protected abstract void DeviceChanged();

    public void Send(Command command, Device device)
    {
        Use(device);
        Handle(command);
    }

    protected virtual void Handle(Command command)
    {
        switch (command)
        {
            case Command.Up or Command.Down or Command.Left or Command.Right:
                MoveFocus(command);
                break;
            case Command.Confirm when Focused is { } button:
                button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                break;
            case Command.Confirm:
                FocusFirst();
                break;
        }
    }

    protected void FocusFirst() => Choices.FirstOrDefault()?.Focus(NavigationMethod.Directional);

    private List<Button> Choices => Buttons.GetVisualDescendants().OfType<Button>()
        .Where(b => b.IsEffectivelyVisible && b.IsEffectivelyEnabled).ToList();

    private Button? Focused => Choices.Find(b => b.IsFocused);

    private void MoveFocus(Command direction)
    {
        if (Focused is not { } from)
        {
            FocusFirst();
            return;
        }
        // Turn the screen so that the wanted direction is always to the right.
        Rect Turned(Control control)
        {
            var box = new Rect(control.TranslatePoint(default, Buttons) ?? default, control.Bounds.Size);
            return direction switch
            {
                Command.Right => box,
                Command.Left => new Rect(-box.Right, box.Y, box.Width, box.Height),
                Command.Down => new Rect(box.Y, box.X, box.Height, box.Width),
                _ => new Rect(-box.Bottom, box.X, box.Height, box.Width),
            };
        }
        var here = Turned(from);
        var next = Choices.Select(b => (Button: b, Box: Turned(b)))
            .Where(b => b.Box.Left >= here.Right - 1)
            .OrderBy(b => b.Box.Left - here.Right
                + 4 * Math.Max(0, Math.Max(b.Box.Top - here.Bottom, here.Top - b.Box.Bottom))
                + 0.01 * Math.Abs(b.Box.Center.Y - here.Center.Y))
            .FirstOrDefault().Button;
        if (next is null) return;
        next.Focus(NavigationMethod.Directional);
        next.BringIntoView();
    }

    /// <summary>Carry on with the device used on the screen before this one.</summary>
    public void Use(Device device)
    {
        if (Device == device) return;
        Device = device;
        DeviceChanged();
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        _top = TopLevel.GetTopLevel(this);
        // On the window and before any control, because a button that was focused may have just been removed.
        _top?.AddHandler(KeyDownEvent, OnKey, RoutingStrategies.Tunnel);
        _top?.AddHandler(PointerPressedEvent, OnPointer, RoutingStrategies.Tunnel);
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnDetachedFromVisualTree(e);
        _top?.RemoveHandler(KeyDownEvent, OnKey);
        _top?.RemoveHandler(PointerPressedEvent, OnPointer);
    }

    private void OnPointer(object? sender, PointerPressedEventArgs e)
    {
        Use(Device.Pointer);
        if (!e.GetCurrentPoint(this).Properties.IsRightButtonPressed || Outside(e.Source)) return;
        Handle(Command.Back);
        e.Handled = true;
    }

    private void OnKey(object? sender, KeyEventArgs e)
    {
        if (e.Handled || e.KeyModifiers is not (KeyModifiers.None or KeyModifiers.Shift) || Outside(e.Source)) return;
        Command? command = e.Key switch
        {
            Key.Up => Command.Up,
            Key.Down => Command.Down,
            Key.Left => Command.Left,
            Key.Right => Command.Right,
            Key.Enter or Key.Space => Command.Confirm,
            Key.Escape or Key.Back => Command.Back,
            Key.Tab => e.KeyModifiers == KeyModifiers.Shift ? Command.Previous : Command.Next,
            Key.E => Command.EndTurn,
            Key.M => Command.Menu,
            Key.PageUp => Command.ScrollUp,
            Key.PageDown => Command.ScrollDown,
            _ => null,
        };
        if (command is not { } known) return;
        e.Handled = true;
        Send(known, Device.Keyboard);
    }

    /// <summary>Typing, or something that belongs to whatever surrounds this page.</summary>
    private bool Outside(object? source) =>
        source is Visual visual and not TopLevel
        && (visual.FindAncestorOfType<TextBox>(includeSelf: true) is not null || visual != this && !this.IsVisualAncestorOf(visual));
}
