using Prometheus.Presentation;

namespace Prometheus.Player;

/// <summary>Buttons by position, named as on an Xbox pad. A is the lowest of the four.</summary>
[Flags]
public enum PadButtons { None = 0, A = 1, B = 2, X = 4, Y = 8, Left = 16, Right = 32, Up = 64, Down = 128, LeftShoulder = 256, RightShoulder = 512, Start = 1024 }

/// <summary>Sticks go from -1 to 1, with right and down positive.</summary>
public readonly record struct PadState(PadButtons Buttons, double StickX = 0, double StickY = 0, double ScrollY = 0);

/// <summary>Turns a gamepad's changing state into commands: one for each press, and repeats while a direction is held.</summary>
public sealed class PadReader
{
    private static readonly TimeSpan FirstRepeat = TimeSpan.FromMilliseconds(380);
    private static readonly TimeSpan NextRepeat = TimeSpan.FromMilliseconds(120);

    private static readonly (PadButtons Button, Command Command)[] Presses =
    [
        (PadButtons.A, Command.Confirm), (PadButtons.B, Command.Back), (PadButtons.X, Command.Menu), (PadButtons.Y, Command.EndTurn),
        (PadButtons.LeftShoulder, Command.Previous), (PadButtons.RightShoulder, Command.Next), (PadButtons.Start, Command.Menu),
    ];

    private PadButtons? _before;
    private Command? _held;
    private TimeSpan _repeatAt;

    public IReadOnlyList<Command> Read(PadState? state, TimeSpan now)
    {
        if (state is not { } pad)
        {
            (_before, _held) = (null, null);
            return [];
        }
        // A button already down when the pad appears, or the window comes back, was not meant for this app.
        var before = _before ?? pad.Buttons;
        _before = pad.Buttons;
        var commands = Presses.Where(p => pad.Buttons.HasFlag(p.Button) && !before.HasFlag(p.Button)).Select(p => p.Command).ToList();

        var direction = Direction(pad);
        if (direction is { } wanted && (wanted != _held || now >= _repeatAt))
        {
            commands.Add(wanted);
            _repeatAt = now + (wanted == _held ? NextRepeat : FirstRepeat);
        }
        _held = direction;
        return commands;
    }

    private Command? Direction(PadState pad)
    {
        if (pad.Buttons.HasFlag(PadButtons.Up)) return Command.Up;
        if (pad.Buttons.HasFlag(PadButtons.Down)) return Command.Down;
        if (pad.Buttons.HasFlag(PadButtons.Left)) return Command.Left;
        if (pad.Buttons.HasFlag(PadButtons.Right)) return Command.Right;

        // Harder to start than to keep going, so that a stick resting near the edge does not flicker.
        var edge = _held is null ? 0.55 : 0.4;
        if (Math.Max(Math.Abs(pad.StickX), Math.Abs(pad.StickY)) >= edge)
            return Math.Abs(pad.StickX) > Math.Abs(pad.StickY)
                ? pad.StickX > 0 ? Command.Right : Command.Left
                : pad.StickY > 0 ? Command.Down : Command.Up;
        return pad.ScrollY switch { >= 0.5 => Command.ScrollDown, <= -0.5 => Command.ScrollUp, _ => null };
    }
}
