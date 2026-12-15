"""Forward legacy invocations to the SDK launcher."""
from moi import ROOT, os, subprocess, sys

if __name__ == "__main__":
    cli = ROOT / ("moi.cmd" if os.name == "nt" else "moi")
    sys.exit(subprocess.call([cli, "emulator", *sys.argv[1:]]))
