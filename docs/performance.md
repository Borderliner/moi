# Android startup and memory checks

Use PowerShell 7 on Windows from the repository root. These tests measure the mascot demo. For the Daybreak calendar and editor, use the [renderer comparison](renderer.md).

Start a [dedicated emulator](testing.md#android-emulators) and let it finish booting. Use the same device, ABI, Android build and system load for both runs. The example uses the Android 11 `moiarm` profile. Place two successive non-debuggable demo builds signed with the same key in `build/before/` and `build/after/`. Each directory should contain `moi-arm64-v8a.apk`. For example, use the standard ARM64 demos from [0.11.0](https://github.com/Borderliner/moi/releases/tag/v0.11.0) and [0.11.1](https://github.com/Borderliner/moi/releases/tag/v0.11.1).

```powershell
$device = @{ Serial = 'emulator-5582'; Abi = 'arm64-v8a' }
./tests/performance.ps1 @device -ApkDir build/before -OutFile build/before.json
./tests/performance.ps1 @device -ApkDir build/after -OutFile build/after.json
./tests/compare-performance.ps1 -Baseline build/before.json -Candidate build/after.json
```

Start with the earlier build and upgrade in place. Android can reject a downgrade once a non-debuggable APK is installed. Use a fresh test emulator in that case. Use `build` for comparisons between development builds.

The test replaces the demo and restarts its process five times. Each measurement includes any first launch after installation. Android filesystem caches may be warm. Only the dedicated test emulators request debug APK downgrades. For native ARM64 measurements, specify the phone's serial, add `-Physical` to each measurement and keep the phone unlocked. Use APKs signed with the same key in increasing version order. The scripts do not uninstall the app, clear logcat or change device settings. Reports omit serial numbers.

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

The hosted workflow runs `tests/performance-regression.ps1` with synthetic reports to check the thresholds, missing frame markers and invalid timestamps. Real device measurements run separately. Keep the samples and APK hashes for each release so that later builds can be compared on the same hardware.

## Petite boot experiment for 0.1.3

The Android 11 x86-64 emulator ran six cold launches per configuration, once in each possible ordering of the three configurations. Each launch followed an in-place installation. The debug APKs used the same application boot file and native libraries. Only the compression of the stripped `petite.boot` changed.

| Chez compression | Boot file bytes | Bytes inside APK | Median heap setup | Median first frame | Median process PSS |
| --- | ---: | ---: | ---: | ---: | ---: |
| gzip | 1,687,220 | 1,648,851 | 280.5 ms | 1,002 ms | 46.2 MiB |
| LZ4 | 1,908,616 | 1,580,259 | 210.5 ms | 984.5 ms | 46.4 MiB |
| None | 6,985,612 | 1,864,170 | 241 ms | 970.5 ms | 46.1 MiB |

To reproduce the variants, change only the parameters around `strip-fasl-file` in a temporary copy of [the compiler script](../tools/compile.ss). Use maximum compression with `compress-format` set to `'gzip` or `'lz4`, or set `fasl-compressed` to `#f`. Keep the APK packager's compression settings unchanged. The APK and the boot file have separate compression layers.

The launch ranges overlapped. A follow-up on native ARM64 did not reproduce the LZ4 advantage. Uncompressed Petite required a much larger input buffer. Version 0.1.3 therefore keeps gzip and the existing Scheme initialization semantics.
