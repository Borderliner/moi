"""Compatibility entry point for the PowerShell installer."""
from pathlib import Path
import subprocess
import sys

if __name__ == "__main__":
    sys.exit(subprocess.call(["pwsh", "-NoProfile", "-File", Path(__file__).with_suffix(".ps1")]))
