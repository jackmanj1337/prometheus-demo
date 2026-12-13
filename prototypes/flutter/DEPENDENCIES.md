# Dependencies and licences

Everything here is free and openly licensed, except the Microsoft runtime, which may be passed on with an app. Versions are the ones in the `pubspec.lock` files, and licences were read from each package's own `LICENSE` file on 2026-12-13.

## Chosen directly

| Package | Used by | For |
| --- | --- | --- |
| Flutter and Dart | Everything | The apps, tests and tools |
| crypto | `battle/` | SHA-256 for the dice |
| material_ui | `play/`, `player/`, `editor/` | Buttons, dialogs and text |
| ffi | `play/` | Reading controllers on Windows |
| web | `play/` | Files, controllers and saving in a browser |
| lints, flutter_lints | Checks only | Analysis rules |
| test | Checks only | Tests of the rules |

## Inside the apps

| Package | Version | Licence |
| --- | --- | --- |
| [Flutter](https://flutter.dev), with its engine | 3.50.3 | BSD 3-clause |
| [Dart](https://dart.dev) | 3.14.3 | BSD 3-clause |
| [characters](https://pub.dev/packages/characters) | 1.4.1 | BSD 3-clause |
| [clock](https://pub.dev/packages/clock) | 1.1.3 | Apache 2.0 |
| [collection](https://pub.dev/packages/collection) | 1.19.1 | BSD 3-clause |
| [crypto](https://pub.dev/packages/crypto) | 3.0.8 | BSD 3-clause |
| [cupertino_ui](https://pub.dev/packages/cupertino_ui) | 1.1.8 | BSD 3-clause |
| [ffi](https://pub.dev/packages/ffi) | 2.2.0 | BSD 3-clause |
| [intl](https://pub.dev/packages/intl) | 0.20.3 | BSD 3-clause |
| [listen](https://pub.dev/packages/listen) | 1.0.1 | BSD 3-clause |
| [material_color_utilities](https://pub.dev/packages/material_color_utilities) | 0.13.0 | Apache 2.0 |
| [material_ui](https://pub.dev/packages/material_ui) | 1.13.0 | BSD 3-clause |
| [meta](https://pub.dev/packages/meta) | 1.19.0 | BSD 3-clause |
| [path](https://pub.dev/packages/path) | 1.9.1 | BSD 3-clause |
| [vector_math](https://pub.dev/packages/vector_math) | 2.4.3, 2.4.4 | BSD 3-clause |
| [web](https://pub.dev/packages/web) | 1.1.2 | BSD 3-clause |

Flutter's engine contains more projects, such as Skia. Flutter collects all their licences in a `NOTICES` file, which every build includes under `flutter_assets/` or `assets/`.

| Other parts | Where | Licence |
| --- | --- | --- |
| Roboto font | Browser version | Apache 2.0, from Flutter |
| Material Icons by Google, only the icons in use | Every app | CC BY 4.0, in the licence file that Flutter supplies with them |
| Microsoft Visual C++ runtime | Windows packages only, never committed | Microsoft's, which allows passing these files on with an app |
| GTK 3 | Linux. It belongs to the system and is not in the package. | LGPL 2.1 or later |
| Unit and terrain art | Every app | CC0 1.0. See `board/assets/art/SOURCES.md`, or `ART_SOURCES.md` in a package. |
| Browser and home screen icons, in `player/web/` | Browser version | CC0 1.0. Made on 2026-12-13 by enlarging the front view in `units/mercenary__cyan.png` over `terrain/plain.png`. |
| Windows app icon | Windows | BSD 3-clause, from Flutter's project template |

## Only for building and testing

Python's standard library, the Visual Studio C++ tools on Windows, the Clang, CMake and Ninja tools on Linux, and Chrome or Edge for `browser.py check`. None of them is in the apps.

| Package | Version | Licence |
| --- | --- | --- |
| [_fe_analyzer_shared](https://pub.dev/packages/_fe_analyzer_shared) | 111.0.0 | BSD 3-clause |
| [analyzer](https://pub.dev/packages/analyzer) | 14.7.0 | BSD 3-clause |
| [args](https://pub.dev/packages/args) | 2.7.0 | BSD 3-clause |
| [async](https://pub.dev/packages/async) | 2.13.1 | BSD 3-clause |
| [boolean_selector](https://pub.dev/packages/boolean_selector) | 2.1.2 | BSD 3-clause |
| [cli_config](https://pub.dev/packages/cli_config) | 0.2.0 | BSD 3-clause |
| [cli_util](https://pub.dev/packages/cli_util) | 0.6.2 | BSD 3-clause |
| [convert](https://pub.dev/packages/convert) | 3.1.2 | BSD 3-clause |
| [coverage](https://pub.dev/packages/coverage) | 1.16.2 | BSD 3-clause |
| [fake_async](https://pub.dev/packages/fake_async) | 1.3.3 | Apache 2.0 |
| [file](https://pub.dev/packages/file) | 7.0.1 | BSD 3-clause |
| [flutter_lints](https://pub.dev/packages/flutter_lints) | 6.0.0 | BSD 3-clause |
| [frontend_server_client](https://pub.dev/packages/frontend_server_client) | 4.2.0 | BSD 3-clause |
| [glob](https://pub.dev/packages/glob) | 2.2.0 | BSD 3-clause |
| [http_multi_server](https://pub.dev/packages/http_multi_server) | 3.2.3 | BSD 3-clause |
| [http_parser](https://pub.dev/packages/http_parser) | 4.1.3 | BSD 3-clause |
| [io](https://pub.dev/packages/io) | 1.1.0 | BSD 3-clause |
| [leak_tracker](https://pub.dev/packages/leak_tracker) | 11.0.2 | BSD 3-clause |
| [leak_tracker_flutter_testing](https://pub.dev/packages/leak_tracker_flutter_testing) | 3.0.10 | BSD 3-clause |
| [leak_tracker_testing](https://pub.dev/packages/leak_tracker_testing) | 3.0.2 | BSD 3-clause |
| [lints](https://pub.dev/packages/lints) | 6.1.0 | BSD 3-clause |
| [logging](https://pub.dev/packages/logging) | 1.3.0 | BSD 3-clause |
| [matcher](https://pub.dev/packages/matcher) | 0.12.20 | BSD 3-clause |
| [mime](https://pub.dev/packages/mime) | 2.1.0 | BSD 3-clause |
| [package_config](https://pub.dev/packages/package_config) | 3.0.0 | BSD 3-clause |
| [platform](https://pub.dev/packages/platform) | 3.2.0 | BSD 3-clause |
| [pool](https://pub.dev/packages/pool) | 1.5.3 | BSD 3-clause |
| [process](https://pub.dev/packages/process) | 5.0.6 | BSD 3-clause |
| [pub_semver](https://pub.dev/packages/pub_semver) | 2.2.1 | BSD 3-clause |
| [shelf](https://pub.dev/packages/shelf) | 1.4.3 | BSD 3-clause |
| [shelf_packages_handler](https://pub.dev/packages/shelf_packages_handler) | 3.0.3 | BSD 3-clause |
| [shelf_static](https://pub.dev/packages/shelf_static) | 1.2.1 | BSD 3-clause |
| [shelf_web_socket](https://pub.dev/packages/shelf_web_socket) | 3.0.0 | BSD 3-clause |
| [source_map_stack_trace](https://pub.dev/packages/source_map_stack_trace) | 2.1.2 | BSD 3-clause |
| [source_maps](https://pub.dev/packages/source_maps) | 0.10.14 | BSD 3-clause |
| [source_span](https://pub.dev/packages/source_span) | 1.10.2 | BSD 3-clause |
| [stack_trace](https://pub.dev/packages/stack_trace) | 1.12.2 | BSD 3-clause |
| [stream_channel](https://pub.dev/packages/stream_channel) | 2.1.4 | BSD 3-clause |
| [string_scanner](https://pub.dev/packages/string_scanner) | 1.4.1 | BSD 3-clause |
| [sync_http](https://pub.dev/packages/sync_http) | 0.3.2 | BSD 3-clause |
| [term_glyph](https://pub.dev/packages/term_glyph) | 1.2.2 | BSD 3-clause |
| [test](https://pub.dev/packages/test) | 1.34.0 | BSD 3-clause |
| [test_api](https://pub.dev/packages/test_api) | 0.7.14, 0.7.16 | BSD 3-clause |
| [test_core](https://pub.dev/packages/test_core) | 0.6.22 | BSD 3-clause |
| [typed_data](https://pub.dev/packages/typed_data) | 1.4.0 | BSD 3-clause |
| [vm_service](https://pub.dev/packages/vm_service) | 15.4.0 | BSD 3-clause |
| [watcher](https://pub.dev/packages/watcher) | 1.2.1 | BSD 3-clause |
| [web_socket](https://pub.dev/packages/web_socket) | 1.0.1 | BSD 3-clause |
| [web_socket_channel](https://pub.dev/packages/web_socket_channel) | 3.0.3 | BSD 3-clause |
| [webdriver](https://pub.dev/packages/webdriver) | 3.2.0 | Apache 2.0 |
| [webkit_inspection_protocol](https://pub.dev/packages/webkit_inspection_protocol) | 1.2.1 | BSD 3-clause |
| [yaml](https://pub.dev/packages/yaml) | 3.1.4 | MIT |

Flutter itself supplies flutter, flutter_driver, flutter_localizations, flutter_test, fuchsia_remote_debug_protocol, integration_test, sky_engine. Two packages appear in two versions because each folder has its own lock file.
