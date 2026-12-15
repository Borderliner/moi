#!/bin/sh
# Exercise the exact piped installer against an unpublished source archive.
set -eu
: "${MOI_SDK:?Set MOI_SDK to an isolated SDK root}"
export HOME="$MOI_SDK/installer home"
export XDG_CONFIG_HOME="$HOME/.config" ZDOTDIR="$HOME"
mkdir -p "$HOME"
export FIXTURE
FIXTURE=$(mktemp -d "$HOME/fixture.XXXXXXXX")
trap 'rm -rf -- "$FIXTURE"' EXIT
export REAL_CURL
REAL_CURL=$(command -v curl)
git archive --prefix=moi-4.3.2/ --format=zip --output="$FIXTURE/moi-source.zip" HEAD
cat > "$FIXTURE/curl" <<'STUB'
#!/bin/sh
case "$*" in
    *moi-meta/moi/releases/latest) echo https://github.com/moi-meta/moi/releases/tag/v4.3.2 ;;
    *moi-meta/moi/releases/download/v4.3.2/*)
        while [ "$1" != -o ]; do url=$1; shift; done
        cp "$FIXTURE/${url##*/}" "$2" ;;
    *) exec "$REAL_CURL" "$@" ;;
esac
STUB
chmod +x "$FIXTURE/curl"
export PATH="$FIXTURE:$PATH"
printf '%064d  moi-source.zip\n' 0 > "$FIXTURE/SHA256SUMS.txt"
if sh install.sh; then echo 'Accepted an invalid checksum' >&2; exit 1; fi
(cd "$FIXTURE"; if command -v sha256sum >/dev/null; then sha256sum moi-source.zip; else shasum -a 256 moi-source.zip; fi) > "$FIXTURE/SHA256SUMS.txt"
cat install.sh | sh
MOI_VERSION=4.3.2 sh install.sh
. "$HOME/.moi/env"
test "$(command -v moi)" = "$HOME/.moi/bin/moi"
moi new "$FIXTURE/Test & spaces"
moi test "$FIXTURE/Test & spaces"
echo 'PASS source verification, repeated install, activation and generated project'
