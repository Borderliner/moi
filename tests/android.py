"""Exercise the sample on a dedicated, unlocked 720x1280 test emulator."""
import argparse
import os
from pathlib import Path
import subprocess
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("serial", help="Dedicated test emulator, e.g. emulator-5580")
parser.add_argument("abi", choices=["arm64-v8a", "x86_64"])
parser.add_argument("--apk-dir", type=Path, default=Path(__file__).resolve().parents[1] / "build")
args = parser.parse_args()
if not args.serial.startswith("emulator-"):
    parser.error("Use a test emulator. These tests install the sample and send taps.")
sdk = Path(os.environ.get("MOI_SDK", Path.home() / ".moi/sdk"))
build = Path(__file__).resolve().parents[1] / "build"
evidence = build / "checks" / args.abi
evidence.mkdir(parents=True, exist_ok=True)
package = "org.moi.scheme"
component = f"{package}/.MoiActivity"
device = [str(sdk / "android/platform-tools/adb.exe"), "-s", args.serial]


def adb(*command):
    return subprocess.check_output(device + list(command), timeout=60, encoding="utf-8",
                                   errors="replace").strip()


def screenshot(name):
    time.sleep(0.55)
    data = subprocess.check_output(device + ["exec-out", "screencap", "-p"], timeout=20)
    assert data.startswith(b"\x89PNG")
    (evidence / (name + ".png")).write_bytes(data)


def log():
    return "\n".join(line for line in adb("logcat", "-d", "--pid=" + pid).splitlines()
                     if "moi:" in line or "haptic requested" in line)


def expect(message, occurrences=1, timeout=12):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        if log().count(message) >= occurrences:
            return
        time.sleep(0.3)
    raise RuntimeError(f"Missing {message} #{occurrences}\n{log()}")


def start():
    assert "Status: ok" in adb("shell", "am", "start", "-W", "-n", component)


assert "720x1280" in adb("shell", "wm", "size")
abis = adb("shell", "getprop", "ro.product.cpu.abilist")
assert args.abi in abis.split(",")
report = [f"ABI list {abis}", "Page size " + adb("shell", "getconf", "PAGE_SIZE")]
print(adb("install", "-r", str(args.apk_dir / f"moi-{args.abi}.apk")), flush=True)
for attempt in range(3):
    adb("shell", "am", "force-stop", package)
    start()
    pid = adb("shell", "pidof", package)
    expect("moi: first frame", timeout=30)
    assert "before GC:" not in log() and "after GC:" not in log()
    assert ("tarm64le" if args.abi == "arm64-v8a" else "ta6le") in log()
    if attempt != 2:
        report.append(log())
    print(f"Cold launch {attempt + 1} OK, PID {pid}", flush=True)

screenshot("greeting")
adb("shell", "input", "tap", "360", "555")
expect("taps: 1")
expect("haptic requested")
for index in range(1, 6):
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    # SDL may hold the polling thread until the app returns.
    time.sleep(1.6)
    start()
    expect("moi: paused", index)
    expect("moi: resumed", index)
    print(f"Resume {index} OK", flush=True)

adb("shell", "input", "tap", "360", "555")
expect("taps: 2")
expect("haptic requested", 2)
screenshot("taps")
adb("shell", "input", "tap", "491", "1080")
expect("moi: motion")
screenshot("motion")
adb("shell", "input", "tap", "209", "1080")
expect("moi: hello")
assert pid == adb("shell", "pidof", package)
assert log().count("moi: taps:") == 2
assert "Unhandled Scheme error" not in log()
report.append(log())
(evidence / "run.log").write_text("\n".join(report) + "\n", encoding="utf-8")
print("PASS", evidence)
