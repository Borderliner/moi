"""Compatibility launcher for the original APK test command."""
import argparse
from pathlib import Path
import subprocess
import sys

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apk-dir", type=Path)
    args = parser.parse_args()
    command = ["pwsh", "-NoProfile", "-File", Path(__file__).with_suffix(".ps1")]
    if args.apk_dir:
        command.extend(["-ApkDir", args.apk_dir])
    sys.exit(subprocess.call(command))
