# SDK and release build measurements

These are historical results from several SDK revisions. For a new run, start with the [build cache and project settings](projects.md), record the SDK and app revisions and distinguish a clean setup, a first build and a cached edit. Keep the final packaging step the same across samples.

These December 2026 measurements use the generated Counter project. Larger applications and cold dependency downloads can take longer. See [running the benchmark](testing.md#measuring-build-speed) and [cache controls](projects.md#incremental-builds).

## Windows and Android build times

The performance work for 0.39.0 used a Windows x64 Xeon E-2176M, a prepared SDK and warm Gradle dependencies. The table shows medians of three paired trials per target. Each trial ran a fresh PowerShell process for a new button label, then another for identical input. The order of the two source snapshots reversed in the middle trial. All 34 Scheme libraries were reusable on edits. The Windows build produced a portable ZIP and the Android build produced an unsigned ARM64 APK.

| Counter | Windows 0.38.0 | Windows updated | Android 0.38.0 | Android updated |
| --- | ---: | ---: | ---: | ---: |
| Change a label | 4.15 s | 3.52 s | 9.47 s | 8.08 s |
| Rebuild unchanged | 2.27 s | 1.76 s | 5.90 s | 6.12 s |

Whole-program compilation took a median 891 ms on Windows and 802 ms for ARM64 after an edit. Gradle reused its configuration in all three Android edits and reported 3–4 seconds per invocation. Unchanged Android builds ran slightly slower in these pairs. The goal of a half-second unchanged build remains open, as do the two-second Windows and five-second Android edit goals. System load varied. A separate clean checkout of the updated sources took 15.44 s and 25.91 s for the first Windows and Android builds, then 1.70 s and 5.22 s for unchanged builds.

For development, a Windows save reached the running painter in a median 438 ms, down from 536 ms over five saves using SDL's dummy driver. These timings include the watcher, compilation and reload, and exclude display scanout. In separate three-edit compiler-only runs, Windows went from 249 to 178 ms and Android ARM64 from 236 to 245 ms. Android device transfer and drawing are outside that measurement.

## 0.33 release builds on Windows x64

The comparison used a Xeon E-2176M with separate source snapshots from before the change (`6a383e7`) and with the new cache (`57567b8`). Both used the same prepared SDK, warm Gradle dependencies and the same release commands through `moi.ps1`. Android timings cover unsigned ARM64 APKs. Windows timings include portable ZIP packaging. The first build used an empty project build directory and no prewarmed framework artifacts. It was measured once for each snapshot, so treat differences in that row with caution.

For each warm run, the edit changed the button label to a new value, then the repeat rebuilt exactly that input. The table shows medians of three trials per snapshot, reversing the order in the middle trial. All 33 Scheme libraries were reusable on each label edit. The repeat also reused the linked boot images.

| Operation | Windows before | Windows 0.33 | ARM64 Android before | ARM64 Android 0.33 |
| --- | ---: | ---: | ---: | ---: |
| First build | 30.12 s | 19.49 s | 39.07 s | 41.46 s |
| Change a label | 7.66 s | 5.13 s | 11.27 s | 9.52 s |
| Rebuild unchanged | 8.51 s | 2.28 s | 10.12 s | 6.64 s |

The Android first build took longer in this sample. The cache occupied 4.52 MiB for the Windows benchmark and 5.07 MiB for ARM64 after the first edit. Whole-program code generation still runs after an edit, and Gradle still verifies and packages the Android app. These measurements do not meet the early goals of a two-second Windows edit, a five-second Android edit or a half-second unchanged build.

## Installation and live updates

Run `moi test --suite live --application --measure-paint` to time five saves through the running painter. For a headless Windows run, set `SDL_VIDEO_DRIVER=dummy` in the test process. The watcher coalesces writes for 40 ms, compiles a local LZ4 update, then checks the source revision again before asking the app to reload. A save during compilation triggers another pass.

With downloads already local, the previous installer spent 479 seconds preparing both Android targets from source. Those tools occupied 3.09 GiB excluding the download cache. A fresh Windows installation from the prebuilt release fixture took 5.31 seconds and occupied 78.5 MiB for Chez and the framework before any app builds. The installs perform different work. Platform dependencies move to the first build, and the prebuilt archive includes a host compiler, both cross-compilers and 22 common release libraries per target. The first installed Windows counter reused 21 of its 33 libraries. These figures exclude GitHub download time and PowerShell installation.

In 0.33, after initializing the live host, the median time to compile an update was 234 ms for Windows and 258 ms for Android ARM64 over three edits. A separate Windows test measured 488 ms from saving the view to the updated painter reporting its label, over five edits with the SDL dummy video driver.

## Hosted Android builds

The [host matrix](https://github.com/moi-meta/moi/actions/runs/49342876794) measures one ARM64 release build per machine, including first-use Android downloads. It also checks the installer with a local source release and builds the host compiler from source. Hardware and download conditions differ from the Windows run.

| Host | Install | Host and framework | First build | Change a label | Rebuild unchanged | Live update compilation |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ubuntu 24.04 x64 | 214 s | 96.5 MiB | 70.54 s | 3.51 s | 1.87 s | 106 ms |
| macOS 15 arm64 | 299 s | 95.2 MiB | 132.44 s | 5.17 s | 3.64 s | 242 ms |
| [macOS 15 Intel](https://github.com/moi-meta/moi/actions/runs/49342876794/job/151855176251) | 748 s | 95.9 MiB | 182.90 s | 7.40 s | 5.38 s | 256 ms |

## Hosted macOS desktop builds

The [cold desktop run](https://github.com/moi-meta/moi/actions/runs/49626409752) timed native toolchain preparation after downloading the dependencies. Each runner built Chez Scheme 10.4.1 and SDL3 3.4.22 from source with Xcode 16.4. Subsequent CI runs can restore those tools from cache.

| macOS 15 host | Chez | SDL3 |
| --- | ---: | ---: |
| Apple silicon | 316.22 s | 77.64 s |
| Intel | 941.36 s | 148.09 s |

The [desktop release run](https://github.com/moi-meta/moi/actions/runs/49631548786) restored both toolchains and checked the generated Counter project before building it. Each time includes CLI startup, packaging, icon conversion, ad-hoc signing and verification. These are single observations on hosted machines. The edit changes the greeting in `main.moi`.

| macOS 15 host | First Counter release | Rebuild unchanged | Change a label |
| --- | ---: | ---: | ---: |
| [Apple silicon](https://github.com/moi-meta/moi/actions/runs/49631548786/job/152853709102) | 13.69 s | 4.29 s | 4.57 s |
| [Intel](https://github.com/moi-meta/moi/actions/runs/49631548786/job/152853710026) | 20.87 s | 5.86 s | 6.14 s |

## Design choices

The CLI hashes the entry point, planned library sources and compiler inputs before restoring objects. A complete program cache hit verifies the linked boot images and native module list and skips staging intermediate library objects. Edits still check each reused library and its dependencies. Use `MOI_BUILD_TRACE=1` to distinguish skipped libraries from reused objects.

On Windows, the CLI reuses an existing release ZIP only after checking SHA-256 digests of the archive and all input names and bytes. It still stages content, checks native dependencies and copies private symbols separately. The test in `moi test --suite desktop-release` damages the test ZIP and adds an asset to verify both cases rebuild correctly.

The Android release task graph uses Gradle's configuration cache. Project metadata and module declarations are tracked file inputs, so changing a package ID, version, renderer or native feature reconfigures the graph. The Android tools still check native dependencies and package contents. Signing remains a separate CLI step. Set `MOI_CACHE=off` to omit the CLI's configuration cache flag.

Release builds use LZ4 for local objects. Windows converts the stripped images to LZ4-compressed Chez VFASL. Android keeps the standard cross-compiled FASL representation with gzip inside each boot asset. The target's stripped Petite runtime is shared across entry edits. Its cache key includes the compiler, target, tool sources and original boot image. Each restore verifies the bytes. A damaged or missing runtime forces regeneration. With `MOI_BUILD_TRACE=1`, look for `Whole program` to separate linking time from the rest of the build.

Chez reads the import graph because it already understands Scheme datums and the implicit moi prelude. The shell still handles bootstrapping, platform tools, SHA-256 checks and process launching. This lets a clean install start before Chez is available. The dependency planner never evaluates application forms. Native dependencies still go through archive verification, staging and the target build system. A warm Scheme cache cannot skip signing or introduce a development compiler into a release.
