# SDL GPU evaluation

The SDL GPU renderer is opt-in. Set `"renderer": "gpu"` in `moi.json` or use `moi run Counter --target windows --renderer gpu`. The usual driver selection remains the default. GPU adds [image filters](canvas.md#image-filters), project shaders, glass and soft shadows, but the measurements below do not show consistent frame-time improvements that justify the startup and memory costs.

For current release measurements, use the [release workload runner](performance.md#release-workloads). The older script below also exercises the editor and captures stills for visual checks.

## Reproduce

Run from the repository root with the [build prerequisites](../README.md#installation). Use `.\moi.cmd` for the checkout on Windows. The desktop run uses the Windows host. The Android run requires the Android toolchain. Use an unlocked test device. Replace SERIAL with the device ID from `moi doctor`. The test installs and removes only a disposable `org.moi.renderer` test package and refuses to replace an existing copy.

```powershell
moi test --suite renderer-profile --target windows
moi test --suite renderer-profile --target arm64-v8a --serial SERIAL
moi test --suite renderer-summary --source PATH_PRINTED_BY_RUN
```

For an x86-64 emulator substitute `--target x86_64`. Each run writes a CSV, logs and paired PNGs under `build/renderer`. The summary computes medians and, on Windows, compares pixels. Inspect `SNAP` in the logs for equal safe areas before comparing captures. Each run uses the Daybreak model, assets and view with a fixed date and automated transitions. It exercises opening and closing the calendar and the editor for “Evening run”. Only the final screenshots suppress motion and wait for keyboard insets to settle.

## Measurements

### 0.30.0

The [Galaxy A34 and Windows comparison](performance.md#0300-results) uses release builds. Across five pairs of Daybreak calendar stills, the mean absolute RGB error on a 0–255 scale was 0.0056 on the A34 (1080 × 2340) and 0.0000 on Windows (450 × 800). The earlier renderer script also captured three pairs of A34 editor stills with mean error 0.0197. In each comparison the percentage of pixels differing by more than eight levels rounded to 0.000%. Only the release runner supplied the performance figures.

### 0.18.0

The [Windows runs](render-018-windows.csv) and [Android emulator runs](render-018-emulator.csv) use the Daybreak planner with the new action shadow. Each transition reports the median and 95th percentile in milliseconds. These runs measure the app as a whole. The separate [graphics tests](testing.md) verify blur boundaries, shadow falloff and shader behavior.

| Host and renderer | First frame (ms) | Peak (MiB) | Calendar open | Calendar close | Editor open | Editor close |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Windows D3D11 | 616 | 99.1 | 16.7 / 47.7 | 16.7 / 17.1 | 16.7 / 17.6 | 16.7 / 17.2 |
| Windows GPU D3D12 | 748 | 117.2 | 16.7 / 46.2 | 16.7 / 17.2 | 16.7 / 17.5 | 16.7 / 17.2 |
| Android GLES 2 | 1466 | 194.6 | 28.7 / 84.1 | 24.1 / 32.2 | 32.3 / 58.1 | 27.5 / 49.4 |
| Android GPU Vulkan | 1449 | 201.2 | 31.7 / 121.1 | 24.5 / 36.8 | 31.8 / 94.3 | 31.3 / 62.2 |

All five pairs of calendar and editor stills had matching safe areas. Mean absolute RGB differences on a 0–255 scale were 0.0000 on Windows (376 × 648), 0.0006 for the Android calendar and 0.0175 for the Android editor (720 × 1280). The emulator used SwiftShader. These timings do not predict phone performance. Other work on the host can affect individual launches.

### Method and earlier baseline

Five fresh processes per backend, alternating the launch order. Startup measures entry into native main through the first successful present. It excludes process creation and the Android activity launch. Peak memory is the process high-water mark through the measured transitions, before readback (Windows peak working set and Android maximum resident set). It excludes dedicated GPU memory. Each cell below gives the median of the five per-run observations. Frame intervals come from completed calls to present, including the first frame of each transition. They do not measure display scanout.

| Host and renderer | First frame (ms) | Peak (MiB) | Calendar open | Calendar close | Editor open | Editor close |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Windows D3D11 | 536 | 102.6 | 16.7 / 58.2 | 16.7 / 17.0 | 16.7 / 17.5 | 16.7 / 17.2 |
| Windows GPU D3D12 | 781 | 123.8 | 16.7 / 59.6 | 16.7 / 17.1 | 16.7 / 18.4 | 16.6 / 17.1 |
| Android GLES 2 | 1718 | 190.8 | 38.1 / 156.6 | 29.2 / 40.2 | 42.5 / 133.1 | 37.8 / 61.9 |
| Android GPU Vulkan | 1791 | 201.4 | 37.2 / 195.3 | 32.5 / 37.9 | 46.0 / 179.0 | 35.7 / 61.9 |

The four transition columns give median / 95th percentile in milliseconds. Short animation phases have few samples, so slow frames can move the 95th percentile substantially. [Windows samples](render-windows.csv) use a Quadro P3200 at 125% scale. [Android samples](render-emulator.csv) use a 720 × 1280 Android 15 x86-64 emulator with 16 KiB pages and SwiftShader. These emulator results cannot predict phone performance. A physical ARM64 comparison remains outstanding.

The Windows calendar and editor stills matched to four decimal places in mean absolute RGB error. The Android stills differed by at most 0.0006 levels in mean absolute RGB error on a 0–255 scale. An earlier run captured unequal insets during keyboard dismissal. The final harness separates screenshot capture from timings and waits for the keyboard.

## Recovery

`moi test --suite renderers --require-gpu` checks the actual driver, samples pixels on each frame and tests a missing driver using SDL's dummy video driver. A test-only smoke argument exercises the device-loss handler by destroying the renderer and switching to software in the middle of rendering. This simulates the event. It does not physically disconnect a GPU. Both Direct3D 12 and Vulkan on Windows passed the shader checks, as did Android Vulkan on the emulator. Physical driver loss was not tested.

## Dense text probe

Run `moi test --suite dense-text --target windows` or `moi test --suite dense-text --target x86_64 --serial emulator-5554` on a disposable Android emulator. This development probe uses generated numeric data, a sidebar and mixed Persian and emoji text. It draws seven columns of an eleven-column source, eighteen rows at a time. It exercises the renderer independently of data loading, accessibility publication and application layout. The samples measure intervals between successful presents, including display pacing.

Phases 0 through 3 are one cold table draw, 20 repeated draws of the same view, 120 single-row scroll steps and 20 draws with rotating 512 × 512 images. Each PHASE line reports index, sample count, median, p95 and maximum milliseconds. Each CACHE line reports phase, uploads, label hits and misses, measurement hits and misses, evictions for entry and pixel limits, and nanoseconds spent rasterizing labels including font lookup. The final line reports peak resident texture pixels and scale. The BENCH line reports backend, first-present milliseconds and peak process memory. Compare matching targets and scales. The test-only counters and timer are excluded from shipped apps.

### Dense table observations

On 17 December 2026 the development probe compared 128 linear slots with 512 hash-indexed slots and a recency list. Both used the same 2,097,152-pixel limit and 128 measurement entries. These single runs diagnose cache behavior. They include presentation and system scheduling, and are not release performance targets.

| Target | Scrolling median before / after (ms) | Scrolling p95 before / after (ms) | Repeated-view uploads before / after |
| --- | ---: | ---: | ---: |
| Windows x64, Xeon E-2176M, D3D11, 125% | 60.94 / 16.70 | 87.28 / 17.10 | 2,940 / 0 |
| Android 15 x86_64 emulator, SwiftShader GLES2, 200% | 92.56 / 18.19 | 127.67 / 25.31 | 2,940 / 0 |

Both targets went from 17,640 to 840 scrolling uploads, seven new strings per row. The mixed phase needed 20 image uploads with zero label misses. Slot pressure alone explained the baseline misses in this workload. Separate pools would strand capacity, so the shared budget remains. Whole strings retain platform shaping and color emoji. The peak reached 2,096,728 pixels on Windows and 2,095,664 on Android with rotating images. The larger metadata array costs additional memory per renderer.
