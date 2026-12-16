# Platform hosts

For app development, start with `moi new Counter` and edit `Counter/main.moi`. Run `moi run Counter --target windows` on Windows, `--target linux` on Linux or `--target macos` on a Mac. For an Android APK use `moi build Counter --target arm64-v8a`. The [project settings](../docs/projects.md) control the app name, identifier, icons and version.

An app supplies Scheme modules, assets and a project manifest. Run `moi build` from the app or pass the project directory. The SDK selects one host and builds it with the shared [runtime](../native/), the imported services and any locked packages. App authors do not need a Gradle, Visual Studio, Xcode or CMake project.

| Host | What lives here |
| --- | --- |
| [Android](android/) | Gradle packaging, application and service manifests, resources, SDL activity, Java services, JNI adapters and the NDK build of the Chez kernel |
| [Windows](windows/) | Win32 integration, resources, DirectWrite, accessibility and system services |
| [Linux](linux/) | Desktop integration, text, accessibility and networking |
| [macOS](macos/) | Cocoa integration, text, accessibility and networking |

## How a build fits together

[Shared CMake](../native/CMakeLists.txt) selects the target’s `host.cmake`. Each host defines the Chez kernel and the SDL application target. Files in its `native/` directory implement the common contracts. The [module list](../native/modules/build.cmake) adds optional backends only when requested. A native package includes the [public headers](../native/include/) and supplies its own sources.

On Android the CLI prepares the compiled program, metadata, generated manifest and assets under the SDK’s `build/` directory. [Gradle](android/app/build.gradle) packages them with SDL and the native shared library for the chosen ABI. The Android SDK, NDK and Java tools are installed separately by `moi setup`. Configure your app through its [manifest and distribution settings](../docs/distribution.md). Editing the SDK host affects every app built with that checkout.

## Upgrading a source checkout

The Android Gradle project moved from `android/` to `platforms/android/` in 0.51.0. Update custom scripts or IDE projects that open it directly. The CLI accepts the same build commands. Old intermediates are never used by the new host. Preview both sets of generated build directories with `moi clean --dry-run` before cleaning. Keep machine-specific paths and keys out of Git.
