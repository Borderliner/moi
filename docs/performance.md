# Release performance

Use the [profiling guide](profile.md) to collect a new trace. The tables below describe individual runs and their configurations. Compare results with the same app, release profile, ABI, renderer and workload. A translated Android run, a desktop software renderer and a physical phone answer different questions.

## Automatic UI keys

Run `moi test --suite identity` to compare a mixed row and 128 labels with
explicit or automatic keys. The [Chez benchmark](../tests/identity-bench.ss)
uses release bindings with inspector information disabled. It runs on the
host without SDL, a GPU or a display. It measures the first expansion after
loading the libraries, then reports medians of seven warmed batches for
expansion, compilation including expansion, building the element tree and
building plus reconciliation. The allocation counts use cumulative Chez
statistics, including allocations reclaimed by the collector.

To compare an older checkout, run the same script with its Scheme libraries
and pass `baseline` to skip the repeated unkeyed labels that 0.66 rejects.
With Chez on PATH, use `scheme --libdirs "tests/mocks;scheme" --script
tests/identity-bench.ss baseline` from the older checkout, substituting
the path to the new script. On Unix, separate the library directories with
`:`. Alternate versions on the same host and compare several fresh processes.

The [expansion check](../tests/views.ss) verifies that automatic keys compile
to literals. The macro caches a bounded number of common literals during
expansion. Wider groups use the same deterministic rule on a cache miss.
The benchmark reports host timings separately from correctness tests so
another workload on a CI runner cannot turn a timing fluctuation into a
failed identity test.

## Release workloads

### Automated release checks

The Windows job runs three fresh Tally processes with SDL software rendering. It uses the real example's view and reducer with 40 synthetic report updates in place of a file picker. This keeps private files, external services and GPU availability out of the test.

```sh
moi test --suite workloads --target windows --app tally --runs 3 --budget tests/workloads/ci.json
```

