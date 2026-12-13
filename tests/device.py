"""ADB utilities for isolated moi emulators. Never target a connected phone."""
import os
from pathlib import Path
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/stability"
SDK = Path(os.environ.get("MOI_SDK", Path.home() / ".moi/sdk"))
ADB = SDK / "android/platform-tools/adb.exe"


def wait_until(check, description, timeout=30):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        value = check()
        if value:
            return value
        time.sleep(0.35)
    raise RuntimeError(f"Timed out waiting for {description}")


class Device:
    def __init__(self, serial, package="org.moi.scheme"):
        if not re.fullmatch(r"emulator-\d+", serial):
            raise ValueError("A dedicated test emulator is required")
        self.cmd = [str(ADB), "-s", serial]
        self.package = package
        self.component = package + "/org.moi.scheme.MoiActivity"
        self.name = self.adb("emu", "avd", "name").splitlines()[0].strip()
        if self.name not in ("moi30", "moiarm", "moi16k"):
            raise ValueError(f"Use a dedicated moi emulator, got {self.name}")
        if self.adb("shell", "getprop", "sys.boot_completed") != "1":
            raise RuntimeError("Wait for Android to finish booting")
        if "720x1280" not in self.adb("shell", "wm", "size"):
            raise RuntimeError("This test uses the project's 720x1280 profile")

    def adb(self, *args):
        return subprocess.check_output(self.cmd + list(args), timeout=90, encoding="utf-8",
                                       errors="replace").strip()

    def pid(self):
        return self.adb("shell", "pidof " + self.package + " || true")

    def log(self, pid):
        return self.adb("logcat", "-d", "--pid=" + pid, "-v", "epoch",
                        "SDL/APP:V", "Moi:V", "AndroidRuntime:E", "*:S")

    def expect(self, pid, message, count=1):
        def check():
            log = self.log(pid)
            if log.count(message) >= count:
                return log
            if self.pid() != pid:
                raise RuntimeError(f"Process {pid} died waiting for {message}\n{log[-1400:]}")
        return wait_until(check, message, 60)

    def launch(self):
        result = self.adb("shell", "am", "start", "-W", "-a", "android.intent.action.MAIN",
                          "-c", "android.intent.category.LAUNCHER", "-f", "0x10200000",
                          "-n", self.component)
        if "Status: ok" not in result:
            raise RuntimeError(result)
        pid = wait_until(self.pid, "process")
        self.expect(pid, "moi: heap ready")
        return pid

    def capture(self, path):
        data = subprocess.check_output(self.cmd + ["exec-out", "screencap", "-p"], timeout=30)
        if not data.startswith(b"\x89PNG"):
            raise RuntimeError("Screen capture failed")
        path.write_bytes(data)
