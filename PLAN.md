# moi · Chez Scheme and SDL3 on Android

**First milestone** — An ARM64 Android APK displays `Hello from Chez Scheme!` through SDL3. Change only the greeting in Scheme, rebuild, and verify that the new text appears. That second run proves the packaged Scheme code controls the screen.

## Implementation status

The first milestone passed on Android 11 emulators on 12 December 2026. The ARM64 APK ran with ARM translation. The x86-64 build ran directly on the emulator. Both survived repeated cold starts and pause/resume tests. [Build instructions and results](README.md) include a Windows version and the starter generator.

The maintainer confirmed the demo, vibration and sensors on a physical phone. The [stability report](docs/stability.md) covers cold starts, memory, process death, real permission dialogs and 16 KiB emulator tests. Physical 16 KiB hardware and a hosted CI run remain unverified.

## Initial validation

[Chez lists Android AArch64 support](https://github.com/cisco/ChezScheme#readme). The prototype boots a matching runtime and compiled Scheme application, allocates memory and calls C inside the APK.

### 0 · Establish the build environment

- [x] Use Windows x64, Visual Studio 2022 and the Android NDK. The Windows Chez bootstrap and its Zuo tool successfully generated both target compilers.
- [x] Pin the Chez revision, SDL3 Android archive, JDK, Gradle wrapper, Android Gradle plugin, SDK, NDK and CMake in the build configuration. Choose a minimum Android API compatible with the dependencies and use it in both native builds.
- [x] Add a preflight check for Visual Studio and SDK components. Verify the Android ABI and page size in the emulator tests. Both test images ran Android 11 with 4 KB pages.

### 1 · Build two independently testable pieces

| Work | Deliverable | How to verify |
| --- | --- | --- |
| Android shell | Start from the [SDL3 Android template](https://wiki.libsdl.org/SDL3/README-android) with its AAR, Prefab, Gradle and CMake. Subclass `SDLActivity`. Create a window and renderer in C. | Install the APK, draw a solid color, background and resume, then close and reopen. |
| Chez runtime | Build host Chez. Generate target boot files and a cross-compiler from the same revision. Cross-compile the position-independent kernel and dependencies using [NDK Clang](https://developer.android.com/ndk/guides/other_build_systems). | Check the target architecture, link the kernel into a test shared library, and verify that no host libraries leaked into it. |

Use the [Chez cross-compilation instructions](https://github.com/cisco/ChezScheme/blob/main/BUILDING). Try `tarm64le` for the Chez machine type and `aarch64-linux-android<API>` for Clang. Check the [configure script](https://github.com/cisco/ChezScheme/blob/main/configure) for Android settings inferred from the host. Record the working flags, generated headers and artifact paths. Use the generated `xpatch` on the host to build an [application boot file](https://cisco.github.io/ChezScheme/csug/use.html) that sets `scheme-start`.

### 2 · Boot Chez inside the APK

- [x] Link the kernel into the SDL app's native library. Package matching `petite.boot` and `app.boot` as assets. Start with a precompiled app that needs no compiler on the device.
- [x] On SDL's main thread, initialize Chez and register both assets with `Sregister_boot_file_bytes`. Keep the buffers alive through `Sbuild_heap`. Register the C logging function in the heap initialization hook so Scheme can resolve it during startup. Invoke `Sscheme_start` through [Chez's embedding API](https://cisco.github.io/ChezScheme/csug/foreign.html).
- [x] Have Scheme compute a value, log it through the C function, force garbage collection and repeat. Log startup stages so asset, linking and heap failures are distinguishable.

**Pass when** three cold launches produce the expected values before and after collection. If this fails, isolate the boot files, ABI and executable-memory handling in the small test app. Check the kernel build flag `WRITE_XOR_EXECUTE_CODE` and [Android page-size compatibility](https://developer.android.com/guide/practices/page-sizes) before expanding the bindings.

### 3 · Put Scheme in control of the screen

- [x] Expose event polling, clear, text and present through a small C interface. Use scaled [SDL debug text](https://wiki.libsdl.org/SDL3/SDL_RenderDebugText) for the ASCII greeting. Keep the event loop, message and drawing decisions in Scheme.
- [x] Handle urgent lifecycle events in native callbacks. Suspend drawing in the background, recover on resume and handle renderer resets. Keep Scheme execution on the SDL main thread.
- [x] Provide one documented command that builds the debug APK from a clean checkout after setup. Run the greeting-change test above, then background and resume five times. Save the APK, device details, startup log and screenshots for both greetings.

## Follow-up work

1. **Touch and haptics.** Count taps in Scheme. Each tap increments once and requests one [Android haptic effect](https://developer.android.com/develop/ui/views/haptics/haptic-feedback) through a C function, [JNI](https://wiki.libsdl.org/SDL3/SDL_GetAndroidJNIEnv) and a Java method. Keep counting when haptics are disabled or unavailable.
2. **Device services.** Try [SDL battery information](https://wiki.libsdl.org/SDL3/SDL_GetPowerInfo) and an accelerometer example. Show an unavailable state if a reading is missing. For the first feature needing [runtime permission](https://wiki.libsdl.org/SDL3/SDL_RequestAndroidPermission), queue results back to the Scheme loop. Test grant, denial and closing the app mid-request.
3. **Reusable libraries.** Extract shared procedures from the greeting and sensor examples. Run the same greeting on one desktop platform with a substitute for Android haptics. Use those examples to decide the public API before adding a project generator, more device integrations or a widget toolkit.

## Source layout

| Directory | Responsibility |
| --- | --- |
| `tools/` | Check prerequisites, build Chez, compile Scheme and stage assets |
| `android/` | Gradle project, manifest, SDL activity subclass and Java services |
| `native/` | CMake, Chez startup, SDL wrappers and Android-only JNI adapter |
| `scheme/` | Portable event loop and Scheme interfaces to native functions |
| `examples/` | Greeting, tap counter and sensor applications |
| `tests/` | Scheme tests, device smoke checks and expected log output |