The [CI budget](../tests/workloads/ci.json) checks the median of three launches for each metric. The limits are 1,000 ms to show the first rendered window, 96 MiB of peak working set, 60 ms for the 95th percentile of frame work and 5 MiB for the compressed release ZIP. Each process must finish all 40 updates. These are regression limits for shared runners. Use the [device budgets](#reproduce-the-comparison) to evaluate animation smoothness.

Every workload records its actual release archive size in bytes next to the traces. Older captures remain readable. A missing size fails any budget that requires it. The [core package check](capabilities.md#conformance-checks) separately measures releases without the recorder.

### 0.50.0 stabilization sample

Three launches per app on a Windows machine with a 60 Hz display gave the following medians. A game was using the GPU during both sets of runs, so startup and frame times can vary substantially. Treat these numbers as observations, with no speedup claim. The ZIPs include test instrumentation and Sona's media fixtures.

| Workload | 0.49.0 launch | 0.50.0 launch | Peak working set | Frame p95 | ZIP |
| --- | ---: | ---: | ---: | ---: | ---: |
| Tally, software report | — | 255 ms | 53.3 MiB | 16.9 ms | 4.03 MiB |
| Daybreak, calendar | 380 ms | 402 ms | 102.7 MiB | 18.1 ms | 5.77 MiB |
| Folio, scroll | 348 ms | 423 ms | 85.0 MiB | 18.0 ms | 4.05 MiB |
| Sona, library | 935 ms | 818 ms | 168.8 MiB | 18.1 ms | 41.64 MiB |

Folio search exceeded its dedicated 24 ms target at 39.7 ms. Presentation alone reached 39.3 ms at p95. Repeat the full hardware comparison without competing GPU workloads before drawing conclusions. The Windows and Android device thresholds are unchanged.

### Launch and frame times

These are medians of five release runs per configuration, comparing 0.38.0 with the performance changes for 0.39.0. Each launch starts a new process. Filesystem caches can stay warm. On Windows the clock stops when the first rendered window is shown. On Android it stops at the first successful SDL present. Both sets passed the [workload budgets](#reproduce-the-comparison).

| App and renderer | Windows before → after | A34 before → after |
| --- | ---: | ---: |
| Daybreak · default | 423 → 357 ms | 1,673 → 645 ms |
| Daybreak · SDL GPU | 707 → 734 ms | 1,141 → 818 ms |
| Folio · default | 375 → 367 ms | 1,245 → 406 ms |
| Sona · SDL GPU | 1,253 → 642 ms | 735 → 555 ms |

The [Windows results](performance-039-windows.csv) use Direct3D 11 by default on a Xeon E-2176M and Quadro P3200 at 60 Hz. The [Android results](performance-039-a34.csv) use OpenGL ES by default on a Galaxy A34 running Android 16 at 120 Hz. Both files retain the initial performance pass (`updated`) and a separate diagnostic probe (`sync`). The `0.39.0` rows cover the final Android suite and Windows Sona. The Windows Daybreak and Folio figures come from the initial pass, before the final shader changes.

The 200 ms Windows and 500 ms ARM64 launch goals remain open. On Windows, loading the preprocessed Chez boot images cut Daybreak's median Chez initialization from 63 to 20 ms with Direct3D 11. Renderer creation alone took 192 ms there and 496 ms with SDL GPU. Android keeps standard boot images. A cross-compiled VFASL trial failed before first present. With the new compression settings the Daybreak APK grew by about 52 KiB.

In the initial pass, Sona regressed to 930 ms on the A34. Chez initialization took 348 ms, up from 258 ms. After [narrowing code page permission changes](#loading-chez-on-android), that stage took 112 ms and the full launch beat the baseline by 180 ms. The loader overhead predates 0.39.0. Scheduling varied between launches, so these runs cannot attribute the whole initial regression to one change. On Windows, Daybreak started slightly slower with SDL GPU and a concurrent build overlapped the Sona baseline.

### Sona over paused video

| Active frame p95 | Windows before → after | A34 before → after |
| --- | ---: | ---: |
| Open library | 46.31 → 17.62 ms | 40.91 → 49.26 ms |
| Dismiss library | 17.04 → 17.03 ms | 25.48 → 15.26 ms |
| Scroll titles | 17.47 → 17.52 ms | 33.31 → 24.49 ms |
| Scroll queue | 17.10 → 17.17 ms | 32.24 → 24.34 ms |
| Flick library | 18.83 → 17.10 ms | 32.49 → 27.33 ms |

The A34 took 30.43 ms per frame scrolling 432 titles in the initial pass. The list already mounted only the visible rows and a buffer. Reusing the background still left a 13-sample glass filter running over each panel, and the renderer flushed queued draws before changing shared shader parameters. Keeping separate parameters for up to 16 queued effects brought the median to 21.60 ms in three diagnostic runs. Reusing a [filtered backdrop](canvas.md#backdrop-blur-glass-and-shadows) brought it to 16.90 ms over five runs. The queue took 16.78 ms. Windows reached 16.61 and 16.63 ms respectively.

| A34 app frames per second | 0.38.0 | Initial pass | 0.39.0 |
| --- | ---: | ---: | ---: |
| Scroll titles | 32.5 | 32.5 | 55.3 |
| Scroll queue | 33.1 | 33.0 | 54.6 |
| Flick library | 33.5 | 33.3 | 54.7 |

For each phase, divide the number of frames by the sum of their `gap` values in seconds, then take the median across five runs. This includes time between frames. The rates describe app cadence and cannot establish how many frames reached the display. The A34 still misses its 8.33 ms display interval. Opening the library improved from 16.06 to 10.03 ms at the median but regressed at p95. The third frame was the slowest in all five final runs.

The [synchronization probe](#reading-the-system-trace-and-gpu-probe) measured three additional runs before the batching and blur changes. Windows probe data predates backdrop reuse. Each column gives the median of independent p95 call times in milliseconds. Blocking for GPU idle changes the workload and includes display pacing.

| Probe | Draw | Flush | Present | Wait for GPU |
| --- | ---: | ---: | ---: | ---: |
| Windows · open library | 14.98 | 0.93 | 0.77 | 15.47 |
| A34 · open library | 48.41 | 0.76 | 6.33 | 19.24 |
| A34 · scroll titles | 24.38 | 0.64 | 4.53 | 26.69 |

In four separate A34 Perfetto traces, SurfaceFlinger latched all 838 numbered buffers observed at submission. Daybreak accounted for 206 on OpenGL ES and 203 on SDL GPU, Folio for 164 and Sona for 265. The traces lack per-buffer display deadlines for the SDL surface, so late frames and drops before submission remain possible. A single injected Daybreak tap per renderer took 22.85 and 12.36 ms from press dispatch to the first calendar present, respectively, or 10.32 and 7.61 ms from release dispatch.

### Sona 0.5.2 on the Galaxy A34

After moi 0.39.0, we measured the compact SDL GPU player on the same 120 Hz A34. The [release results](performance-sona-052.csv) compare Sona 0.5.1 on moi 0.39.0 with Sona 0.5.2 on this checkout. Frame times are medians across five runs. The sheet opens over a paused video. The scroll and flick tests use 432 in-memory tracks and a moving playhead.

| Phase | Median frame, ms | p95 frame, ms | SurfaceFlinger buffers/s |
| --- | ---: | ---: | ---: |
| Open Library | 10.03 → 9.44 | 49.26 → 14.91 | 64.7 → 102.2 |
| Dismiss Library | 10.16 → 9.21 | 15.26 → 18.68 | 85.6 → 86.3 |
| Scroll titles | 16.90 → 7.96 | 24.49 → 10.24 | 56.2 → 120.0 |
| Scroll queue | 16.78 → 7.74 | 24.34 → 9.47 | 55.7 → 114.0 |
| Flick Library | 16.94 → 8.03 | 27.33 → 9.50 | 55.4 → 115.5 |

The third opening frame used to measure and rasterize many labels at once. In a separate instrumented run, 14 measurements took 20 ms and rasterization took another 23 ms. Android now reuses text styles and handles simple lines directly. After the first present, compact Sona prepares at most two mounted painters per frame, then prepares the glass layer. Opening immediately can interrupt preparation. Reduced motion skips it. The slowest opening frame across all five runs fell from 53.39 to 17.27 ms. Median launch was 555 → 551 ms.

The moving sheet still draws live. Once settled, it reuses a [transparent glass layer](canvas.md#backdrop-blur-glass-and-shadows) over the keyed landscape. The cache costs one RGBA texture, about 9.64 MiB at 1080 × 2340. Covered artwork and transport surfaces skip painting while their controls stay mounted.

The last column uses separate Perfetto captures, one before and the median of three after. SurfaceFlinger latched all 1,202 numbered submissions in the three new traces. The queue ranged from 110.3 to 119.9 buffers/s. Short peaks and queuing can hide uneven pacing. The 8.33 ms target is still missed at p95, especially on dismissal, which regressed in this sample. These tests exclude decoding during scrolling, user album art and physical scanout deadlines.

On the 60 Hz Windows machine, the five-run median for title scrolling was 16.61 → 16.69 ms. Library opening p95 was 17.62 → 17.53 ms. Median launch rose from 642 to 689 ms. The two sets ran at different times, so a matched startup comparison is still needed.

### Android window startup

On Android 15 and later, an edge-to-edge surface can stay the size of the display in windowed mode. SDL 3.4.22 can request that initial mode again during OpenGL ES setup and wait up to 500 ms for a resize. The activity acknowledges duplicate requests until the first actual mode change, then forwards all style commands to SDL.

On an A34 running Android 16, an earlier Daybreak trace took 547 ms from pixel format selection to the renderer log. With the duplicate wait removed, the median time inside renderer creation was 31 ms over five launches. These intervals have different boundaries. Use the end-to-end launch comparison to assess the change.

### Loading Chez on Android

The Sona benchmark loads 470 entries from Petite and 117 from the app. In Chez 10.4.1, the boot loader changes code page permissions across generations for every entry, even for ordinary FASL. The cost varies with the size of the code heap and system load. The [Android build](../platforms/android/native/chez-fasl.cmake) generates a local copy of the loader that uses Chez's ordinary generation-zero allocation path for these entries. VFASL can allocate directly in static space and retains its original path. Both paths preserve write-or-execute protection and instruction-cache synchronization. The installed Chez sources stay unchanged.

When updating Chez, check `S_code` in `alloc.c`, the code write window in `fasl_entry`, and the current-segment handling in `segment.c`. Run the workload tests on ARM64 and the release and worker tests on the 16 KiB emulator. Compare `chez_ms` separately from process launch to detect changes hidden by Android scheduling.

### Idle energy on battery

The passive event loop now waits up to 500 ms. SDL events, lifecycle changes and Android deep links can wake it immediately. Timers and animation deadlines shorten the wait. Pending permissions and workers retain their 12 ms bound, as do development hosts and native plugins. Gamepad builds keep a 100 ms ceiling.

On the unplugged A34, one temporary release build alternated between the original and new limits on the same stationary Daybreak screen. After 15 seconds of settling, Android reported current and voltage every two seconds. Each interval lasted one minute. The charge counter only changed once across the trial. Integrating the instantaneous readings gives the following **whole-phone estimates**.

| Wait limit | Wait calls | Mean power | Energy |
| ---: | ---: | ---: | ---: |
| 100 ms | 595 | 840 mW | 14.03 mWh |
| 500 ms | 120 | 688 mW | 11.49 mWh |
| 500 ms | 121 | 775 mW | 12.94 mWh |
| 100 ms | 594 | 885 mW | 14.78 mWh |

Wait calls fell by about 80%. Display, radio and background activity contribute to the power readings. One trial cannot establish a battery-life improvement for the app.

Run `moi test --suite workloads --target arm64-v8a --serial DEVICE --battery`. Unplug when prompted, leave the app untouched in front and reconnect after the completion message. The activity keeps its own window awake. Run `moi test --suite idle-summary --source PATH/idle.csv` on the saved samples. The test removes its package after reconnecting.

### Reading the system trace and GPU probe

For Android, append `--system-trace` to the [workload command](#reproduce-the-comparison). Each configuration gets an extra process launch after timing. The runner records nine seconds of graphics, view, input and frame timeline events. It taps the date only after checking that the temporary Daybreak window has focus. Use an unlocked test device, leave it untouched and keep the raw traces private. They can contain other process and window names. The runner removes its trace files from the device.

Run `trace_processor_shell query -f tests/workloads/android-trace.sql PATH/system.pftrace` with Perfetto. The query matches numbered buffers accepted and latched by SurfaceFlinger on Android 16. Verify that counts are nonzero and the expected surface is present before interpreting them. A missing latch at a trace boundary can be a pending frame. A slow application can also miss display deadlines even when the compositor latches every submitted buffer. The tap measurement spans Android publishing the event to the end of the first calendar present. It excludes touch hardware and final display scanout.

Use `--sync-probe --runs 3` in place of `--compare-renderers` to run Sona alone. The extra probe flushes the SDL render queue, presents, then waits for the GPU to go idle. The summary reports separate p95 values for `flush_us`, `submit_us` and `gpu_wait_us`. They measure elapsed CPU-side calls. Blocking changes the pipeline and can include display pacing. Do not add independent percentiles or compare these serialized frames with a normal frame budget. Ordinary runs include none of these forced synchronization calls. The `sdl_us`, `window_us` and `renderer_us` columns partition startup through renderer setup.

### Renderer selection

On the Galaxy A34, Daybreak reached its first frame 173 ms sooner with OpenGL ES and used 78 MiB less peak memory than with SDL GPU. On Windows, Direct3D 11 started sooner and had a slightly lower 95th percentile calendar frame time. **SDL GPU stays opt-in.** Measure the app on its target hardware before changing the default.

### 0.30.0 results

These are medians of five process-cold runs per configuration. The [Android data](performance-030-a34.csv) came from an SM-A346E running Android 16 on native ARM64 at 120 Hz. The [Windows data](performance-030-windows.csv) came from an x64 Xeon E-2176M with a Quadro P3200 at 60 Hz. Filesystem caches could remain warm. See [earlier emulator results](renderer.md#0180) separately.

| Daybreak | Launch to first frame | Inside Chez startup | Peak | Idle | Calendar frame p50 / p95 | Open action to present |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A34 · OpenGL ES | 1,637 ms | 684 ms | 184.5 MiB | 121.3 MiB | 8.27 / 17.03 ms | 6.60 ms |
| A34 · SDL GPU | 1,156 ms | 486 ms | 263.0 MiB | 187.3 MiB | 7.90 / 14.05 ms | 6.27 ms |
| Windows · Direct3D 11 | 392 ms | 68 ms | 92.5 MiB | 87.7 MiB | 16.58 / 17.24 ms | 4.12 ms |
| Windows · SDL GPU | 789 ms | 82 ms | 117.8 MiB | 113.7 MiB | 16.53 / 46.23 ms | 6.74 ms |

The tentative first-frame goals of 500 ms on ARM64 and 200 ms on Windows remain open. Renderer selection also changed time spent in Chez initialization across these runs. The comparison measures the combined effect, so it cannot attribute the entire difference to rendering. Storing precompressed boot images directly in the APK cost about 32 KiB. On the A34 the median interval between the OpenGL ES log entry and starting Chez fell from 6 to 2 ms. Launch variability is much larger.

| Workload | A34 p50 / p95 | Windows p50 / p95 | A34 KiB allocated per frame |
| --- | ---: | ---: | ---: |
| Folio scroll | 8.15 / 9.75 ms | 16.62 / 17.08 ms | 276.3 |
| Folio search | 8.26 / 10.15 ms | 16.60 / 16.95 ms | 140.6 |
| Sona open library | 16.69 / 34.71 ms | 16.10 / 17.99 ms | 128.7 |
| Sona dismiss library | 20.05 / 26.91 ms | 16.53 / 17.08 ms | 113.1 |

- **Folio** uses the default renderer. Compared with three earlier A34 runs before the optimizations, search allocations fell from 214.1 to 140.6 KiB per frame (34%) and from 25.0 to 16.9 MiB/s. Search now compares case-folded text without allocating a substring at each position.
- **Sona** uses SDL GPU. Over 90% of measured library frames on the A34 exceeded 12.5 ms. At p95, drawing took 30.6 ms while opening and presentation took 24.4 ms while closing. The median collection count was zero in both phases. Rendering the sheet over paused video remains the main animation issue.
- **Idle Daybreak** went from about 81 loop iterations per second in the three earlier runs to 10.5 on the phone and 9.7 on Windows. The new runs include a synthetic SDL event during a four-second rest. With the default renderer, the loop picked it up in 0.39 ms on Android and 0.19 ms on Windows. The first redraw took 11.53 ms and 1.59 ms from injection, respectively.
- **Power** could not be quantified in 0.30.0. The USB-powered phone's two whole-device charge readings 1.75 seconds apart were equal within each trial. See the [later unplugged trial](#idle-energy-on-battery).

### Reproduce the comparison

Run the Chez suites in a Git checkout with the [build prerequisites](../README.md#installation) for the target. Close competing workloads and keep the display mode fixed. For Android, unlock the phone, enable USB debugging and replace SERIAL with the device ID. The script refuses existing test packages and removes the copies it installs under `org.moi.bench.daybreak`, `org.moi.bench.folio` and `org.moi.bench.sona`.

```powershell
moi test --suite workloads --target arm64-v8a --serial SERIAL --compare-renderers
moi test --suite workloads --target windows --compare-renderers
```

Each command prints a directory under `build/workloads`. Substitute the corresponding paths below. Android reports its refresh period through SurfaceFlinger. Set `--hertz` to the actual desktop refresh rate on Windows.

```powershell
moi test --suite workload-summary --source PHONE_PATH --budget tests/workloads/a34.json --output build/phone.csv
moi test --suite workload-summary --source WINDOWS_PATH --hertz 60 --budget tests/workloads/windows.json --output build/windows.csv
moi test --suite renderer-summary --source PHONE_PATH --workloads
moi test --suite renderer-summary --source WINDOWS_PATH --workloads
```

The [A34](../tests/workloads/a34.json) and [Windows](../tests/workloads/windows.json) limits allow headroom above the measured medians, especially for variable launch and frame timings. The idle limit is five loop iterations per second. The p95 limits for Sona scrolling and swiping are 25 ms on Windows and 16 ms on the A34. The A34 also checks the median of the worst Library opening frames against 25 ms. These limits flag regressions on these machines. Smooth animation at the native display rate requires shorter frames. For other hardware omit `-Budget` first, then set limits from repeated measurements. Each budget entry needs at least three matching runs at the specified refresh rate. Use five or more for comparisons. `moi test` exercises the analysis on synthetic data without installing apps.

### What the scripts measure

The runner builds all variants with `-Release` in a temporary SDK copy. A small recorder replaces the empty production trace hooks there. Formatting and logging follow the measured frames. On Android the runner pulls `frames.log` from the temporary app after the completion marker. This avoids losing frames to logcat's rate limit on fast runs. Timing and allocation figures include the cost of recording samples. The [distribution check](../tests/distribution.ss) rejects recorder symbols in the downloadable mascot binaries.

- Daybreak opens the calendar after 350 ms on a fixed date, dismisses it, idles and captures the settled calendar with reduced motion. The renderer order alternates each pair. Android reinstalls each variant with the same test ID and stops the process before launch. The runner checks for a cold launch and verifies the selected renderer.
- Folio scrolls through 500 in-memory notes in 60 steps and runs ten search edits. This isolates UI and search work from database I/O. Sona waits for a test video to reach paused state before opening the compact library and dismissing it. Only the test package includes the video.
- Sona then scrolls Library and Queue through 432 in-memory tracks with long titles. Each phase advances the viewport 38 logical units and the simulated playhead 1/30 second per step for 60 steps. The test checks the mounted row count and scroll range. Compare `titles-scroll` and `queue-scroll` to measure rendering and row reuse independently of file scanning and decoding.
- The final `swipe` phase sends a 120-unit upward flick over 60 ms as a burst of timestamped SDL touch events in Library. The `SWIPE` entry in `frames.log` records total travel in logical units after 900 ms. With reduced motion enabled only the drag contributes to travel.
- `launch_ms` runs from an on-device marker just before `am start -W` to the first successful SDL present on Android, and from process creation through showing the first rendered window on Windows. `native_ms` begins in native main. `chez_ms` spans Scheme initialization and heap construction. Actual panel scanout is outside the measurement.
- `event_ms` measures the first scripted change of a phase through its frame's completion. The intentional delay before that change is excluded. `wake_ms` and `wake_present_ms` time a queued SDL event through dispatch and presentation. Touch hardware and OS input routing are outside these probes.
- `frame_ms` and `p95_ms` cover active frame work including presentation waits. `slow_pct` counts frames taking over 1.5 refresh periods as a proxy for missed refreshes. Exact compositor drops require a system trace. Layout, semantics, draw and present columns are separate p95 values in microseconds. The raw `frames.log` also includes view times, rebuild counts and gaps. The summary takes nearest-rank percentiles per phase per run, then the median across runs.
- `max_ms` is the median of each run's slowest frame in the phase. It catches repeatable one-frame hitches that can fall above p95. `app_fps` divides frame count by the sum of frame gaps, including time between frames. Short bursts can exceed the display rate as the app queues buffers.
- For Sona, [the Android trace query](../tests/workloads/android-trace.sql) also reports `latch_fps`. It counts intervals between distinct buffers latched by SurfaceFlinger during each phase's present window and divides by the time from first to last latch. Queued buffers can cross phase boundaries. This estimates compositor cadence without assuming every buffer reached the physical screen.
- Android reports peak resident memory and a single idle PSS sample. Windows reports peak and sampled working sets. `kib_frame` and `mib_s` use Chez allocation deltas per frame and over elapsed time. `gc_max_ms` is the maximum cumulative GC time in any one frame of a run. Idle fields apply only to Daybreak. `polls_s` counts loop iterations and `cpu_pct` uses process CPU time over the rest interval.

## Mascot startup and memory checks

Run from the repository root. The following tests measure the mascot demo. For the Daybreak calendar and editor, use the [renderer comparison](renderer.md).

Start a [dedicated emulator](testing.md#android-emulators) and let it finish booting. Use the same device, ABI, Android build and system load for both runs. The example uses the Android 11 `moiarm` profile. Place two successive non-debuggable demo builds signed with the same key in `build/before/` and `build/after/`. Each directory should contain `moi-arm64-v8a.apk`. For example, use the standard ARM64 demos from [0.11.0](https://github.com/moi-meta/moi/releases/tag/v0.11.0) and [0.11.1](https://github.com/moi-meta/moi/releases/tag/v0.11.1).

```powershell
moi test --suite performance --target arm64-v8a --serial emulator-5582 --source build/before --output build/before.json
moi test --suite performance --target arm64-v8a --serial emulator-5582 --source build/after --output build/after.json
moi test --suite compare-performance --baseline build/before.json --candidate build/after.json
```

Start with the earlier build and upgrade in place. Android can reject a downgrade once a non-debuggable APK is installed. Use a fresh test emulator in that case. Use `build` for comparisons between development builds.

The test replaces the demo and restarts its process five times. Each measurement includes any first launch after installation. Android filesystem caches may be warm. Only the dedicated test emulators request debug APK downgrades. For native ARM64 measurements, specify the phone's serial, add `--physical` to each measurement and keep the phone unlocked. Use APKs signed with the same key in increasing version order. The scripts do not uninstall the app, clear logcat or change device settings. Reports omit serial numbers.

| Field | What it measures |
| --- | --- |
| `android_ms` | Android's `am start -W` TotalTime for a cold process launch. Android can finish timing before Scheme starts. |
| `before_chez_ms` | Time to the start of Chez initialization, including Android and SDL startup and reading assets. The comparison derives this for each launch by subtracting `heap_ms` from `to_heap_ms`. |
| `heap_ms` | Time from starting Chez with both boot assets in memory to the heap-ready log entry. |
| `to_heap_ms` | Time from a device log marker just before launch to the heap-ready entry. |
| `first_frame_ms` | Time from the launch marker until SDL first returns success from presenting a frame. Versions through 0.1.1 leave this empty. |
| `pss_kib` | Proportional set size for the whole process from Android's memory report, sampled one second after detecting the first frame or the older GC diagnostic. |

The comparison checks the profile, ABI, Android version and page size. Use at least five launches per build. It flags an APK size increase over 5%, a median time increase over both 25% and 100 ms, or a median memory increase over both 10% and 2 MiB. These thresholds are intended to flag substantial regressions for investigation. Repeat a failed run with the machine idle before attributing it to a change. Compare first-frame times only when both releases have that marker.

The ARM64 APK runs natively on ARM64 phones. An x86-64 emulator with ARM translation is useful for compatibility testing. Its memory and launch costs include the translator.

The hosted workflow runs `moi test --suite performance-regression` with synthetic reports to check the thresholds, missing frame markers and invalid timestamps. Real device measurements run separately. Keep the samples and APK hashes for each release so that later builds can be compared on the same hardware.

## Petite boot experiment for 0.1.3

The Android 11 x86-64 emulator ran six cold launches per configuration, once in each possible ordering of the three configurations. Each launch followed an in-place installation. The debug APKs used the same application boot file and native libraries. Only the compression of the stripped `petite.boot` changed.

| Chez compression | Boot file bytes | Bytes inside APK | Median heap setup | Median first frame | Median process PSS |
| --- | ---: | ---: | ---: | ---: | ---: |
| gzip | 1,687,220 | 1,648,851 | 280.5 ms | 1,002 ms | 46.2 MiB |
| LZ4 | 1,908,616 | 1,580,259 | 210.5 ms | 984.5 ms | 46.4 MiB |
| None | 6,985,612 | 1,864,170 | 241 ms | 970.5 ms | 46.1 MiB |

To reproduce the variants, change only the parameters around `strip-fasl-file` in a temporary copy of [the compiler script](../tools/compile.ss). Use maximum compression with `compress-format` set to `'gzip` or `'lz4`, or set `fasl-compressed` to `#f`. Keep the APK packager's compression settings unchanged. The APK and the boot file have separate compression layers.

The launch ranges overlapped. A follow-up on native ARM64 did not reproduce the LZ4 advantage. Uncompressed Petite required a much larger input buffer. Version 0.1.3 therefore keeps gzip and the existing Scheme initialization semantics.
