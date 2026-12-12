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
sdk = Path(os.environ.get("MOI_SDK", Path.home() / "Lab/SDK"))
chez = sdk / "csv10.4.1/ta6nt/bin/ta6nt/scheme.exe"


def run_bundle(folder, expected_status):
    env = dict(os.environ, SDL_VIDEODRIVER="dummy", SDL_RENDER_DRIVER="software")
    result = subprocess.run([folder / "moi.exe", "--smoke"], cwd=folder, env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            encoding="utf-8", timeout=20)
    if result.returncode != expected_status:
        raise RuntimeError(f"Unexpected exit status {result.returncode}\n{result.stdout}")
    return result.stdout


def smoke(folder):
    subprocess.run([*tool, "build", "--target", "windows"], cwd=root, check=True)
    with zipfile.ZipFile(build / "moi-windows-x64.zip") as bundle:
        bundle.extractall(folder)
    log = run_bundle(folder, 0)
    print(log)
    for line in ["heap ready", "before GC: 42", "after GC: 42", "first frame", "taps: 1", "motion", "stopped"]:
        assert log.count("moi: " + line) == 1, line
    frames = [(folder / f"frame-{n}.png").read_bytes() for n in range(3)]
    assert len(set(frames)) == 3 and all(f.startswith(b"\x89PNG") for f in frames)
    for name, data in zip(["greeting", "taps", "motion"], frames):
        (folder.parent / (name + ".png")).write_bytes(data)
    (folder.parent / "run.log").write_text(log, encoding="utf-8")


def diagnostics(folder):
    # Inject errors in the temporary extracted copy only.
    app = folder / "app.boot"
    app.unlink()
    missing = run_bundle(folder, 1)
    assert "cannot read app.boot" in missing, missing

    unit = folder / "failure.ss"
    unit.write_bytes((root / "scheme/moi.ss").read_bytes() + b"\n" +
                     (root / "tests/failure.ss").read_bytes())
    subprocess.run([chez, "--script", root / "tools/compile.ss", "host", unit,
                    folder / "failure.so", app], check=True, cwd=root)
    exception = run_bundle(folder, 1)
    assert "Unhandled Scheme error" in exception and "draw probe failed" in exception, exception

    (folder / "petite.boot").write_bytes(b"")
    empty = run_bundle(folder, 1)
    assert "empty boot asset: petite.boot" in empty, empty
    (folder.parent / "diagnostics.log").write_text(missing + exception + empty, encoding="utf-8")
    print("PASS missing asset, Scheme exception and empty asset")


dest = build / "checks/windows"
dest.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=dest) as work:
    example = Path(work) / "starter.ss"
    subprocess.run([*tool, "new", example], check=True)
    assert example.read_bytes().replace(b"\r\n", b"\n") == (root / "examples/minimal.ss").read_bytes().replace(b"\r\n", b"\n")
    smoke(Path(work))
    diagnostics(Path(work))
subprocess.run([chez, "--script", "tests/services.ss"], check=True, cwd=root)
print("PASS", dest)
