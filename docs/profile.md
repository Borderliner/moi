# Profiling

Capture a project for five seconds by default. Choose a longer window to interact with the app.

```sh
moi profile Counter --target windows --seconds 10 --output counter.json
moi profile Counter --serial DEVICE_ID
moi profile Counter --target x86_64 --serial EMULATOR_ID
```

With a path, moi runs the same development host as `moi dev`. It starts the app, records for 1 to 3600 seconds after the host reports ready, collects the profile and stops the session. Use the same Android test app ID and data precautions as [live development](development.md). Without a path, `moi profile --target windows` takes a snapshot from an existing Windows development session without stopping or resetting it. The default target is ARM64 Android.

By default traces go under `build/profiles/` in the SDK checkout. `--output` selects a JSON file relative to your working directory. Reusing an output path replaces that file. Keep traces for the same project, workload, target and renderer when comparing changes. The compiler, development service and measurement hooks add overhead. For release comparisons use [isolated renderer runs](renderer.md) and actual release builds.

## Understanding the trace

The console reports nearest-rank percentiles. Schema 1 stores a `columns` array and a `samples` array of numeric rows. The last 360 completed frames are kept in chronological order. `frames` counts all frames since startup. No application values, labels or user events are included. Profiling never requests an extra redraw.

| Field | Meaning |
| --- | --- |
| `heap_ready_us`, `first_frame_us` | Time from native main to initialization of the Chez heap and to the first completed presentation. Excludes process creation and Android activity startup. |
| `process_peak_kib` | Peak working set on Windows or maximum resident set on Android. Zero means unavailable. Dedicated GPU memory is excluded. |
| `chez_bytes`, `chez_peak_bytes` | Current and peak memory reported by Chez. These overlap process memory. |
| `gc_count`, `gc_us` | Cumulative collection count and elapsed collection time reported by Chez. |
| `at_us`, `frame_us` | Presentation timestamp since native entry, and active loop time from dispatch through presentation including waits within present. |
| `interval_us` | Time between presentations including idle gaps. The first interval is zero and excluded from the summary. |
| `update_us` | Time in application update callbacks since the previous presentation. Includes updates that returned the same model. Effect execution is separate. Older schema 1 files may omit this column. |
| `view_us`, `layout_us` | Evaluation of the root description and reconciliation including memoized children. Zero is expected on paint-only frames. |
| `semantics_us` | Accessibility publication checks and keyboard synchronization. |
| `draw_us`, `present_us` | UI or canvas draw submission and renderer presentation. These measure CPU elapsed time. GPU execution and scanout are outside the measurement. |
| `views`, `components` | Root view and memoized or lazy child builds in this iteration. For per-component totals run `moi inspect` during live development. |
| Row `gc_count`, `gc_us` | Collections and aggregate GC pause time since the preceding sample. A long interval can contain multiple pauses. The initial interval includes development initialization after loading the tracer. |

An idle screen can contain a single frame. A long interval on such a screen is expected. Check `frame_us` and the phase columns to separate work from inactivity. Avoid comparing emulator results to native phone timings.

## Comparing builds

The [changing label test](../tests/profile.ss) updates a number 40 times, keeps a memoized title unchanged and requests a collection. Run the same command against each revision on an otherwise idle machine. Use separate directories, for example `before` and `after`.

```powershell
foreach ($n in 1..3) {
    .\moi.cmd profile tests/profile.ss --target windows --seconds 3 --output "after/text-$n.json"
}
moi test --suite profile-compare --baseline before --candidate after --pattern 'text-*.json' --metric draw_us
```

The comparison takes the median of at least three runs per side. By default it checks each run’s 95th percentile and fails above 1.25 times the baseline. Change `--percentile` or `--max-ratio` to set a different test budget. `--metric first_frame_us` and `--metric process_peak_kib` compare the whole-run readings directly. The script assumes comparable workloads. Use a single case per pattern.

### Windows measurements for 0.20.0

A new text string used to initialize the Windows text and bitmap factories again. Reusing these objects on the drawing thread retains the same layouts, grayscale masks and tinting. All three software-rendered theme captures matched byte for byte before and after the change.

| Workload | Metric | Before | After |
| --- | --- | ---: | ---: |
| Changing label | Median draw | 5.359 ms | 0.685 ms |
| Changing label | 95th percentile draw | 7.214 ms | 1.102 ms |
| Daybreak | First draw | 138.9 ms | 48.9 ms |
| Daybreak | First frame | 618.8 ms | 482.0 ms |
| Daybreak | Peak working set | 99.2 MiB | 98.6 MiB |

[All twelve runs](profile-windows.csv) used three-second captures in fresh, hidden Windows development processes with the default renderer. Daybreak used an isolated data directory. Each cell reports the median of three runs. Both builds used the development host from `2d86a89` to isolate the text change. The small memory difference is inconclusive. Use a release build for user-facing startup measurements.
