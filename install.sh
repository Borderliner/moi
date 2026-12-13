#!/usr/bin/env bash
# Keep the entire installer in one function so a piped download runs only
# after Bash has parsed the complete function.
install_moi() (
    set -euo pipefail
    local asset hash tool tmp runtime
    case "$(uname -s)-$(uname -m)" in
        Linux-x86_64)
            asset=linux-x64
            hash=a65a8c81e51dbc4d4f492c737b0a0c635444107748bfb470b04819932dde79eb ;;
        Darwin-arm64)
            asset=osx-arm64
            hash=3f52dfa9246041c054f5014f43662e0823c25ad4a0e61401c878ad15b7863e27 ;;
        Darwin-x86_64)
            asset=osx-x64
            hash=d81d48109194f69b072c2bb518d6adabb5d9b5e7e29df81f1356ab426fb84d90 ;;
        *) echo "Use Linux x64, macOS x64 or macOS arm64. On Windows run install.ps1." >&2; exit 1 ;;
    esac
    for tool in curl tar unzip make cc; do
        command -v "$tool" >/dev/null || { echo "Install $tool first." >&2; exit 1; }
    done
    export MOI_SDK="${MOI_SDK:-$HOME/Lab/SDK}"
    mkdir -p "$MOI_SDK/moi"
    tmp=$(mktemp -d "$MOI_SDK/moi/.install.XXXXXXXX")
    trap 'rm -rf -- "$tmp"' EXIT
    runtime="$MOI_SDK/moi/pwsh-7.7.1"
    if ! command -v pwsh >/dev/null; then
        if [[ ! -x "$runtime/pwsh" ]]; then
            echo "Downloading PowerShell 7.7.1 for $asset"
            curl -fsSL --retry 3 "https://github.com/PowerShell/PowerShell/releases/download/v7.7.1/powershell-7.7.1-$asset.tar.gz" -o "$tmp/pwsh.tar.gz"
            (
                cd "$tmp"
                if command -v sha256sum >/dev/null; then
                    echo "$hash  pwsh.tar.gz" | sha256sum -c -
                else
                    echo "$hash  pwsh.tar.gz" | shasum -a 256 -c -
                fi
                mkdir runtime
                tar -xzf pwsh.tar.gz -C runtime
                chmod +x runtime/pwsh
            )
            [[ ! -e "$runtime" ]] || { echo "Check the existing directory $runtime." >&2; exit 1; }
            mv "$tmp/runtime" "$runtime"
        fi
        export PATH="$runtime:$PATH"
    fi
    curl -fsSL --retry 3 https://raw.githubusercontent.com/Borderliner/moi/v0.7.0/install.ps1 -o "$tmp/install.ps1"
    pwsh -NoLogo -NoProfile -File "$tmp/install.ps1" </dev/null
)

install_moi
