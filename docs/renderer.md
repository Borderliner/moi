# SDL GPU evaluation

The SDL GPU renderer is opt-in. Set `"renderer": "gpu"` in `moi.json` or use `moi run Counter -Target windows -Renderer gpu`. The usual driver selection remains the default. GPU adds a shader path for [image filters](canvas.md#image-filters), but the measurements below do not show consistent frame-time improvements that justify the startup and memory costs.

## Reproduce

Run from the repository root in PowerShell 7.4 or newer with the [build prerequisites](../README.md#installation). Use an unlocked test device. Replace SERIAL with the device ID from `moi doctor`. The test installs and removes only `org.moi.bench.render` and refuses to replace an existing copy.

```powershell
pwsh -File tests/renderer-profile.ps1 -Target windows
pwsh -File tests/renderer-profile.ps1 -Target arm64-v8a -Serial SERIAL
pwsh -File tests/renderer-summary.ps1 -Directory PATH_PRINTED_BY_RUN
```

For an x86-64 emulator substitute `-Target x86_64`. Each run writes a CSV, logs and paired PNGs under `build/renderer`. The summary computes medians and, on Windows, compares pixels. Inspect `SNAP` in the logs for equal safe areas before comparing captures. Each run uses the Daybreak model, assets and view with a fixed date and automated transitions. It exercises opening and closing the calendar and the editor for “Evening run”. Only the final screenshots suppress motion and wait for keyboard insets to settle.

## Measurements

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

`tests/renderers.ps1 -RequireGPU` checks the actual driver, samples pixels on each frame and tests a missing driver using SDL's dummy video driver. A test-only smoke argument exercises the device-loss handler by destroying the renderer and switching to software in the middle of rendering. This simulates the event. It does not physically disconnect a GPU. Both Direct3D 12 and Vulkan on Windows passed the shader checks, as did Android Vulkan on the emulator. Physical driver loss was not tested.
