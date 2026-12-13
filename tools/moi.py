"""Compatibility entry point and SDK paths for existing Python test helpers."""
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SDK = Path(os.environ.get("MOI_SDK", Path.home() / ".moi/sdk")).resolve()
ANDROID = SDK / "android"
JDK = SDK / "jdk17.0.21_1"
CMAKE = ANDROID / "cmake/3.22.1/bin"


def env():
    return dict(os.environ, JAVA_HOME=str(JDK), ANDROID_HOME=str(ANDROID),
                ANDROID_SDK_ROOT=str(ANDROID), MOI_SDK=str(SDK),
                GRADLE_USER_HOME=str(SDK / "gradle-home"),
                PATH=os.pathsep.join(map(str, (JDK / "bin", CMAKE, os.environ["PATH"]))))


if __name__ == "__main__":
    options = {"--target": "-Target", "--serial": "-Serial", "--help": "help", "-h": "help"}
    args = []
    for arg in sys.argv[1:]:
        flag, sep, value = arg.partition("=")
        if flag in options:
            args.append(options[flag])
            if sep:
                args.append(value)
        else:
            args.append(arg)
    sys.exit(subprocess.call(["pwsh", "-NoProfile", "-File", ROOT / "tools/moi.ps1", *args]))
