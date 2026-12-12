# Android startup and memory checks

Use PowerShell 7 from the repository root. Start a dedicated moi emulator and let it finish booting. Use the same device, ABI, Android build and system load for both runs. The example uses the Android 11 `moiarm` profile and compares the 0.1.2 release with the new distribution build.

```powershell
pwsh -NoProfile -File tools/package-demo.ps1
$device = @{ Serial = 'emulator-5582'; Abi = 'arm64-v8a' }
./tests/performance.ps1 @device -ApkDir dist/v0.1.2 -OutFile build/before.json
./tests/performance.ps1 @device -ApkDir build/distribution -OutFile build/after.json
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
