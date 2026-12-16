# Android stability checks · 13 December 2026

This report preserves the original emulator configurations, commands and observations. For a current checkout, follow [Android emulator tests](testing.md#android-emulators) and [release measurements](performance.md). The [platform hosts](../platforms/) have since moved.

The maintainer confirmed the demo, vibration and sensors worked on a physical phone. All numbers below come from dedicated emulators.

## 0.5.0 and 0.6.0 on Android 11 and 15

The [0.6.0 checks archive](https://github.com/moi-meta/moi/releases/download/v0.6.0/moi-checks.zip) includes the raw reports, package digests, screenshots and logs. These are medians of cold process launches. First frame measures elapsed time from the launch marker to the first successful SDL presentation. PSS is the process's proportional set size one second after detecting that frame. Both emulators ran x86-64 directly and ARM64 through translation.

| Android | ABI | Launches per build | 0.5.0 first frame | 0.6.0 first frame | 0.5.0 PSS | 0.6.0 PSS |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 11 · 4 KiB | x86-64 · initial | 5 | 984 ms | 1,421 ms | 37.9 MiB | 38.4 MiB |
| 11 · 4 KiB | x86-64 · pooled | 15 | 984 ms | 1,010 ms | 38.1 MiB | 38.4 MiB |
| 11 · 4 KiB | ARM64 | 5 | 3,091 ms | 2,921 ms | 118.6 MiB | 120.3 MiB |
| 15 · 16 KiB | x86-64 | 5 | 1,574 ms | 1,451 ms | 36.7 MiB | 37.0 MiB |
| 15 · 16 KiB | ARM64 | 5 | 2,326 ms | 2,291 ms | 116.4 MiB | 117.8 MiB |

The first Android 11 x86-64 batch flagged a startup regression. First frame went from 984 to 1,421 ms, including 188 ms of additional time before Chez started. To check for an order effect, four more five-launch blocks ran in the order 0.6.0, 0.5.0, 0.5.0, 0.6.0. Their median first-frame times were 985.5 ms for 0.5.0 and 993 ms for 0.6.0. Pooling all 15 launches per version gives 984 and 1,010 ms. Both the repeat and pooled comparisons passed the [existing thresholds](performance.md). The archive retains the initial measurements in `moiarm/x86_64` and the individual blocks, repeat and pooled reports in its `repeat` subdirectory. In those filenames, old means 0.5.0 and new means 0.6.0. The variability prevents attributing the initial spike to a single cause.

On Android 15, the emulator's `system_server` crashed while collecting the previous version's ARM64 baseline, before testing 0.6.0. After Android recovered, both baselines were collected again before testing the new APKs. The table uses the complete comparison. The interrupted run's x86-64 report is archived separately.

Both Android 15 comparisons and the Android 11 ARM64 comparison passed. The two APKs grew by about 23–24 KiB each. Median PSS increased by up to 1,695 KiB. No physical phone was benchmarked for this release.

The [theme tests](../tests/integration/themes.ss) checked color, nested styling, focus and opaque glass fallback on Windows software rendering. The Windows demo also ran with Direct3D 11. The [studio](../examples/themes.moi) retained entered text while switching presets, corner shape and type size through MSAA, then reset to Night. The Android 11 [theme switch test](../tests/integration/theme-demo.ss) read the visible controls, switched through all three themes and checked rendered colors, focus and the tap count. A separate swipe moved the robot about 94 pixels before it returned to its original position. The form, live motion and reduced motion tests passed on Windows and Android 11.

On each Android version, both APKs completed three cold launches, two taps, five pause/resume cycles and switching to Motion and back. On Android 15, after background process reclamation each app restarted in a new process with a reset counter and accepted taps and tab changes. The separate recovery reports use the heap-ready timing marker.

## 0.4.0 and 0.5.0 on Android 11 and 15

The [0.5.0 checks archive](https://github.com/moi-meta/moi/releases/download/v0.5.0/moi-checks.zip) includes the raw samples, package hashes, screenshots and logs. Each entry is the median of five cold process launches. The emulators ran x86-64 directly and ARM64 through translation. First frame measures elapsed time from the launch marker to the first successful SDL presentation. PSS is the process's proportional set size one second after detecting that frame.

| Android | ABI | 0.4.0 first frame | 0.5.0 first frame | 0.4.0 PSS | 0.5.0 PSS |
| --- | --- | ---: | ---: | ---: | ---: |
| 11 · 4 KiB | x86-64 | 1,119 ms | 1,046 ms | 38.2 MiB | 38.0 MiB |
| 11 · 4 KiB | ARM64 | 3,258 ms | 2,904 ms | 117.4 MiB | 119.0 MiB |
| 15 · 16 KiB | x86-64 | 2,109 ms | 1,691 ms | 37.5 MiB | 35.9 MiB |
| 15 · 16 KiB | ARM64 | 2,356 ms | 2,403 ms | 116.5 MiB | 117.0 MiB |

All four comparisons passed the [existing regression checks](performance.md). The APKs grew by about 20 KiB each. Median first frame increased by 47 ms on translated ARM64 on Android 15 and decreased in the other three comparisons. Median PSS on translated ARM64 rose by 1,545 KiB and 530 KiB respectively on Android 11 and 15. Launch times varied within each batch. Host scheduling, caches and translation limit the comparison. No physical phone was benchmarked for 0.5.0.

The [live motion test](../tests/animation.ss) drew 45 intermediate frames during a 750 ms tween on both Windows software rendering and Android 11 x86-64. The painter's scalar matched the control's position throughout. Enabling reduced motion in the test app returned the element immediately. The test left system settings untouched. On Android 11 a swipe on the ARM64 demo shifted the mascot's measured horizontal center from 359.8 to 454.1 pixels. It returned to 359.8 after release, and the tap count stayed at two.

The Windows bundle passed the software and Direct3D 11 smoke tests. The form passed the Windows MSAA and Android 11 virtual accessibility, input and keyboard checks.

Each Android version and ABI completed three launches, five pause/resume cycles, two taps and switching to Motion and back. On Android 15, both APKs recovered from background process reclamation with a new process ID, a reset tap counter and working tab navigation. Separate `recovery.json` reports use the heap-ready timing marker.

## 0.3.0 and 0.4.0 on Android 11 and 15

The [0.4.0 checks archive](https://github.com/moi-meta/moi/releases/download/v0.4.0/moi-checks.zip) contains the launch samples, APK hashes, screenshots and test reports. Each cell below shows the median of five cold process launches on a dedicated emulator. First frame measures elapsed time from the launch marker through the first successful SDL presentation. PSS is the process's proportional set size one second after detecting that frame. Both emulators are x86-64 and use translation for ARM64.

| Android | ABI | 0.3.0 first frame | 0.4.0 first frame | 0.3.0 PSS | 0.4.0 PSS |
| --- | --- | ---: | ---: | ---: | ---: |
| 11 · 4 KiB | x86-64 | 1,021 ms | 1,172 ms | 37.7 MiB | 38.1 MiB |
| 11 · 4 KiB | ARM64 | 3,290 ms | 3,510 ms | 116.6 MiB | 117.8 MiB |
| 15 · 16 KiB | x86-64 | 1,712 ms | 1,455 ms | 37.8 MiB | 38.2 MiB |
| 15 · 16 KiB | ARM64 | 2,440 ms | 2,407 ms | 114.2 MiB | 115.5 MiB |

All four comparisons passed the [regression checks](performance.md). Android 11 first-frame medians increased by 151 ms on x86-64 and 220 ms on translated ARM64. Android 15 medians decreased by 257 ms and 33 ms respectively. Median PSS increased by approximately 0.5–1.3 MiB. These runs include emulator scheduling, cache effects and translation overhead. No physical phone was benchmarked for this release.

Each Android version and ABI completed three launches, five pause/resume cycles, two taps and switching to Motion and back. On Android 15, after Android reclaimed a background process, the new process started with a fresh tap counter and opened Motion. The separate `recovery.json` reports use the heap-ready timing marker.

The [form](../examples/form.moi) tests used a separate process on Windows and a disposable Android 11 emulator package. Windows MSAA reported names, roles, focus, checked and disabled states. Activating controls, entering text and traversing with Tab changed the tree. Android's virtual nodes reflected the software keyboard area, text, focus, checkbox and reset state. Dragging off Reset left the model intact. These tests cover platform APIs. Manual screen-reader usability has yet to be evaluated.

## 0.2.0 and 0.3.0 on Android 11 and 15

The [0.3.0 checks archive](https://github.com/moi-meta/moi/releases/download/v0.3.0/moi-checks.zip) contains the APK hashes, samples, screenshots and logs. Each result below is the median of five cold process launches on a dedicated x86-64 emulator. The Android 11 image used 4 KiB pages. The Android 15 image reported 16 KiB pages. Both used translation to run ARM64 code. First frame measures elapsed time from the launch marker through SDL presentation. PSS is the process's proportional set size one second after first frame detection.

| Android | ABI | 0.2.0 first frame | 0.3.0 first frame | 0.2.0 PSS | 0.3.0 PSS |
| --- | --- | ---: | ---: | ---: | ---: |
| 11 | x86-64 | 1,107 ms | 1,037 ms | 38.6 MiB | 38.2 MiB |
| 11 | ARM64 | 2,856 ms | 3,199 ms | 111.1 MiB | 117.4 MiB |
| 15 | x86-64 | 1,774 ms | 1,616 ms | 36.7 MiB | 37.3 MiB |
| 15 | ARM64 | 2,297 ms | 2,526 ms | 109.6 MiB | 115.0 MiB |

All four comparisons passed the [existing regression checks](performance.md). The translated ARM64 demo used about 5–6 MiB more memory and took 10–12% longer to present its first frame. The x86-64 runs had lower median first-frame times. These results include host load, OS caches and a different demo workload. They cannot establish a speedup or predict native ARM64 phone performance. No physical device was measured for 0.3.0.

Android reported system timeouts during the first Android 15 baseline. A system dialog then intercepted the first interaction test. We restarted the emulator and repeated both builds and architectures before testing interaction again. The table uses the complete session. Reports from the initial session have the suffix `-interrupted.json`. Its x86-64 baseline reached first frame in 3,291 ms at the median, compared with 1,774 ms in the repeat. This variation makes a direct attribution to rendering changes unreliable.

Each Android version and ABI completed three launches, five pause/resume cycles, two taps and switching to Motion and back. On Android 15 each APK also recovered after Android reclaimed the background process. The fresh process accepted a tap with the counter reset and opened Motion. The separate `recovery.json` reports use the heap-ready timing marker.

The Windows demo ran with Direct3D 11 and SDL software rendering. The software-renderer pixel test also verified clipping, rotation, alpha, gradients, cache eviction, Unicode shaping and loading a font from project assets.

## 0.1.3 and 0.2.0 on Android 11 and 15

Each row compares the signed 0.1.3 and 0.2.0 APKs using the [archived measurements](https://github.com/moi-meta/moi/releases/download/v0.2.0/moi-checks.zip) on the same x86-64 emulator. ARM64 ran through translation. Values are medians. First frame measures elapsed milliseconds from the launch marker through the first successful SDL presentation. PSS is the process's proportional set size in MiB one second after detecting that frame. Each APK ran five times per configuration, with seven runs in the repeat.

| Android | ABI | 0.1.3 first frame | 0.2.0 first frame | 0.1.3 PSS | 0.2.0 PSS |
| --- | --- | ---: | ---: | ---: | ---: |
| 11 · 4 KiB | x86-64 | 1,280 ms | 1,633 ms | 38.6 MiB | 39.2 MiB |
| 11 · 4 KiB | x86-64 repeat | 1,142 ms | 1,079 ms | 38.5 MiB | 38.7 MiB |
| 11 · 4 KiB | ARM64 | 3,886 ms | 3,121 ms | 112.9 MiB | 111.5 MiB |
| 15 · 16 KiB | x86-64 | 3,333 ms | 1,760 ms | 34.4 MiB | 37.8 MiB |
| 15 · 16 KiB | ARM64 | 3,410 ms | 2,775 ms | 113.1 MiB | 110.9 MiB |

Android 11 x86-64 crossed the time thresholds before Chez initialization and at first frame. Unrelated background warnings had filled the log buffer during the earlier ARM64 run. We enlarged that emulator's log buffer and repeated the interrupted batch. To investigate the x86-64 result, we restarted the emulator and ran both x86-64 APKs again with the same logging capacity for both versions. The repeat passed all thresholds. The data do not isolate the cause of the first slowdown.

Android 15 x86-64 used 3.4 MiB more PSS, just below the 10% regression threshold. Timing and memory include emulator overhead and depend on host load, filesystem caches and translation. These measurements do not establish native ARM64 performance.

Each emulator and ABI passed three cold launches, two taps, five pause/resume cycles and switching to Motion and back. The Android 15 process recovery checks include a fresh process, a reset tap count and a working Motion view. The recovery reports use the heap-ready timing marker and are separate from the first-frame benchmarks.

## 0.1.2 and 0.1.3 on Android 11 and 15

The [performance checks](performance.md) ran five cold process launches per signed APK on each emulator. Each emulator ran both 0.1.2 APKs before upgrading in place to 0.1.3. The table shows medians. PSS was sampled one second after detecting the first frame.

| Android | APK | 0.1.2 first frame | 0.1.3 first frame | 0.1.2 PSS | 0.1.3 PSS |
| --- | --- | ---: | ---: | ---: | ---: |
| 11 · 4 KiB | x86-64 | 1,032 ms | 956 ms | 46.5 MiB | 39.0 MiB |
| 11 · 4 KiB | ARM64 translated | 3,268 ms | 3,152 ms | 120.0 MiB | 113.5 MiB |
| 15 · 16 KiB | x86-64 | 3,712 ms | 1,672 ms | 48.0 MiB | 34.9 MiB |
| 15 · 16 KiB | ARM64 translated | 3,582 ms | 2,257 ms | 124.7 MiB | 112.4 MiB |

All four comparisons passed the regression thresholds. Android 15 showed the largest drop in time before Chez started. The window change applies only to Android 15 and later. Both Android versions used the new non-debuggable demo APKs. Host load, warm caches and ARM translation affect the results. The [release checks](https://github.com/moi-meta/moi/releases/download/v0.1.3/moi-checks.zip) include the samples and APK hashes.

Both APKs passed three cold launches and five pause/resume cycles on each emulator. On Android 15, both also recovered after Android reclaimed the background process. The new process accepted a tap, opened Motion and returned to Hello.

## 0.1.1 and 0.1.2 on Android 11

The [performance checks](performance.md) ran each signed APK five times on the same 4 KiB Google APIs emulator. The table shows medians. Time to heap ready includes activity startup, SDL setup, asset loading and Chez initialization. Only 0.1.2 reported the first successful frame presentation.

| APK | Version | To heap ready | First frame | PSS |
| --- | --- | ---: | ---: | ---: |
| x86-64 | 0.1.1 | 1,092 ms | unavailable | 46.2 MiB |
| x86-64 | 0.1.2 | 792 ms | 1,022 ms | 47.2 MiB |
| ARM64 translated | 0.1.1 | 4,429 ms | unavailable | 121.9 MiB |
| ARM64 translated | 0.1.2 | 2,564 ms | 2,778 ms | 120.5 MiB |

Both architectures reached the heap-ready marker sooner in the 0.1.2 runs. Memory moved by about 1 MiB in opposite directions. Host load, warm caches and ARM translation affect these measurements. The original 0.1.0 report below used a different timing marker.

## Archived v0.1.0

The original ARM64 APK is **6,046,138 bytes** and the x86-64 APK is **6,542,076 bytes**. Both matched the archived SHA-256 checksums. Both passed signature verification, ZIP alignment with 16 KiB native library alignment, and ELF load segment checks for SDL3 and the application library.

Each row summarizes five cold process starts with the same APK. The app ran the Scheme calculation before and after garbage collection on each launch. Each row also passed a separate process recovery check.

| Android | Page size | APK | Median Android launch | Median to Scheme check | Median PSS |
| --- | ---: | --- | ---: | ---: | ---: |
| 11 | 4 KiB | x86-64 | 537 ms | 889 ms | 46.0 MiB |
| 11 | 4 KiB | ARM64 translated | 1,899 ms | 6,720 ms | 120.7 MiB |
| 15 | 16 KiB | x86-64 | 1,098 ms | 2,347 ms | 48.8 MiB |
| 15 | 16 KiB | ARM64 translated | 2,399 ms | 5,236 ms | 127.4 MiB |

[Android launch time](https://developer.android.com/topic/performance/issues/launch-time) uses `TotalTime` from `am start -W` with a cold launch. The Scheme measurement starts at a device log marker just before launch and ends at `after GC: 42`. It includes shell and startup overhead and ends before the first Scheme draw. [Proportional set size](https://developer.android.com/tools/dumpsys) (PSS) comes from `dumpsys meminfo -s` about one second after the Scheme check.

The Android 15 Google APIs image reported 16,384 bytes through `getconf PAGE_SIZE`. The emulator [simulates 16 KiB pages](https://developer.android.com/guide/practices/page-sizes) on x86-64. Both Android versions use translation for ARM64. The results include emulator load and translation overhead. Comparing these rows cannot isolate the cost of page size or predict phone performance.

## What passed

- **Process death.** The test tapped the demo, sent it to the background, waited for the pause event and asked Android to reclaim the process with `am kill`. It verified that the old process disappeared and the next launch had a new process ID. The in-memory tap count started fresh. The new process accepted a tap, opened Motion and returned to Hello.
- **Permission dialogs.** On Android 11 and 15, a separate x86-64 test package requested physical activity permission without reading any activity data. Scheme received exactly one callback per completed request. Denial and grant agreed with the OS state. A repeat request returned the existing grant. Terminating the caller mid-dialog and relaunching produced no stale callback. The test dismissed a leftover Android 11 system prompt before continuing. The demo retained its original manifest.
- **Diagnostics.** With an empty `petite.boot`, the archived Windows bundle returned status 1 and logged a generic missing-assets message with no detail. The shared loader now identifies the file and distinguishes unreadable and empty assets. Windows regression tests checked a missing `app.boot`, an empty `petite.boot` and an exception in the draw callback. Each returned status 1. The Android test package logged the deliberate draw exception once on each of Android 11 and 15.
- **Rebuilt demo.** After the loader change, both Android architectures passed three cold launches and five Home/resume cycles per image. The tap count survived every resume. Each run opened Motion and returned to Hello. The Windows ZIP passed the three-frame smoke test, starter generation and mocked service checks.
- **Build checks.** The [GitHub Actions workflow](../.github/workflows/stability.yml) passed `actionlint` and the [hosted v0.1.1 run](https://github.com/moi-meta/moi/actions/runs/49018091331). All six build and verification steps also passed locally for 0.1.2.

## Repeat the checks

Follow the [emulator setup and verification commands](testing.md#android-emulators) for the emulator profiles. Run one architecture at a time because both demo packages share an application ID. Run `moi tools verify-apks --source dist/v0.6.0` and pass `--source dist/v0.6.0` to `moi test --suite stability` and `moi test --suite android` to check the archived APKs. The process tests write each sample, the APK digest and a screenshot to `build/stability/<avd>-<abi>/`. Copy the pause and resume results in `build/checks/<abi>/` before testing the same ABI on another Android version.
