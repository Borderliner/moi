# Native host

The entry point is [runtime/main.c](runtime/main.c). [CMakeLists.txt](CMakeLists.txt) selects the Chez kernel, SDL and one platform backend. Application state, navigation and product behavior belong in Scheme.

| Directory | Responsibility |
| --- | --- |
| `runtime/` | Start Chez, coordinate SDL events and lifecycle, register foreign procedures and stop services. |
| `rendering/` | Canvas, geometry, textures, fonts, effects and shaders. `media.c` owns image and text rendering. |
| `input/` | Window and control events, text input and clipboard snapshots. |
| `text/`, `accessibility/` | Shared contracts for shaping and accessibility. |
| `platform/` | Shared SDL device support and the Android, Windows, Linux and macOS adapters for the core contracts. |
| `modules/` | Import-selected services. Each directory owns its native implementation, including its OS backends. |
| `plugins/` | Load the CLI-selected package sources and dispatch plugin callbacks. |

[modules/build.cmake](modules/build.cmake) groups each optional service with its dependencies. The CLI writes module selections from the program's imports. The native host registers the selected bindings in [runtime/modules.c](runtime/modules.c). Keep decoders and other optional dependencies out of the default link. The development host may include extra modules for live edits.

[Native capabilities](../docs/capabilities.md) describes the platform matrix and import checks. When adding an adapter, update the [catalog](../scheme/moi/private/capabilities.sls), the build flags, the host identifiers and the release probes together.

The public ABI 1 headers remain [moi_plugin.h](moi_plugin.h) and [moi_playback.h](moi_playback.h). Packages include them by name. Other paths here are private implementation details. See [native packages](../docs/plugins.md) and [integration tests](../docs/testing.md#integration-runner).
