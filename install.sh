#!/bin/sh
# Read the entire function before running a piped installation.
install_moi() (
    set -eu
    case "$(uname -s)-$(uname -m)" in
        Linux-x86_64|Darwin-arm64|Darwin-x86_64) ;;
        *) echo "Use Linux x64, macOS x64 or macOS arm64." >&2; exit 1 ;;
    esac
    for tool in curl tar unzip make cc; do
        command -v "$tool" >/dev/null || { echo "Install $tool first." >&2; exit 1; }
    done
    version=${MOI_VERSION:-}
    if [ -z "$version" ]; then
        url=$(curl -fsSL --retry 3 -o /dev/null -w '%{url_effective}' https://github.com/moi-meta/moi/releases/latest)
        version=${url##*/v}
    fi
    case $version in *[!0-9.]*|'') echo 'Expected a stable moi version.' >&2; exit 1 ;; esac
    echo "$version" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' || exit 1
    export MOI_SDK="${MOI_SDK:-$HOME/.moi/sdk}"
    mkdir -p "$MOI_SDK/moi"
    MOI_SDK=$(cd "$MOI_SDK" && pwd -P)
    dest="$MOI_SDK/moi/$version"
    bin="$HOME/.moi/bin"
    if [ -L "$bin/moi" ] || { [ -e "$bin/moi" ] && ! grep -q '^# moi SDK launcher$' "$bin/moi"; }; then
        echo "Unrelated launcher at $bin/moi" >&2; exit 1
    fi
    tmp=$(mktemp -d "$MOI_SDK/moi/.install.XXXXXXXX")
    trap 'rm -rf -- "$tmp"' EXIT
    release="https://github.com/moi-meta/moi/releases/download/v$version"
    curl -fsSL --retry 3 "$release/SHA256SUMS.txt" -o "$tmp/sums"
    sha=$(awk '$2 == "moi-source.zip" {print $1}' "$tmp/sums")
    [ "${#sha}" -eq 64 ] && echo "$sha" | grep -Eq '^[0-9a-fA-F]+$' || { echo 'Missing SDK checksum.' >&2; exit 1; }
    if [ -e "$dest" ]; then
        [ ! -L "$dest" ] && [ -f "$dest/tools/moi.ss" ] && [ "$(cat "$dest/.source-sha256")" = "$sha" ] || {
            echo "Unrecognized installation at $dest" >&2; exit 1;
        }
    else
        curl -fsSL --retry 3 "$release/moi-source.zip" -o "$tmp/moi-source.zip"
        (
            cd "$tmp"
            if command -v sha256sum >/dev/null; then
                echo "$sha  moi-source.zip" | sha256sum -c -
            else
                echo "$sha  moi-source.zip" | shasum -a 256 -c -
            fi
            unzip -q moi-source.zip
        )
        src="$tmp/moi-$version"
        [ -f "$src/tools/moi.ss" ] || { echo 'This installer requires moi 0.43.0 or later.' >&2; exit 1; }
        chmod +x "$src/moi"
        printf '%s' "$sha" > "$src/.source-sha256"
        mv "$src" "$dest"
    fi
    "$dest/moi" prepare --host-only </dev/null
    "$dest/moi" doctor --host-only </dev/null
    mkdir -p "$bin"
    {
        echo '#!/bin/sh'
        echo '# moi SDK launcher'
        printf "export MOI_SDK='%s'\n" "$(printf '%s' "$MOI_SDK" | sed "s/'/'\\\\''/g")"
        printf 'exec "$MOI_SDK/moi/%s/moi" "$@"\n' "$version"
    } > "$tmp/moi"
    chmod +x "$tmp/moi"
    mv "$tmp/moi" "$bin/moi"
    startup() {
        mkdir -p "$(dirname "$1")"
        if ! grep -q '^# moi SDK launcher$' "$1" 2>/dev/null; then
            printf '\n# moi SDK launcher\n%s\n' "$2" >> "$1"
        fi
    }
    if [ -z "${MOI_NO_PATH:-}" ]; then
        startup "$HOME/.moi/env" 'case ":$PATH:" in *":$HOME/.moi/bin:"*) ;; *) export PATH="$HOME/.moi/bin:$PATH" ;; esac'
        startup "$HOME/.moi/env.fish" 'contains -- "$HOME/.moi/bin" $PATH; or set -gx PATH "$HOME/.moi/bin" $PATH'
        for profile in .bash_profile .bash_login .profile; do [ ! -f "$HOME/$profile" ] || break; done
        for file in "$HOME/.bashrc" "$HOME/$profile" "${ZDOTDIR:-$HOME}/.zshrc"; do
            startup "$file" '[ ! -r "$HOME/.moi/env" ] || . "$HOME/.moi/env"'
        done
        startup "${XDG_CONFIG_HOME:-$HOME/.config}/fish/conf.d/moi.fish" 'test -r "$HOME/.moi/env.fish"; and source "$HOME/.moi/env.fish"'
    fi
    echo "Installed moi $version at $dest"
)
install_moi
