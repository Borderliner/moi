# Linux desktop preview

Build native Linux x64 applications from a checkout on Ubuntu 24.04 or inside WSL 2 with WSLg. Run the commands in Linux. Use a Linux filesystem for the checkout and SDK so symlinks, file modes and case-sensitive paths work. A Windows SDK directory cannot double as the Linux toolchain.

## Build a first app

Install PowerShell 7.4 or newer and the following development packages.

```sh
sudo apt-get update
sudo apt-get install build-essential cmake ninja-build pkg-config curl unzip zlib1g-dev liblz4-dev \
  libpango1.0-dev libatk-bridge2.0-dev libx11-dev libxext-dev libxrandr-dev libxcursor-dev \
  libxfixes-dev libxi-dev libxss-dev libxtst-dev libwayland-dev libxkbcommon-dev libdecor-0-dev \
  libdrm-dev libgbm-dev libegl-dev libgl-dev libasound2-dev libpulse-dev glslc fonts-dejavu-core
pwsh ./moi.ps1 setup --target linux
pwsh ./moi.ps1 doctor --target linux
pwsh ./moi.ps1 new Counter
pwsh ./moi.ps1 run Counter --target linux
```

The first build compiles the pinned SDL3 source and Chez Scheme for Linux. The Android SDK is unnecessary for this target. Foreground builds take the current project or a single source file. To develop interactively, run `pwsh ./moi.ps1 dev Counter --target linux` and use `pwsh ./moi.ps1 repl --target linux` in another terminal. Use `stop --target linux` to end the session.

## Release builds

```sh
pwsh ./moi.ps1 build examples/tasks --target linux --release
mkdir -p build/installed
tar -xzf build/release/org.moi.examples.tasks/Tasks-0.1.0-linux-x64.tar.gz -C build/installed
./build/installed/Tasks
```

Keep the executable, boot files, notices and optional `content/` together. The executable contains SDL3 and the Chez kernel. It uses system libraries including glibc, Pango, Cairo, Fontconfig, the ATK bridge, zlib and LZ4. Use `ldd` to check dependencies on the destination. Build on the oldest system you intend to support. No moi installation is required to run the extracted app.

The preview targets X11 and Wayland. Pango shapes text and maps caret positions, and AT-SPI exposes controls through the session bus. Test hardware acceleration, screen readers and input methods on a real Linux desktop before distribution. WSLg and virtual displays do not reproduce every desktop environment.

Use packages that explicitly support `linux-x64` when a pin has target restrictions. Native plugins, network transports and system playback are pending. Existing Windows and Android package constraints still apply. The Tasks example and generated starter need no packages.

## Integration tests

Install `xvfb xauth xdotool at-spi2-core libatspi2.0-dev dbus-x11 fonts-noto-color-emoji` alongside the build dependencies. Run `SDL_VIDEO_DRIVER=x11 dbus-run-session -- xvfb-run -a bash tests/linux.sh` from the checkout. The test extracts Counter, Tasks and Characters releases, runs them outside the build tree and drives controls through X11 and an independent AT-SPI client. It checks text editing, Unicode grapheme counts and preservation of the counter model across a live edit. A separate test app loads two fonts from Daybreak and checks that their measurements differ and remain stable after drawing.

Set `MOI_LINUX_VULKAN=1` to check the SDL_GPU path as well. The Ubuntu runner uses Mesa's software Vulkan implementation. The test fails if SDL falls back to another renderer.

Install `weston` and set `MOI_LINUX_WAYLAND=1` to render the first Tasks frame under a headless Wayland compositor with X11 disabled. The input and accessibility checks still use X11.
