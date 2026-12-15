#!/usr/bin/env bash
# Run in a disposable desktop session, e.g. dbus-run-session -- xvfb-run -a bash tests/linux.sh
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
mkdir -p build
work=$(mktemp -d "$root/build/linux-check.XXXXXXXX")
moi() { pwsh -NoLogo -NoProfile -File "$root/moi.ps1" "$@"; }
moi setup --target linux
moi doctor --target linux
moi new "$work/Counter" -Id org.moi.counter
moi check "$work/Counter" --target linux
for project in "$work/Counter" examples/tasks; do
    if [[ $project == examples/tasks ]]; then
        id=org.moi.examples.tasks exe=Tasks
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
     grep -q 'first frame' "$exe.log"
     test -s frame-0.png
     mv frame-0.png "$exe.png")
done
echo 'PASS Linux x64 release packaging, native boot, rendering and GC'
