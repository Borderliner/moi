"""Exercise actual Android permission dialogs on the project's disposable AVDs."""
import argparse
import re
import time
import xml.etree.ElementTree as ET

from device import Device, OUT, wait_until
from probe import build_probe

PERMISSION = "android.permission.ACTIVITY_RECOGNITION"
PACKAGE = "org.moi.scheme.permission"


def reset(d):
    # Reset only the disposable fixture, never the main app. This also clears
    # "don't ask again" on images without the clear-permission-flags command.
    if "Success" not in d.adb("shell", "pm", "clear", PACKAGE):
        raise RuntimeError("Cannot reset the permission fixture")


def dialog(d):
    dump = d.adb("exec-out", "uiautomator", "dump", "/dev/tty")
    if "</hierarchy>" not in dump:
        return None
    tree = ET.fromstring(dump[:dump.index("</hierarchy>") + len("</hierarchy>")])
    labels = {n.get("resource-id", "").split("/")[-1]: n for n in tree.iter("node")
              if n.get("package") in ("com.android.permissioncontroller",
                                      "com.google.android.permissioncontroller")}
    if "permission_message" not in labels:
        return None
    prompt = labels["permission_message"].get("text", "").lower()
    if "moi" not in prompt or "physical activity" not in prompt:
        raise RuntimeError(f"Unexpected dialog: {prompt}")
    return labels


def choose(d, buttons, action):
    button = buttons["permission_" + action + "_button"]
    left, top, right, bottom = map(int, re.findall(r"\d+", button.get("bounds")))
    d.adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


def request(d, pid, number):
    d.adb("shell", "input", "tap", "360", "555")
    d.expect(pid, "moi: permission requested", number)
    return wait_until(lambda: dialog(d), "physical activity permission prompt")


def test(d):
    evidence = OUT / f"{d.name}-permission"
    evidence.mkdir(parents=True, exist_ok=True)
    reset(d)
    pid = d.launch()
    time.sleep(0.7)
    request(d, pid, 1)
    d.capture(evidence / "interrupted.png")
    d.adb("shell", "am", "force-stop", PACKAGE)
    wait_until(lambda: not d.pid(), "termination during permission request")
    # Android 11 can leave its permission controller as the only activity in
    # the task. Dismiss that specific prompt before launching the app again.
    if dialog(d):
        d.adb("shell", "input", "keyevent", "KEYCODE_BACK")
        wait_until(lambda: not dialog(d), "dismissal of the orphaned system prompt")
    fresh = d.launch()
    time.sleep(0.7)
    if pid == fresh or "permission result:" in d.log(fresh):
        raise RuntimeError("Unexpected callback after restart")
    print("PASS closed with dialog open and restarted without a stale callback", flush=True)
    for count, (choice, result) in enumerate([("deny", "denied"), ("allow", "granted")], 1):
        buttons = request(d, fresh, count)
        d.capture(evidence / (choice + ".png"))
        choose(d, buttons, choice)
        d.expect(fresh, "moi: permission result: " + result)
        granted = PERMISSION + ": granted=true" in d.adb("shell", "dumpsys", "package", PACKAGE)
        if granted != (result == "granted"):
            raise RuntimeError("OS and Scheme permission states disagree")
        print("PASS", result, flush=True)
    # Once granted the callback can arrive synchronously, without another dialog.
    d.adb("shell", "input", "tap", "360", "555")
    d.expect(fresh, "permission result: granted", 2)
    time.sleep(0.4)
    log = d.log(fresh)
    if log.count("permission result:") != 3:
        raise RuntimeError("Expected one callback per request")
    (evidence / "callbacks.log").write_text(log, encoding="utf-8")
    print("PASS already granted", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial")
    parser.add_argument("--reuse", action="store_true", help="Use a previously built permission APK")
    args = parser.parse_args()
    device = Device(args.serial, PACKAGE)
    apk = OUT / "permission-x86_64.apk" if args.reuse else build_probe("permission", "x86_64")
    print(device.adb("install", "-r", str(apk)))
    try:
        test(device)
    finally:
        reset(device)
