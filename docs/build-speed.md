# SDK and release build measurements

These December 2026 measurements use the generated Counter project. Larger applications and cold dependency downloads can take longer. See [running the benchmark](testing.md#measuring-build-speed) and [cache controls](projects.md#incremental-builds).

## Release builds on Windows x64

The comparison used a Xeon E-2176M with separate source snapshots from before the change (`6a383e7`) and with the new cache (`57567b8`). Both used the same prepared SDK, warm Gradle dependencies and the same release commands through `moi.ps1`. Android timings cover unsigned ARM64 APKs. Windows timings include portable ZIP packaging. The first build used an empty project build directory and no prewarmed framework artifacts. It was measured once for each snapshot, so treat differences in that row with caution.

For each warm run, the edit changed the button label to a new value, then the repeat rebuilt exactly that input. The table shows medians of three trials per snapshot, reversing the order in the middle trial. All 33 Scheme libraries were reusable on each label edit. The repeat also reused the linked boot images.

| Operation | Windows before | Windows 0.33 | ARM64 Android before | ARM64 Android 0.33 |
| --- | ---: | ---: | ---: | ---: |
| First build | 30.12 s | 19.49 s | 39.07 s | 41.46 s |
| Change a label | 7.66 s | 5.13 s | 11.27 s | 9.52 s |
| Rebuild unchanged | 8.51 s | 2.28 s | 10.12 s | 6.64 s |

The Android first build took longer in this sample. The cache occupied 4.52 MiB for the Windows benchmark and 5.07 MiB for ARM64 after the first edit. Whole-program code generation still runs after an edit, and Gradle still verifies and packages the Android app. These measurements do not meet the early goals of a two-second Windows edit, a five-second Android edit or a half-second unchanged build.

## Installation and live updates

Run `pwsh -NoProfile -File tests/live.ps1 -Application -MeasurePaint` to time five saves through the running painter. For a headless Windows run, set `SDL_VIDEO_DRIVER=dummy` in the test process. The watcher coalesces writes for 40 ms, compiles a local LZ4 update, then checks the source revision again before asking the app to reload. A save during compilation triggers another pass.

With downloads already local, the previous installer spent 479 seconds preparing both Android targets from source. Those tools occupied 3.09 GiB excluding the download cache. A fresh Windows installation from the prebuilt release fixture took 5.31 seconds and occupied 78.5 MiB for Chez and the framework before any app builds. The installs perform different work. Platform dependencies move to the first build, and the prebuilt archive includes a host compiler, both cross-compilers and 22 common release libraries per target. The first installed Windows counter reused 21 of its 33 libraries. These figures exclude GitHub download time and PowerShell installation.

After initializing the live host, the median time to compile an update was 234 ms for Windows and 258 ms for Android ARM64 over three edits. A separate Windows test measured 488 ms from saving the view to the updated painter reporting its label, over five edits with the SDL dummy video driver. This includes file watching and the running application's reload protocol. It does not measure display latency or Android device transfer time.

## Hosted Android builds

The [host matrix](https://github.com/moi-meta/moi/actions/runs/49342876794) measures one ARM64 release build per machine, including first-use Android downloads. It also checks the installer with a local source release and builds the host compiler from source. Hardware and download conditions differ from the Windows run.

| Host | Install | Host and framework | First build | Change a label | Rebuild unchanged | Live update compilation |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ubuntu 24.04 x64 | 214 s | 96.5 MiB | 70.54 s | 3.51 s | 1.87 s | 106 ms |
| macOS 15 arm64 | 299 s | 95.2 MiB | 132.44 s | 5.17 s | 3.64 s | 242 ms |

## Design choices

The CLI hashes the entry point, planned library sources and compiler inputs before restoring objects. A complete program cache hit verifies the linked boot images and native module list and skips staging intermediate library objects. Edits still check each reused library and its dependencies. Use `MOI_BUILD_TRACE=1` to distinguish skipped libraries from reused objects.

On Windows, the CLI reuses an existing release ZIP only after checking SHA-256 digests of the archive and all input names and bytes. It still stages content, checks native dependencies and copies private symbols separately. The test in `tests/desktop-release.ps1` damages the test ZIP and adds an asset to verify both cases rebuild correctly.

The Android release task graph uses Gradle's configuration cache. Project metadata and module declarations are tracked file inputs, so changing a package ID, version, renderer or native feature reconfigures the graph. The Android tools still check native dependencies and package contents. Signing remains a separate CLI step. Set `MOI_CACHE=off` to omit the CLI's configuration cache flag.

Release builds use LZ4 for local objects. Windows converts the stripped images to LZ4-compressed Chez VFASL. Android keeps the standard cross-compiled FASL representation with gzip inside each boot asset. The target's stripped Petite runtime is shared across entry edits. Its cache key includes the compiler, target, tool sources and original boot image. Each restore verifies the bytes. A damaged or missing runtime forces regeneration. With `MOI_BUILD_TRACE=1`, look for `Whole program` to separate linking time from the rest of the build.

Chez reads the import graph because it already understands Scheme datums and the implicit moi prelude. The shell still handles bootstrapping, platform tools, SHA-256 checks and process launching. This lets a clean install start before Chez is available. The dependency planner never evaluates application forms. Native dependencies still go through archive verification, staging and the target build system. A warm Scheme cache cannot skip signing or introduce a development compiler into a release.
