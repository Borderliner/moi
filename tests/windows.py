"""Build the app, unpack the bundle and drive three frames without a visible window."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

root = Path(__file__).resolve().parents[1]
build = root / "build"
tool = [sys.executable, str(root / "tools/moi.py")]


def smoke(folder):
    subprocess.run([*tool, "build", "--target", "windows"], cwd=root, check=True)
    with zipfile.ZipFile(build / "moi-windows-x64.zip") as bundle:
        bundle.extractall(folder)
    env = dict(os.environ, SDL_VIDEODRIVER="dummy", SDL_RENDER_DRIVER="software")
    result = subprocess.run([folder / "moi.exe", "--smoke"], cwd=folder, env=env,
                            check=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            encoding="utf-8", timeout=20)
    print(result.stdout)
    for line in ["heap ready", "before GC: 42", "after GC: 42", "taps: 1", "motion", "stopped"]:
        assert result.stdout.count("moi: " + line) == 1, line
    frames = [(folder / f"frame-{n}.png").read_bytes() for n in range(3)]
    assert len(set(frames)) == 3 and all(f.startswith(b"\x89PNG") for f in frames)
    for name, data in zip(["greeting", "taps", "motion"], frames):
        (folder.parent / (name + ".png")).write_bytes(data)
    (folder.parent / "run.log").write_text(result.stdout, encoding="utf-8")


dest = build / "checks/windows"
dest.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=dest) as work:
    example = Path(work) / "starter.ss"
    subprocess.run([*tool, "new", example], check=True)
    assert example.read_bytes().replace(b"\r\n", b"\n") == (root / "examples/minimal.ss").read_bytes().replace(b"\r\n", b"\n")
    smoke(Path(work))
sdk = Path(os.environ.get("MOI_SDK", Path.home() / "Lab/SDK"))
subprocess.run([sdk / "csv10.4.1/ta6nt/bin/ta6nt/scheme.exe", "--script",
                "tests/services.ss"], check=True, cwd=root)
print("PASS", dest)
