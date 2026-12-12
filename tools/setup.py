"""Fetch pinned Windows build tools into MOI_SDK. No machine-wide installs."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import tempfile

from moi import SDK

GOOGLE = "https://dl.google.com/android/repository/"
SDL = "https://github.com/libsdl-org/SDL/releases/download/release-3.4.22/"
# (URL, expected archive digest, install directory, strip first path component)
# Android's repository2 XML lists SHA-1 for the platform packages.
PACKAGES = [
    (GOOGLE + "platform-35_r02.zip",
     "0bb560a90a7a2cbd0dd8348224d518b638fe7949", "android/platforms/android-35", True),
    (GOOGLE + "build-tools_r35_windows.zip",
     "af059bb67cf7786f45ee0db85e2d24985df1b4b6", "android/build-tools/35.0.0", True),
    (GOOGLE + "platform-tools_r37.0.4-win.zip",
     "1f41bf0a29e264e62226a9800c7e5b7c0f2b39e8", "android/platform-tools", True),
    (GOOGLE + "cmake-3.22.1-windows.zip",
     "292778f32a7d5183e1c49c7897b870653f2d2c1b", "android/cmake/3.22.1", False),
    (GOOGLE + "android-ndk-r28c-windows.zip",
     "086bba43ff2f5eb0e387b15c8278bb4e0d89ba1d", "android/ndk/28.2.13676358", True),
    ("https://corretto.aws/downloads/resources/17.0.21.1.2/amazon-corretto-17.0.21.1.2-windows-x64-jdk.zip",
     "2c8f079d861a42574718085186dccd0a15376dd6922f6abd395b4be436d780c2", "jdk17.0.21_1", True),
    ("https://services.gradle.org/distributions/gradle-8.11.1-bin.zip",
     "f397b287023acdba1e9f6fc5ea72d22dd63669d59ed4a289a29b1a76eee151c6", "gradle-8.11.1", True),
    ("https://github.com/cisco/ChezScheme/releases/download/v10.4.1/csv10.4.1.tar.gz",
     "2e74952db7bc177f0c3602e2217a341ba677d733eec4cd7726418c3a4e1ef308", "csv10.4.1", True),
    (SDL + "SDL3-devel-3.4.22-VC.zip",
     "8e2abf2c6a0d91593b1cc9af6da5368f916da7fc8defae1bb1921247ba30954b", "SDL3-3.4.22", True),
    (SDL + "SDL3-devel-3.4.22-android.zip",
     "803fe14168ce74c638b16a1188d845e893cc52f934795af4cd934861907c3907", "SDL3-3.4.22/android", False),
]


def install(url, checksum, directory, strip):
    target = SDK / directory
    if target.exists():
        print("Keeping", target)
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    cache = SDK / "moi-cache"
    cache.mkdir(exist_ok=True)
    archive = cache / url.rsplit("/", 1)[1]
    if not archive.exists():
        part = cache / (archive.name + ".partial")
        subprocess.run(["curl.exe", "--fail", "--location", "--retry", "3",
                        "--output", str(part), url], check=True)
    else:
        part = archive
    with part.open("rb") as f:
        digest = hashlib.file_digest(f, "sha1" if len(checksum) == 40 else "sha256").hexdigest()
    if digest != checksum:
        raise SystemExit(f"Checksum mismatch for {part}, stopping before extraction.")
    if part != archive:
        part.rename(archive)
    with tempfile.TemporaryDirectory(dir=target.parent) as stage:
        flags = ["--strip-components", "1"] if strip else []
        extracted = Path(stage) / "package"
        extracted.mkdir()
        subprocess.run(["tar.exe", "-xf", str(archive), "-C", str(extracted), *flags], check=True)
        extracted.rename(target)
    print("Installed", target)


if __name__ == "__main__":
    if not all(shutil.which(exe) for exe in ("tar.exe", "curl.exe")):
        raise SystemExit("Run setup with Windows tar.exe and curl.exe on PATH")
    for package in PACKAGES:
        install(*package)
