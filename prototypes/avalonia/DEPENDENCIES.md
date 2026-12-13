# Dependencies

Everything the apps and tests use, with exact versions. Read from the packages themselves on 2026-12-13. Project files pin the direct ones, and the rest follow from those.

## In the apps

| Package | Version | Licence | Used by | For |
| --- | --- | --- | --- | --- |
| .NET runtime and libraries | 10.0.16, or the SDK's | MIT | All | Running the code. Packages include it. |
| Avalonia, with .Desktop, .Skia, .HarfBuzz, .Win32, .X11, .Native, .FreeDesktop, .FreeDesktop.AtSpi and .Remote.Protocol | 12.2.1 | MIT | Editor, desktop player | Windows, controls and drawing |
| Avalonia.Browser | 12.2.1 | MIT | Browser player | The same in a web page |
| Avalonia.Themes.Fluent | 12.2.1 | MIT | Editor, both players | How controls look |
| Avalonia.Fonts.Inter | 12.2.1 | MIT. The Inter font in it: SIL Open Font License 1.1 | Editor, both players | Text |
| SkiaSharp, with its native files | 3.119.4 | MIT. Skia in it: BSD 3-clause | Editor, both players | Drawing |
| HarfBuzzSharp, with its native files | 8.3.1.3 | MIT. HarfBuzz in it: Old MIT | Editor, both players | Placing letters |
| Avalonia.Angle.Windows.Natives | 2.1.27548.20260419 | BSD 3-clause | Editor, desktop player | Graphics on Windows |
| MicroCom.Runtime | 0.11.7 | MIT | Editor, both players | Talking to the system |
| Tmds.DBus.Protocol | 0.94.1 | MIT | Editor, desktop player | Talking to the system on Linux |
| ppy.SDL3-CS | 2026.1002.1 | MIT. SDL 3 in it: zlib | Desktop player | Gamepads |

The rules and the headless runner use only .NET.

`Avalonia.BuildServices` 12.0.0 (MIT) is named by Avalonia but left out of every build, because it only sends build telemetry. See `Directory.Build.targets`.

## Only for building and testing

| Package | Version | Licence |
| --- | --- | --- |
| .NET SDK with the `wasm-tools` workload, which includes Emscripten | 10.0.405, Emscripten 3.1.56 | MIT, and MIT or NCSA for Emscripten |
| xunit | 2.9.3 | Apache-2.0 |
| xunit.v3 | 3.2.2 | Apache-2.0 |
| xunit.runner.visualstudio | 3.1.4 | Apache-2.0 |
| xunit.analyzers | 1.18.0, 1.27.0 | Apache-2.0 |
| xunit.abstractions | 2.0.3 | Apache-2.0 |
| Avalonia.Headless.XUnit, Avalonia.Headless | 12.2.1 | MIT |
| Microsoft.NET.Test.Sdk, with CodeCoverage and TestPlatform | 17.14.1 | MIT |
| Microsoft.Testing.Platform and its extensions | 1.9.1 | MIT |
| Microsoft.ApplicationInsights | 2.23.0 | MIT |
| Microsoft.Bcl.AsyncInterfaces | 6.0.0 | MIT |
| Microsoft.Win32.Registry | 5.0.0 | MIT |
| Newtonsoft.Json | 13.0.3 | MIT |
| Python | 3.10 or newer | PSF License. Only its standard library is used. |

The browser tests also use an installed Chrome or Edge, which is not supplied.

## Art

The battle's art is listed in `milestone-0/art/SOURCES.md`. The app icons in `src/Prometheus.Player.Browser/wwwroot` were made for this prototype from two of those images, `terrain/plain.png` and `units/knight__cyan.png`, so they are also CC0 1.0.

## Before giving packages to the public

Several of these licences ask for their full text to travel with the program. The packages carry this list, but not yet those texts.
