"""Verify that a failing Scheme draw callback reaches Android's log."""
import argparse
import re
import time

from device import Device, OUT, wait_until
from probe import build_probe

PACKAGE = "org.moi.scheme.failure"


def test(d, apk):
    print(d.adb("install", "-r", str(apk)))
    packages = d.adb("shell", "pm", "list", "packages", "-U", PACKAGE)
    uid = re.search(r"^package:" + re.escape(PACKAGE) + r" uid:(\d+)$", packages, re.M)[1]
    # The activity may finish before adb can query its PID.
    since = d.adb("shell", "date", "+%s.%3N")
    d.adb("shell", "am", "start", "-W", "-n", d.component)

    def log():
        return d.adb("logcat", "-d", "-T", since, "--uid=" + uid, "-v", "epoch",
                     "SDL/APP:V", "AndroidRuntime:E", "libc:F", "*:S")

    wait_until(lambda: "draw probe failed" in log(), "Scheme failure diagnostic")
    time.sleep(1)
    output = log()
    if (output.count("Unhandled Scheme error") != 1 or "after GC: 42" not in output
            or "FATAL EXCEPTION" in output or "Fatal signal" in output):
        raise RuntimeError(output)
    (OUT / f"{d.name}-diagnostics.log").write_text(output, encoding="utf-8")
    print("PASS Scheme draw error reached logcat once")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial")
    args = parser.parse_args()
    device = Device(args.serial, PACKAGE)
    test(device, build_probe("failure", "x86_64"))
