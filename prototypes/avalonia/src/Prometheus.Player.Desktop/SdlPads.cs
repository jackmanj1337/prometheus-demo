using System.Diagnostics;
using SDL;
using static SDL.SDL3;

namespace Prometheus.Player.Desktop;

/// <summary>
/// Reads every connected gamepad through SDL, which knows the button layout of most models. SDL is used for nothing else.
/// If it cannot load, the app simply has no gamepads.
/// </summary>
public sealed unsafe class SdlPads : IDisposable
{
    private static readonly (SDL_GamepadButton Theirs, PadButtons Ours)[] Buttons =
    [
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_SOUTH, PadButtons.A), (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_EAST, PadButtons.B),
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_WEST, PadButtons.X), (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_NORTH, PadButtons.Y),
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_DPAD_LEFT, PadButtons.Left), (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_DPAD_RIGHT, PadButtons.Right),
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_DPAD_UP, PadButtons.Up), (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_DPAD_DOWN, PadButtons.Down),
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, PadButtons.LeftShoulder),
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, PadButtons.RightShoulder),
        (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_START, PadButtons.Start),
    ];

    private readonly Dictionary<SDL_JoystickID, nint> _pads = [];
    private readonly Stopwatch _sinceSearch = new();
    /// <summary>Whether SDL started. Having no gamepads is not a failure.</summary>
    public bool Works { get; }

    public SdlPads()
    {
        try
        {
            // The window belongs to Avalonia, so SDL must not wait for one of its own to have focus.
            SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1"u8);
            SDL_SetHint(SDL_HINT_JOYSTICK_THREAD, "1"u8);
            Works = SDL_InitSubSystem(SDL_InitFlags.SDL_INIT_GAMEPAD);
            if (!Works) Console.Error.WriteLine($"Gamepads are unavailable: {SDL_GetError()}");
        }
        catch (Exception problem) when (problem is DllNotFoundException or BadImageFormatException or EntryPointNotFoundException)
        {
            Console.Error.WriteLine($"Gamepads are unavailable: {problem.Message}");
        }
    }

    public PadState? Read()
    {
        if (!Works) return null;
        SDL_UpdateGamepads();
        if (!_sinceSearch.IsRunning || _sinceSearch.ElapsedMilliseconds > 500) Search();
        if (_pads.Count == 0) return null;

        var (buttons, x, y, scroll) = (PadButtons.None, 0.0, 0.0, 0.0);
        foreach (SDL_Gamepad* pad in _pads.Values)
        {
            foreach (var (theirs, ours) in Buttons)
                if (SDL_GetGamepadButton(pad, theirs)) buttons |= ours;
            x = Further(x, Axis(pad, SDL_GamepadAxis.SDL_GAMEPAD_AXIS_LEFTX));
            y = Further(y, Axis(pad, SDL_GamepadAxis.SDL_GAMEPAD_AXIS_LEFTY));
            scroll = Further(scroll, Axis(pad, SDL_GamepadAxis.SDL_GAMEPAD_AXIS_RIGHTY));
        }
        return new PadState(buttons, x, y, scroll);
    }

    public void Dispose()
    {
        if (!Works) return;
        foreach (SDL_Gamepad* pad in _pads.Values) SDL_CloseGamepad(pad);
        _pads.Clear();
        SDL_QuitSubSystem(SDL_InitFlags.SDL_INIT_GAMEPAD);
    }

    private void Search()
    {
        _sinceSearch.Restart();
        foreach (var (id, pad) in _pads.ToList())
            if (!SDL_GamepadConnected((SDL_Gamepad*)pad))
            {
                SDL_CloseGamepad((SDL_Gamepad*)pad);
                _pads.Remove(id);
            }
        using var found = SDL_GetGamepads();
        for (var i = 0; i < (found?.Count ?? 0); i++)
            if (!_pads.ContainsKey(found![i]) && SDL_OpenGamepad(found[i]) is var pad && pad != null)
                _pads[found[i]] = (nint)pad;
    }

    private static double Axis(SDL_Gamepad* pad, SDL_GamepadAxis axis) => SDL_GetGamepadAxis(pad, axis) / 32767.0;

    private static double Further(double a, double b) => Math.Abs(a) >= Math.Abs(b) ? a : b;
}
