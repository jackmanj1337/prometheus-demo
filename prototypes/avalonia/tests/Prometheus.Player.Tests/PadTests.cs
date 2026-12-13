using Prometheus.Player.Desktop;
using Prometheus.Presentation;
using SDL;
using static SDL.SDL3;

namespace Prometheus.Player.Tests;

public sealed class PadTests
{
    private static TimeSpan Ms(int value) => TimeSpan.FromMilliseconds(value);

    [Fact]
    public void A_button_counts_once_however_long_it_is_held()
    {
        var pad = new PadReader();
        Assert.Empty(pad.Read(new PadState(), Ms(0)));
        Assert.Equal([Command.Confirm], pad.Read(new PadState(PadButtons.A), Ms(16)));
        Assert.Empty(pad.Read(new PadState(PadButtons.A), Ms(2000)));
        Assert.Empty(pad.Read(new PadState(), Ms(2016)));
        Assert.Equal([Command.Confirm], pad.Read(new PadState(PadButtons.A), Ms(2032)));
    }

    [Fact]
    public void A_button_already_down_when_the_pad_appears_is_ignored()
    {
        var pad = new PadReader();
        Assert.Empty(pad.Read(new PadState(PadButtons.A), Ms(0)));
        Assert.Empty(pad.Read(null, Ms(16)));
        Assert.Empty(pad.Read(new PadState(PadButtons.A), Ms(32)));
    }

    [Fact]
    public void A_held_direction_repeats_after_a_pause()
    {
        var pad = new PadReader();
        var times = Enumerable.Range(0, 70).Where(i => pad.Read(new PadState(PadButtons.Right), Ms(i * 10)).Count > 0).ToList();
        Assert.Equal([0, 38, 50, 62], times);
    }

    [Fact]
    public void A_stick_needs_a_clear_push_and_then_does_not_flicker()
    {
        var pad = new PadReader();
        Assert.Empty(pad.Read(new PadState(0, 0.3, 0.2), Ms(0)));
        Assert.Equal([Command.Down], pad.Read(new PadState(0, 0.3, 0.8), Ms(16)));
        Assert.Empty(pad.Read(new PadState(0, 0.1, 0.45), Ms(32)));
        Assert.Empty(pad.Read(new PadState(0, 0, 0.2), Ms(48)));
        Assert.Empty(pad.Read(new PadState(0, 0, 0.45), Ms(64)));
        Assert.Equal([Command.Left], pad.Read(new PadState(0, -0.9, 0.45), Ms(80)));
        Assert.Empty(pad.Read(new PadState(), Ms(96)));
        Assert.Equal([Command.ScrollDown], pad.Read(new PadState(0, 0, 0, 1), Ms(112)));
    }

    /// <summary>SDL's own virtual gamepad goes through the real reading code. It is not a test of any hardware.</summary>
    [Fact]
    public unsafe void SDL_finds_a_gamepad_reads_it_and_notices_it_leaving()
    {
        using var pads = new SdlPads();
        Assert.True(pads.Works, "SDL did not start.");
        Assert.SkipWhen(pads.Read() is not null, "A real gamepad is connected, which would mix with the virtual one.");
        SDL_INIT_INTERFACE(out SDL_VirtualJoystickDesc kind);
        kind.type = (ushort)SDL_JoystickType.SDL_JOYSTICK_TYPE_GAMEPAD;
        kind.naxes = (ushort)SDL_GamepadAxis.SDL_GAMEPAD_AXIS_COUNT;
        kind.nbuttons = (ushort)SDL_GamepadButton.SDL_GAMEPAD_BUTTON_COUNT;
        var id = SDL_AttachVirtualJoystick(&kind);
        Assert.True(id != 0, SDL_GetError());
        Assert.True(SpinWait.SpinUntil(() => pads.Read() is not null, 3000), "The gamepad was not noticed.");

        var device = SDL_OpenJoystick(id);
        (SDL_GamepadButton, PadButtons)[] buttons =
        [
            (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_SOUTH, PadButtons.A), (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_EAST, PadButtons.B),
            (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_NORTH, PadButtons.Y), (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_START, PadButtons.Start),
            (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_DPAD_LEFT, PadButtons.Left),
            (SDL_GamepadButton.SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, PadButtons.RightShoulder),
        ];
        foreach (var (theirs, ours) in buttons)
        {
            SDL_SetJoystickVirtualButton(device, (int)theirs, true);
            Assert.Equal(ours, pads.Read()!.Value.Buttons);
            SDL_SetJoystickVirtualButton(device, (int)theirs, false);
            Assert.Equal(PadButtons.None, pads.Read()!.Value.Buttons);
        }
        SDL_SetJoystickVirtualAxis(device, (int)SDL_GamepadAxis.SDL_GAMEPAD_AXIS_LEFTY, short.MaxValue);
        Assert.True(pads.Read()!.Value.StickY > 0.9);

        SDL_CloseJoystick(device);
        SDL_DetachVirtualJoystick(id);
        Assert.True(SpinWait.SpinUntil(() => pads.Read() is null, 3000), "The gamepad was not let go.");
    }
}
