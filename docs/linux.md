# Linux desktop preview

The CLI target is `linux`. Package manifests use `linux-x64`. Use [Relay](../examples/relay/) for a small example with a Scheme dependency or [Daybreak](../examples/daybreak/) to exercise a native sound plugin. For development tools and portable archives, see [live development](development.md) and [distribution](distribution.md#linux-x64-preview).

Build native Linux x64 applications from a checkout on Ubuntu 24.04 or inside WSL 2 with WSLg. Run the commands in Linux. Use a Linux filesystem for the checkout and SDK so symlinks, file modes and case-sensitive paths work. A Windows SDK directory cannot double as the Linux toolchain.

## Build a first app

Install these development packages on Ubuntu 24.04.

```sh
sudo apt-get update
sudo apt-get install build-essential cmake ninja-build pkg-config curl unzip zlib1g-dev libssl-dev liblz4-dev \
  libpango1.0-dev libatk-bridge2.0-dev libx11-dev libxext-dev libxrandr-dev libxcursor-dev \
  libxfixes-dev libxi-dev libxss-dev libxtst-dev libwayland-dev libxkbcommon-dev libdecor-0-dev \
  libdrm-dev libgbm-dev libegl-dev libgl-dev libasound2-dev libpulse-dev glslc fonts-dejavu-core
./moi setup --target linux
./moi doctor --target linux
./moi new Counter
./moi run Counter --target linux
```

The first build compiles the pinned SDL3 source and Chez Scheme for Linux. The Android SDK is unnecessary for this target. Foreground builds take the current project or a single source file. To develop interactively, run `./moi dev Counter --target linux` and use `./moi repl --target linux` in another terminal. Use `stop --target linux` to end the session.

## Release builds

```sh
./moi build examples/tasks --target linux --release
mkdir -p build/installed
tar -xzf build/release/org.moi.examples.tasks/Tasks-0.1.0-linux-x64.tar.gz -C build/installed
./build/installed/Tasks
```

Keep the executable, boot files, notices and optional `content/` together. The executable contains SDL3 and the Chez kernel. It uses system libraries including glibc, Pango, Cairo, Fontconfig, the ATK bridge, zlib and LZ4. Use `ldd` to check dependencies on the destination. Build on the oldest system you intend to support. No moi installation is required to run the extracted app.

The preview targets X11 and Wayland. Pango shapes text and maps caret positions, and AT-SPI exposes controls through the session bus. Test hardware acceleration, screen readers and input methods on a real Linux desktop before distribution. WSLg and virtual displays do not reproduce every desktop environment.

Use packages that explicitly support `linux-x64` when a pin has target restrictions. Native plugins can ship shared libraries in `lib/` next to the executable. Existing Windows and Android package constraints still apply. The Tasks example and generated starter need no packages.

### Daybreak

Build the planner with `./moi build examples/daybreak --target linux --release`. It uses the same pinned forms library and packaged fonts as the other targets. The first run creates a Daybreak directory under `$XDG_DATA_HOME/moi` or `~/.local/share/moi`. Set `DAYBREAK_DATA` to an existing scratch directory for isolated tests.

## HTTP and WebSockets

Install `libsoup-3.0-dev` and `glib-networking` for projects using `moi/http` or `moi/websocket`. Include the system TLS backend and trusted certificates on the destination. Each connection runs on its owning worker. [Request limits and URL restrictions](async.md) also apply on Linux. Run `./moi test --suite network` with the .NET 8 SDK installed to test a release build against a local server.

## Media playback

Run `moi add moi-mpv` and import `moi-playback:playback` and `moi-mpv:mpv`. The [playback package](https://github.com/moi-meta/moi-playback) handles file selection and window controls. The decoder ships with moi-mpv. For local metadata and embedded JPEG and PNG artwork, add `moi-metadata` separately. Only this package needs MediaInfo and GdkPixbuf.

```sh
sudo apt-get install libmediainfo-dev libgdk-pixbuf-2.0-dev zenity
```

A desktop portal can handle file selection in place of Zenity. The moi-mpv provider ships its own `lib/libmpv.so.2`. Keep the directory with the binary and check `ldd lib/libmpv.so.2` on the destination. On minimal Ubuntu 24.04 systems install the runtime dependencies with the following command.

```sh
sudo apt-get install libmediainfo0v5 libgdk-pixbuf-2.0-0 libva-drm2 libva-wayland2 libvdpau1 libasound2t64 libpipewire-0.3-0t64 libpulse0 libsndio7.0 libgbm1 libjpeg-turbo8 libegl1
```

## Check graphics under WSLg

Run the extracted app with `--smoke` to capture a few frames and print the active SDL video driver, renderer and graphics device when available. Run it in an empty directory because it writes `frame-0.png` and subsequent frames in the working directory.

```sh
app="$PWD/build/installed/Tasks"
(cd "$(mktemp -d)" && "$app" --smoke)
```

Look for `moi: graphics device` in the output. A device named `llvmpipe` uses the CPU, even if SDL reports OpenGL or Vulkan. If WSLg exposes `/dev/dxg` and Mesa includes its D3D12 driver, try the following for this application only.

```sh
(cd "$(mktemp -d)" && GALLIUM_DRIVER=d3d12 MOI_RENDERER=default "$app" --smoke)
GALLIUM_DRIVER=d3d12 MOI_RENDERER=default "$app"
```

Check for `D3D12` and the adapter name. This selects Mesa's OpenGL path. Check SDL_GPU separately with `MOI_RENDERER=gpu`. The two renderers can use different devices. To test a particular display server, set `SDL_VIDEO_DRIVER=wayland` or `SDL_VIDEO_DRIVER=x11` for that run.

## Integration tests

Install `xvfb xauth xdotool at-spi2-core libatspi2.0-dev dbus-x11 fonts-noto-color-emoji` alongside the build dependencies. Run `SDL_VIDEO_DRIVER=x11 dbus-run-session -- xvfb-run -a ./moi test --suite linux` from the checkout. The test extracts Counter, Tasks and Characters releases, runs them outside the build tree and drives controls through X11 and an independent AT-SPI client. It checks text editing, Unicode grapheme counts and preservation of the counter model across a live edit. A separate test app loads two fonts from Daybreak and checks that their measurements differ and remain stable after drawing.

Set `MOI_LINUX_OPENGL=1` and `MOI_LINUX_VULKAN=1` to check OpenGL and SDL_GPU with Vulkan. The Ubuntu runner uses Mesa software drivers. The tests check both the requested renderer and the presence of a device name.

Install `weston` and set `MOI_LINUX_WAYLAND=1` to render the first Tasks frame under a headless Wayland compositor with X11 disabled. The input and accessibility checks still use X11.
