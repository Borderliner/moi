#!/usr/bin/env bash
# Run in a disposable desktop session, e.g. dbus-run-session -- xvfb-run -a bash tests/linux.sh
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
mkdir -p build
work=$(mktemp -d "$root/build/linux-check.XXXXXXXX")
pwsh -NoLogo -NoProfile -File tests/linux-archives.ps1 -Work "$work"
moi() { pwsh -NoLogo -NoProfile -File "$root/moi.ps1" "$@"; }
moi setup --target linux
moi doctor --target linux
moi new "$work/Counter" -Id org.moi.counter
moi check "$work/Counter" --target linux
cc -Wall -o "$work/access" tests/linux-access.c $(pkg-config --cflags --libs atspi-2 gobject-2.0)
await_control() {
    for ((attempt=0; attempt<30; attempt++)); do
        if timeout 4 "$work/access" read "$1" 2>"$work/controls.log"; then return; fi
        sleep .2
    done
    cat "$work/controls.log"
    return 1
}
app=
trap 'if [[ -n $app ]]; then kill "$app" 2>/dev/null || true; fi' EXIT
moi new "$work/Fonts" -Id test.moi.fonts
cp tests/linux-fonts.moi "$work/Fonts/main.moi"
fonts=examples/daybreak/assets/fonts
mkdir -p "$work/Fonts/assets/fonts"
cp "$fonts/400Regular/DMSerifDisplay_400Regular.ttf" "$work/Fonts/assets/fonts/Display.ttf"
cp "$fonts/400Regular/Outfit_400Regular.ttf" "$work/Fonts/assets/fonts/Sans.ttf"
cp "$fonts"/*-OFL.txt "$work/Fonts/assets/fonts/"
for project in "$work/Counter" examples/tasks examples/characters "$work/Fonts"; do
    if [[ $project == examples/tasks ]]; then
        id=org.moi.examples.tasks exe=Tasks
    elif [[ $project == examples/characters ]]; then
        id=org.moi.characters exe=characters
    elif [[ $project == "$work/Fonts" ]]; then
        id=test.moi.fonts exe=fonts
    else
        id=org.moi.counter exe=counter
    fi
    moi build "$project" --release --target linux
    pkg="$root/build/release/$id/$exe-0.1.0-linux-x64.tar.gz"
    dest="$work/$exe installed"
    mkdir "$dest"
    tar -xzf "$pkg" -C "$dest"
    test -x "$dest/$exe"
    test -s "$dest/NOTICES.txt"
    test -s "$dest/app.boot"
    test -s "$dest/petite.boot"
    if tar -tzf "$pkg" | grep -E '([.]moi|[.]ss|[.]sls|[.]o|[.]ninja|initial[.]so)$'; then exit 1; fi
    # Start outside the bundle, with no build-time environment.
    (cd "$work"; unset SCHEMEHEAPDIRS MOI_SDK MOI_LIVE_DIR
     MOI_RENDERER=software timeout 20 "$dest/$exe" --smoke 2>&1 | tee "$exe.log"
     grep -q 'after GC: 42' "$exe.log"
     grep -q '^moi: video driver x11$' "$exe.log"
     grep -q 'first frame' "$exe.log"
     if [[ $exe == fonts ]]; then grep -q 'PASS Linux packaged font metrics and drawing' "$exe.log"; fi
     test -s frame-0.png
     mv frame-0.png "$exe.png")
done
echo 'PASS Linux x64 release packaging, native boot, rendering and GC'

if [[ ${MOI_LINUX_OPENGL:-0} == 1 ]]; then
    (cd "$work"
     MOI_RENDERER=default SDL_RENDER_DRIVER=opengl timeout 25 "$work/Tasks installed/Tasks" --smoke 2>&1 | tee opengl.log
     grep -q '^moi: renderer opengl$' opengl.log
     grep -q '^moi: graphics device .' opengl.log
     test -s frame-0.png
     mv frame-0.png opengl.png)
    echo 'PASS Linux OpenGL presentation and device reporting'
fi

if [[ ${MOI_LINUX_VULKAN:-0} == 1 ]]; then
    (cd "$work"
     MOI_RENDERER=gpu SDL_GPU_DRIVER=vulkan timeout 25 "$work/Tasks installed/Tasks" --smoke 2>&1 | tee vulkan.log
     grep -qi 'GPU driver vulkan' vulkan.log
     grep -q '^moi: graphics device .' vulkan.log
     test -s frame-0.png
     mv frame-0.png vulkan.png
     MOI_RENDERER=gpu SDL_GPU_DRIVER=vulkan timeout 25 "$work/fonts installed/fonts" --smoke 2>&1 | tee resized.log
     grep -q "PASS Linux packaged font metrics" resized.log
     # Check the big-endian PNG width after the hidden window changes size.
     test "$(od -An -tu4 --endian=big -j16 -N4 frame-0.png)" -gt 360
     mv frame-0.png resized.png)
    echo 'PASS Linux SDL_GPU Vulkan presentation'
fi

if [[ ${MOI_LINUX_WAYLAND:-0} == 1 ]]; then
    (cd "$work"
     export XDG_RUNTIME_DIR="$work/runtime"
     mkdir -m700 "$XDG_RUNTIME_DIR"
     weston --backend=headless-backend.so --socket=moi-test --idle-time=0 >weston.log 2>&1 &
     compositor=$!
     trap 'kill "$compositor" 2>/dev/null || true' EXIT
     for ((attempt=0; attempt<50; attempt++)); do
         if [[ -S "$XDG_RUNTIME_DIR/moi-test" ]]; then break; fi
         sleep .1
     done
     if [[ ! -S "$XDG_RUNTIME_DIR/moi-test" ]]; then cat weston.log; exit 1; fi
     unset DISPLAY WAYLAND_SOCKET
     SDL_VIDEO_DRIVER=wayland WAYLAND_DISPLAY=moi-test MOI_RENDERER=software \
         timeout 20 "$work/Tasks installed/Tasks" --smoke 2>&1 | tee wayland.log
     grep -q 'first frame' wayland.log
     grep -q '^moi: video driver wayland$' wayland.log
     test -s frame-0.png
     mv frame-0.png wayland.png)
    echo 'PASS Linux Wayland first frame'
fi

export MOI_RENDERER=software
for exe in counter Tasks characters; do
    "$work/$exe installed/$exe" >"$work/$exe-app.log" 2>&1 &
    app=$!
    win=$(timeout 15 xdotool search --sync --onlyvisible --pid "$app" | head -1)
    xdotool windowfocus --sync "$win"
    if [[ $exe == counter ]]; then
        await_control 'Add one'
        xdotool windowsize --sync "$win" 480 760
        sleep .3
        read -r x y < <("$work/access" center 'Add one')
        xdotool mousemove --window "$win" "$x" "$y" click 1
        await_control 'Taps  1'
        xdotool key Return
        await_control 'Taps  2'
        "$work/access" click Reset
        await_control 'Taps  0'
    elif [[ $exe == Tasks ]]; then
        await_control '1 of 3 complete'
        "$work/access" click 'Complete Sketch'
        await_control '2 of 3 complete'
    else
        await_control 'Graphemes  6   ·   Code points  8'
        "$work/access" click Clear
        read -r x y < <("$work/access" center 'Text to inspect')
        xdotool mousemove --window "$win" "$x" "$y" click 1
        xdotool type --delay 80 'moi'
        await_control 'Graphemes  3   ·   Code points  3'
        xdotool key Tab
    fi
    xdotool key Escape
    timeout 6 tail --pid="$app" -f /dev/null
    wait "$app"
    app=
done
echo 'PASS Linux AT-SPI control tree, bounds and actions, resize, mouse, keyboard and text input'

pwsh -NoLogo -NoProfile -File ./moi.ps1 dev "$work/Counter" --target linux >"$work/live.log" 2>&1 &
app=$!
for ((attempt=0; attempt<120; attempt++)); do
    if grep -q 'Ready. Watching' "$work/live.log"; then break; fi
    if ! kill -0 "$app" 2>/dev/null; then break; fi
    sleep 1
done
if ! grep -q 'Ready. Watching' "$work/live.log"; then tail -40 "$work/live.log"; exit 1; fi
moi repl --target linux -Expression "(dispatch! '(increment))"
await_control 'Taps  1'
sed -i 's/Taps  /Updated  /' "$work/Counter/main.moi"
await_control 'Updated  1'
moi stop --target linux
wait "$app"
app=
echo 'PASS Linux development host, REPL and state-preserving hot reload'
pwsh -NoLogo -NoProfile -File tests/native-services.ps1 -Suite plugin -Target linux
pwsh -NoLogo -NoProfile -File tests/native-services.ps1 -Suite provider -Target linux
pwsh -NoLogo -NoProfile -File tests/network.ps1 -Target linux
