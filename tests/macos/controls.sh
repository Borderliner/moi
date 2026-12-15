#!/usr/bin/env bash
set -euo pipefail
sdk=${MOI_SDK:-"$HOME/.moi/sdk"}
case "$(uname -m)" in
    x86_64) arch=x64 machine=ta6osx ;;
    arm64) arch=arm64 machine=tarm64osx ;;
    *) exit 1 ;;
esac
cmake -S tests/macos -B build/mac-controls -G Ninja \
    -DHOST="$sdk/csv10.4.1/$machine" -DMACHINE="$machine" \
    -DSDL3_DIR="$sdk/macos-$arch/SDL3-3.4.22/lib/cmake/SDL3"
cmake --build build/mac-controls
build/mac-controls/controls
