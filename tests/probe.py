"""Build a test-only Android package, isolated from the demo's Gradle and boot assets."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from device import ROOT, OUT


def build_probe(name, abi):
    package = "org.moi.scheme." + name
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as work:
        project = Path(work)
        for folder in ("tools", "android", "native", "scheme"):
            shutil.copytree(ROOT / folder, project / folder,
                            ignore=shutil.ignore_patterns("build", ".cxx", ".gradle",
                                                         "__pycache__", "local.properties"))
        app = project / "android/app"
        gradle = app / "build.gradle"
        original = gradle.read_text(encoding="utf-8")
        marker = "applicationId 'org.moi.scheme'"
        if original.count(marker) != 1:
            raise RuntimeError("Cannot isolate the test application ID")
        gradle.write_text(original.replace(marker, f"applicationId '{package}'"), encoding="utf-8")
        if name == "permission":
            manifest = app / "src/debug/AndroidManifest.xml"
            manifest.parent.mkdir(exist_ok=True)
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '  <uses-permission android:name="android.permission.ACTIVITY_RECOGNITION"/>\n'
                '</manifest>\n', encoding="utf-8")
        subprocess.run([sys.executable, "tools/moi.py", "build", ROOT / f"tests/{name}.ss",
                        "--target", abi], cwd=project, check=True)
        apk = OUT / f"{name}-{abi}.apk"
        shutil.copyfile(project / "build" / f"moi-{abi}.apk", apk)
        return apk


if __name__ == "__main__":
    print(build_probe("permission", "x86_64"))
