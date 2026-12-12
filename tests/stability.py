"""Measure the packaged demo and verify recovery from process death."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import statistics
import time

from device import Device, OUT, ROOT, wait_until


def measure(device, machine):
    device.adb("shell", "am", "force-stop", device.package)
    if device.pid():
        raise RuntimeError("The previous process is still alive")
    start = device.adb("shell", f"log -t MoiBench start; am start -W -n {device.component}")
    if "Status: ok" not in start or "LaunchState: COLD" not in start:
        raise RuntimeError(start)
    pid = wait_until(device.pid, "new PID")
    log = device.expect(pid, "moi: heap ready")
    if f"({machine})" not in log or "moi: starting Chez" not in log:
        raise RuntimeError(log)
    markers = device.adb("logcat", "-d", "-v", "epoch", "MoiBench:I", "*:S")
    t0 = float(re.findall(r"(\d+\.\d+)\s+.*MoiBench\s*: start", markers)[-1])
    ready = float(re.findall(r"(\d+\.\d+)\s+.*moi: heap ready", log)[-1])
    if ready < t0:
        raise RuntimeError("Invalid launch timestamps")
    time.sleep(1)
    memory = device.adb("shell", "dumpsys", "meminfo", "-s", pid)
    sample = dict(pid=pid, android_ms=int(re.search(r"TotalTime:\s*(\d+)", start)[1]),
                  scheme_ms=round((ready - t0) * 1000),
                  pss_kib=int(re.search(r"TOTAL PSS:\s*(\d+)", memory)[1]))
    print(sample, flush=True)
    return sample


def recover(device, pid, folder):
    device.adb("shell", "input", "tap", "360", "555")
    device.expect(pid, "moi: taps: 1")
    device.adb("shell", "input", "keyevent", "KEYCODE_HOME")
    wait_until(lambda: "moi: paused" in device.log(pid), "pause before process death")
    # am kill only terminates a process Android regards as safe to reclaim.
    def reclaim():
        device.adb("shell", "am", "kill", device.package)
        return not device.pid()
    wait_until(reclaim, "background process reclamation")
    new_pid = device.launch()
    if new_pid == pid:
        raise RuntimeError("Expected a fresh process")
    time.sleep(0.75)
    device.adb("shell", "input", "tap", "360", "555")
    device.expect(new_pid, "moi: taps: 1")
    # This row falls inside both Android 11's inset and Android 15's edge-to-edge tabs.
    device.adb("shell", "input", "tap", "491", "1080")
    device.expect(new_pid, "moi: motion")
    time.sleep(0.7)
    device.capture(folder / "motion-after-restart.png")
    device.adb("shell", "input", "tap", "209", "1080")
    log = device.expect(new_pid, "moi: hello")
    if device.pid() != new_pid or "Unhandled Scheme error" in log:
        raise RuntimeError(log)
    (folder / "restart.log").write_text(device.log(pid) + "\n" + log, encoding="utf-8")
    return new_pid


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial")
    parser.add_argument("abi", choices=["x86_64", "arm64-v8a"])
    parser.add_argument("--apk-dir", type=Path, default=ROOT / "build")
    parser.add_argument("--pages", type=int, choices=[4096, 16384], required=True)
    args = parser.parse_args()
    d = Device(args.serial)
    actual = int(d.adb("shell", "getconf", "PAGE_SIZE"))
    if actual != args.pages:
        raise RuntimeError(f"Expected {args.pages} byte pages, got {actual}")
    if args.abi not in d.adb("shell", "getprop", "ro.product.cpu.abilist").split(","):
        raise RuntimeError("Unsupported ABI on this device")
    apk = args.apk_dir / f"moi-{args.abi}.apk"
    folder = OUT / f"{d.name}-{args.abi}"
    folder.mkdir(parents=True, exist_ok=True)
    result = dict(avd=d.name, abi=args.abi, page_bytes=actual, scheme_marker="heap ready",
                  android=d.adb("shell", "getprop", "ro.build.version.release"),
                  apk_bytes=apk.stat().st_size, sha256=hashlib.sha256(apk.read_bytes()).hexdigest())
    print(result, flush=True)
    print(d.adb("install", "-r", "-d", str(apk)), flush=True)
    machine = "ta6le" if args.abi == "x86_64" else "tarm64le"
    samples = [measure(d, machine) for _ in range(5)]
    result["samples"] = samples
    result["medians"] = {k: statistics.median(s[k] for s in samples)
                         for k in ("android_ms", "scheme_ms", "pss_kib")}
    result["recreated_pid"] = recover(d, samples[-1]["pid"], folder)
    (folder / "results.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("PASS", result["medians"], "new PID", result["recreated_pid"])


if __name__ == "__main__":
    main()
