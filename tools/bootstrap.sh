#!/bin/sh
# Install the pinned Chez compiler before the Scheme CLI can run.
set -eu
tools=$(cd "$(dirname "$0")" && pwd)
chez="$MOI_SDK/csv10.4.1"
machine=$1
if [ ! -d "$chez" ]; then
    cache="$MOI_SDK/moi-cache"
    mkdir -p "$cache"
    cd "$cache"
    archive=csv10.4.1.tar.gz
    sha=2e74952db7bc177f0c3602e2217a341ba677d733eec4cd7726418c3a4e1ef308
    [ -f "$archive" ] || curl -fsSL --retry 3 "https://github.com/cisco/ChezScheme/releases/download/v10.4.1/$archive" -o "$archive"
    if command -v sha256sum >/dev/null; then
        echo "$sha  $archive" | sha256sum -c -
    else
        echo "$sha  $archive" | shasum -a 256 -c -
    fi
    tar -xf "$archive" -C "$MOI_SDK"
fi
cd "$chez"
bin="$chez/$machine/bin/$machine"
if [ ! -x "$bin/scheme" ]; then
    ./configure "-m=$machine" --disable-x11 --disable-curses
    make
fi
case $machine in
    ta6le) set -- -shared -fPIC -l:libcrypto.so.3 ;;
    *) set -- -dynamiclib ;;
esac
cc -O2 "$tools/cli/host.c" -o "$bin/moi-host-3.so" "$@" -lz
