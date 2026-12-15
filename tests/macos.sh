#!/usr/bin/env bash
# Build releases from the same projects on both architectures. Run each
# extracted app away from its build directory with a clean boot search path.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
mkdir -p build
work=$(mktemp -d "$root/build/macos-check.XXXXXXXX")
cpu=$(uname -m)
arch=$cpu
[[ $cpu == x86_64 ]] && arch=x64
moi() { pwsh -NoLogo -NoProfile -File "$root/moi.ps1" "$@"; }
moi setup --target macos
moi doctor --target macos
moi new "$work/Counter" -Id org.moi.counter -Name 'Count & Learn'
moi check "$work/Counter" --target macos
for shader in image panel; do
    xcrun -sdk macosx metal -c "native/shaders/$shader.metal" -o "$work/$shader.air"
    xcrun -sdk macosx metallib "$work/$shader.air" -o "$work/$shader.metallib"
done
mkdir "$work/Counter/shaders"
cp tests/shaders/swap.* "$work/Counter/shaders/"
moi new "$work/Fonts" -Id test.moi.fonts
sed 's/PASS Linux/PASS macOS/' tests/linux-fonts.moi > "$work/Fonts/main.moi"
fonts=examples/daybreak/assets/fonts
mkdir -p "$work/Fonts/assets/fonts"
cp "$fonts/400Regular/DMSerifDisplay_400Regular.ttf" "$work/Fonts/assets/fonts/Display.ttf"
cp "$fonts/400Regular/Outfit_400Regular.ttf" "$work/Fonts/assets/fonts/Sans.ttf"
cp "$fonts"/*-OFL.txt "$work/Fonts/assets/fonts/"

release() {
    local project=$1 id=$2 exe=$3
    time moi build "$project" --release --target macos
    local zip="$root/build/release/$id/$exe-0.1.0-macos-$arch.zip"
    local dest="$work/$exe installed"
    local app="$dest/$exe.app"
    local bin="$app/Contents/MacOS/$exe"
    mkdir "$dest"
    ditto -x -k "$zip" "$dest"
    codesign --verify --deep --strict --verbose=2 "$app"
    test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = "$id"
    test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = 0.1.0
    test "$(lipo -archs "$bin")" = "$cpu"
    otool -L "$bin"
    if otool -L "$bin" | tail -n +2 | grep -vE '^[[:space:]]+/(usr/lib|System/Library)/'; then exit 1; fi
    for resource in app.boot petite.boot NOTICES.txt AppIcon.icns; do
        test -s "$app/Contents/Resources/$resource"
    done
    if unzip -Z1 "$zip" | grep -E '[.](ss|sls|moi|o|ninja|so)$'; then exit 1; fi
    (cd "$dest"; unset SCHEMEHEAPDIRS MOI_SDK MOI_LIVE_DIR
     MOI_RENDERER=software "$bin" --smoke 2>&1 | tee "$exe.log"
     grep -q 'after GC: 42' "$exe.log"
     grep -q 'video driver cocoa' "$exe.log"
     grep -q 'first frame' "$exe.log"
     if [[ $exe == fonts ]]; then grep -q 'PASS macOS packaged font' "$exe.log"; fi
     test -s frame-0.png
     cp frame-0.png "$root/build/$exe.png")
}

echo 'Counter first release'
release "$work/Counter" org.moi.counter counter
test -s "$work/counter installed/counter.app/Contents/Resources/content/shaders/swap.metallib"
echo 'Counter unchanged'
time moi build "$work/Counter" --release --target macos
echo 'Counter edit'
sed -i '' 's/Hello, moi!/Hello, macOS!/' "$work/Counter/main.moi"
time moi build "$work/Counter" --release --target macos
release examples/tasks org.moi.examples.tasks Tasks
release examples/characters org.moi.characters characters
release "$work/Fonts" test.moi.fonts fonts
(cd "$work"
 unset SCHEMEHEAPDIRS MOI_SDK MOI_LIVE_DIR
 MOI_RENDERER=gpu SDL_GPU_DRIVER=metal "$work/Tasks installed/Tasks.app/Contents/MacOS/Tasks" --smoke 2>&1 | tee gpu.log
 grep -q 'first frame' gpu.log
 if ! grep -qi 'GPU driver metal' gpu.log; then
     grep -q 'GPU unavailable, falling back' gpu.log
     echo '::notice::No Metal device. Compiled shaders and exercised fallback rendering.'
 fi)
pwsh -NoProfile -File tests/native-services.ps1 -Suite plugin -Target macos
echo "PASS $cpu Cocoa releases, native Chez boot, rendering, fonts and GC"
