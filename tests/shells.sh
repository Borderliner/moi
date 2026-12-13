#!/usr/bin/env bash
# Use only the temporary home prepared by tests/install.ps1.
set -euo pipefail
export HOME="${MOI_SDK:?}/installer home"
export XDG_CONFIG_HOME="$HOME/.config"
export ZDOTDIR="$HOME"
test -x "$HOME/.moi/bin/moi"
for shell in bash zsh; do
    "$shell" -c '. "$HOME/.moi/env"; . "$HOME/.moi/env"; test "$(command -v moi)" = "$HOME/.moi/bin/moi"'
    "$shell" -ic 'test "$(command -v moi)" = "$HOME/.moi/bin/moi" && moi help' </dev/null
done
fish --no-config -c 'source "$HOME/.moi/env.fish"; source "$HOME/.moi/env.fish"; test (command -s moi) = "$HOME/.moi/bin/moi"'
fish -c 'test (command -s moi) = "$HOME/.moi/bin/moi"; and moi help'
pwsh -NoLogo -NonInteractive -Command 'if ((Get-Command moi).Source -cne "$HOME/.moi/bin/moi") { throw "missing PATH" }; moi help'
echo 'PASS Bash, Zsh, Fish and PowerShell startup'
