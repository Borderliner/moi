# Write and publish a moi package

To use a package in an app, follow [installing a published package](libraries.md#install-a-published-package). To publish one, start from the smallest template that fits. Compare [moi-channels](https://github.com/moi-meta/moi-channels) for Scheme code, [moi-forms](https://github.com/moi-meta/moi-forms) for reusable form state and [moi-sound](https://github.com/moi-meta/moi-sound) for a native plugin. Each has an independent repository, manifest, version and release archive.

Packages are source distributions. Choose a lowercase namespace made of letters, digits and hyphens, beginning with a letter. Keep it independent of the consuming application's name. Start with one of these commands.

```sh
moi new measurements --kind scheme
moi new status-badge --kind ui
moi new host-info --kind native
```

Each directory has `moi-package.json`, `src/<name>.sls`, `README.md` and a placeholder `LICENSE`. The native template also provides `native/plugin.c`. The Scheme template exports `(greeting name)`, the UI template exports `(greeting key name)` and the native example exports `(platform-name)`. The UI caller owns state and passes stable keys. Pass event data to controls so each application can choose how to handle actions.

All three templates include a [package-specific `AGENTS.md`](../tools/templates/package-agents.md) for coding assistants. It covers Scheme library conventions, public exports, target support and testing a consumer. Run `moi docs package-agents` to view the same guidance for an existing package. Customize the file in your repository. It stays outside the published ZIP.

## Native interface

Read [moi_plugin.h](../native/include/moi_plugin.h) and the [manifest reference](libraries.md). Use ABI 2 for new providers, set your minimum and exclusive upper SDK bounds, then list each tested target. Put portable C11 sources in `native/`, Mac files in `native/macos/`, Linux files in `native/linux/`, Windows files in `native/windows/` and Android files in `native/android/`. Use different file names across the selected set. Declare any headers or shared libraries in [archive maps](libraries.md#pinned-native-archives).

### Platform sources

Starting in 0.36.0, a native target can list extra `sources` relative to
`native/` and link specific SDK `systemLibraries`. Set the minimum SDK
version accordingly. This example shows the `targets` object for `host-info`.

```json
{
  "macos-arm64": {
    "sources": ["macos/platform.m"]
  },
  "macos-x64": {
    "sources": ["macos/platform.m"]
  },
  "linux-x64": {
    "systemLibraries": ["m"]
  },
  "windows-x64": {
    "sources": ["windows/platform.cpp"],
    "systemLibraries": ["winmm"]
  },
  "android-arm64-v8a": {
    "sources": ["android/java/demo/plugin/Bridge.java", "android/res/raw/host_info_message.txt"],
    "systemLibraries": ["log"]
  }
}
```

For [macOS](macos.md), set the SDK minimum to 0.41.0 or later. Each CPU has a separate manifest key. Test each one you advertise on a native Mac. Both use C11 and accept explicitly declared Objective-C `.m` files compiled with ARC. Cocoa is already linked. The system library list accepts `m`, `z`, `iconv` and `pthread`. From SDK 0.54.0 a Mac target can request `AVFoundation`, `CoreMedia` and `ImageIO` in a `frameworks` array. Use `archives` to pin ZIP or tar.gz members including notices and thin Mach-O libraries. Map the regular library file to `runtime/libNAME.dylib`. The SDK checks the CPU and library type, then signs each copy in `Contents/Frameworks` before signing the app. In development the libraries live under `lib/` next to the executable. Load them at runtime using the executable location. Mac targets do not accept `links` or `exports`.

Declare each supported ABI separately. Portable and platform `.c` and `.h`
files are still selected automatically. Windows also accepts declared
`.cpp` and `.hpp` files, with C++17 and C linkage for the descriptor
and entry points shared with C. An ABI 2 Android target with Java sources
and an initializer or [view provider](native-views.md) can omit C code
when it exports no C provider table. The SDK supplies an empty descriptor.
Match the Java package to the path under `android/java/` and put its
`package` declaration on its own line. Refer to app resources through
`org.moi.scheme.R`. Use the package name with hyphens changed to underscores
and a trailing underscore for resource names. Supported folders include
`raw` (txt, json, bin, wav), `drawable` (xml, png, webp), `layout` and
`xml` (XML files). Resource qualifiers and values files are outside this format.

The [target validator](../tools/cli/plugins.ss) lists the accepted
system libraries. Each input must exist, match its platform and be declared
by at least one target. Only inputs for the selected target of an imported
plugin reach the app. Duplicate Java paths and conflicting resources fail
before compilation. The SDK owns CMake and Gradle. Packages cannot add
build scripts, compiler flags or arbitrary linker arguments. Review code
and permissions before importing a package. Plugins run with the app's privileges.

### Android dependencies and startup

The optional ABI 2 [Android manifest block](libraries.md#android-plugin-fields) applies to declared Android targets of selected plugins. Packaging an app still uses the SDK’s Gradle project. Depend on an AAR for library-owned activities, services, receivers, resources, consumer shrinker rules and ABI-filtered JNI libraries. Review the merged manifest and the SDK’s licensing obligations. Android releases enable [R8 and resource shrinking](distribution.md#shrinking-and-crash-reports) by default. Review `keepClasses` and `optionalClasses` in the Android block for vendor-specific exceptions. The project does not accept raw XML overlays, package-supplied scripts, Gradle plugins or standalone ProGuard directives.

An optional fully qualified `initializer` implements `public static void initialize(android.app.Application app)`. The SDK generates one Application subclass and calls each distinct initializer on the Android main thread in package-name order. Do not retain an activity, start blocking work or create views there. Initializers and AAR components run with the app’s privileges. Reserve this hook for process setup.

### Plugin descriptor

The SDK adds [`native/include/`](../native/include/) to the compiler search path. Include `moi_plugin.h` by name. The runtime owns plugin discovery and dispatch through its private plugin manager. Packages supply callbacks through the descriptor below.

Export one descriptor for your namespace. For `host-info` it looks like this.

```c
#include "moi_plugin.h"

static void start(SDL_Window *window) {
    (void)window;
    moi_plugin_bind("host_info_platform_name", (void *)SDL_GetPlatform);
}
const MoiPluginV2 moi_host_info_plugin = { .init = start };
```

In `src/host-info.sls`, use `(define platform-name (foreign-procedure "host_info_platform_name" () string))`. Match the exact C ABI and prefix foreign names. Bind during initialization. Access these symbols only in a native app, or provide a test double for host-only tests.

| Optional callback | Contract |
| --- | --- |
| `init(window)` | Runs on the SDL thread before the Scheme app starts. Register functions and initialize resources. |
| `active(foreground)` | Suspend or resume work with the app. |
| `event(event)` | Return true to consume an SDL event. Let unhandled input reach the framework. |
| `redraw()` | Optional polling callback. Installing one keeps a 12 ms maximum sleep for compatibility. Prefer the wake API below. |
| `draw(renderer)` | Render before presentation. Restore renderer state and keep the renderer borrowed. |
| `reset()` | Discard dependent textures and caches. Recreate them when next used. |
| `close()` | Stop workers and release resources in reverse plugin order. |
| `playback` | ABI 1 only, for a declared playback provider. See [the media migration](libraries.md#migrating-media-projects). |

Keep callbacks short. Do not retain SDL events or renderers, call into Chez from unmanaged threads, or assume a full restart on a Scheme hot reload. Rebuild the dev host after changing a native import or its sources. Permissions declared in a package still require normal platform consent when applicable.

### Versioned providers

Use native ABI 2 and a minimum SDK of 0.46.0. Export `const MoiPluginV2 moi_<namespace>_plugin` with the same optional lifecycle callbacks as ABI 1. Add a `provides` object to the native manifest, for example `"provides": {"example.clock": 1}`. Keys are dotted lowercase names, each part starting with a letter and containing letters, digits or hyphens. The positive integer revision describes the table layout. It is independent of the package version and plugin ABI.

```c
typedef struct { Uint64 (*ticks)(void); } Clock;
static const Clock clock_functions = { SDL_GetTicks };
static const MoiProvider tables[] = {
    MOI_PROVIDER("example.clock", 1, clock_functions)
};
const MoiPluginV2 moi_clock_plugin = {
    .providers = tables, .provider_count = SDL_arraysize(tables)
};
```

A consumer can declare `"needs": {"example.clock": 1}` in its native manifest or just one target. Import both packages. A missing required revision or two providers of the same name and revision fail the build. Omit `needs` for optional services. Supply the same shared C layout in both packages.

```c
const Clock *clock = moi_provider_find("example.clock", 1, sizeof(Clock));
if (clock) SDL_Log("Ticks %llu", (unsigned long long)clock->ticks());
```

The manager checks table names, count, revision and nonempty storage before starting Chez. Lookup returns NULL for a missing revision or a table smaller than requested. Tables are immutable, available before the first init callback and valid through shutdown. A provider must document when its functions can run. Avoid relying on initialization order. Use a new revision for incompatible layouts. No package can supply compiler flags or build scripts. See the [independent producer and consumer](../tests/services/contracts/) and run `moi test --suite providers`.

### Playback providers

For a decoder, require `moi-playback` 0.1.0, import `(moi-playback)` and
include [moi_playback.h](../native/include/moi_playback.h). Declare
`"provides": {"moi.playback": 1}` and `"needs": {"moi.playback.host": 1}` in
`native`. Export a static `MoiPlaybackV1` through `MOI_PROVIDER` and look up
`moi.playback.host` with `sizeof(MoiPlaybackHostV1)`. See [moi-mpv](https://github.com/moi-meta/moi-mpv/blob/v3.2.1/native/cinema.c).
The [playback package](https://github.com/moi-meta/moi-playback) owns the player, platform engines and window callbacks.
The [metadata package](https://github.com/moi-meta/moi-metadata) exposes `moi.metadata` independently.

For existing ABI 1 code, the CLI adapts `native.role: "playback"` and
`MoiPluginV1.playback` into the same service. See the [compatibility test](../tests/services/provider.c).

The host selects one provider on load. Return nonzero on successful actions,
seconds for position and duration, pixels for dimensions and a
`MOI_PLAYBACK_*` state for status. A new load and shutdown both close
active playback. Release renderer resources on reset and support repeated closes.

The ABI 1 accessor `moi_playback_host_v1()` returns a borrowed table. Use `gain` to tint video
on Windows, `pick` to launch a system picker and `window` for the two window
actions. The Android-only `resolve` returns the number of UTF-8 bytes written
or zero. Retain takes a URI, relative lookup takes a URI and name separated
by a newline, and folder requests use a nonempty placeholder. Follow the
buffer contract in the header. `extension` passes provider-specific commands
to the active provider and returns zero when idle. Values 0–12 and 18
are reserved. Bind your package's own Scheme entry points with
`moi_plugin_bind`. The host keeps the original ABI 1 descriptor layout
and legacy bindings for published packages.

## Testing a package before publication

Add a small application at `tests/probe/main.moi` inside the package repository. Include any test-only assets in `tests/probe/assets/`. The application should exercise the public API, log `PASS package probe` using `moi/log-line` on success and draw three frames in desktop smoke mode. The test sources and assets stay out of the package ZIP.

From the SDK checkout, run `moi test --suite package-probe --source ../measurements` to build a fresh archive, install it in a temporary project and exercise a release build on the current desktop. The desktop probe uses SDL’s dummy audio driver. Use `--target x86_64 --serial emulator-5584` or `--target arm64-v8a --serial emulator-5584` to sign and test on a compatible SDK emulator. Without a serial the Android check only builds and inspects the APK. The probe resolves required packages from the SDK snapshot. Use `--registry path/to/registry-v1.json` to check a candidate with unpublished dependencies. Compare the printed SHA-256 across targets and with your release ZIP.

## Signed GitHub Releases

A package can have its own public repository, version history and issue tracker. Name the repository after its namespace and publish from a signed, annotated `v<version>` tag. From a moi checkout, these commands first rebuild the signed source locally, then publish after you have tested that ZIP and pushed the same tag.

```powershell
moi tools release-package --project ../measurements --repository owner/measurements --version 0.1.0
moi tools release-package --project ../measurements --repository owner/measurements --version 0.1.0 --publish
```

The second command needs GitHub CLI access and the publisher's GPG key. It checks the remote tag object, signs the checksum, uploads a draft, compares all three uploaded digests, publishes it and repeats the checks. Prerelease versions are marked as previews. A failed upload may leave a draft for review. Published assets are never replaced. Verify the signature with a trusted publisher key and compare the ZIP digest before installation.

Declare [package assets](libraries.md#package-assets) explicitly and test each target. To list a release, submit its immutable URL, digest, documentation, targets and license to the [public catalog](https://github.com/moi-meta/moi-registry#contribute). You can also distribute it directly.

## Publishing independently

1. Set the SemVer version and exact `requires` in the manifest. Choose your own distribution terms in `LICENSE`. Document imports, dependencies, supported targets, example usage and any permission requirements in `README.md`.
2. Run `moi publish host-info --output out`. This local command checks the manifest, paths, documentation and license, then writes `host-info-0.1.0.zip` and `host-info-0.1.0.zip.sha256`. The default destination is `build/publish` in the SDK. It refuses to overwrite a different archive for that version. It does not upload anything.
3. Try `moi add out/host-info-0.1.0.zip --project TestApp`. Import `(host-info)`, then build and run on every advertised target. Validate shutdown, window changes and error paths. Call `moi deps TestApp --target windows` to verify pins and compatibility. Use `moi update path/to/new.zip` to test upgrades.
4. Publish the exact ZIP and checksum on an HTTPS host you control. For GitHub, use a repository named after the package, create the release tag `v0.1.0` and attach both files. Use the actual archive as the release asset. Share its digest through a trusted channel. Issue a new version if contents change.

```sh
moi add github:owner/host-info@0.1.0 --sha256 <digest>
moi add https://example.org/releases/host-info-0.1.0.zip --sha256 <digest>
```

Use one installation command. The GitHub form checks the manifest identity and resolves to the corresponding HTTPS release asset. For a monorepo or different tag convention use the direct HTTPS URL. No central account or package server is required.

The publisher includes the manifest, license, README, optional [editor metadata](extensions.md) and allowlisted source files. It sorts names ordinally and normalizes ZIP metadata. Identical input bytes produce a reproducible ZIP. Keep source line endings consistent, for example with `* text eol=lf` in a source-only package. The SHA-256 covers the entire ZIP. Inspect dependencies before trusting their code.

## Run the generated tests

New Scheme and UI packages include `tests/check.ss`. Run `scheme --libdirs "src;../moi/scheme" --script tests/check.ss` from a package beside an SDK checkout. Use a colon between directories on Unix. The UI starter uses `moi/view/tree` so the test needs no native window.

Native packages include `tests/probe/main.moi`. Run `moi test --suite package-probe --source ../package-name` from the SDK checkout. This builds and runs a temporary release against the package ZIP. Test all advertised targets before publishing.

## Waking the renderer

From moi 0.63.0, publish frame data under your own synchronization, release your lock and call `moi_plugin_request_redraw()`. The call is thread-safe. Repeated requests coalesce until SDL checks for a frame. It never calls Scheme from the producer thread. Omit the descriptor's `redraw` callback to allow idle sleep. Stop and join producers in `close`. A package supporting older SDKs can test `#ifdef MOI_PLUGIN_REDRAW_WAKE` and keep its existing polling callback in the fallback branch. Both plugin ABIs keep the same layout.
