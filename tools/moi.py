"""Build moi on Windows x64. No changes to the user's PATH or SDK settings."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build"
SDK = Path(os.environ.get("MOI_SDK", Path.home() / "Lab/SDK")).resolve()
ANDROID = SDK / "android"
CHEZ = SDK / "csv10.4.1"
HOST = CHEZ / "ta6nt/bin/ta6nt/scheme.exe"
SDL = SDK / "SDL3-3.4.22"
JDK = SDK / "jdk17.0.21_1"
CMAKE = ANDROID / "cmake/3.22.1/bin"
ADB = ANDROID / "platform-tools/adb.exe"
MACHINES = {"arm64-v8a": "tarm64le", "x86_64": "ta6le", "windows": "ta6nt"}


def env():
    return dict(os.environ, JAVA_HOME=str(JDK), ANDROID_HOME=str(ANDROID),
                ANDROID_SDK_ROOT=str(ANDROID), MOI_SDK=str(SDK),
                GRADLE_USER_HOME=str(SDK / "gradle-home"),
                PATH=os.pathsep.join(map(str, (JDK / "bin", CMAKE, os.environ["PATH"]))))


def run(*args, cwd=ROOT, environ=None):
    subprocess.run(list(map(str, args)), cwd=cwd, env=environ or env(), check=True)


def doctor():
    paths = [CHEZ / "build.bat", SDL / "android/SDL3-3.4.22.aar", SDL / "lib/x64/SDL3.dll",
             JDK / "bin/javac.exe", ANDROID / "platforms/android-35/android.jar",
             ANDROID / "build-tools/35.0.0/apksigner.bat", ANDROID / "ndk/28.2.13676358/source.properties",
             CMAKE / "cmake.exe", CMAKE / "ninja.exe", ADB]
    for path in paths:
        print("OK     " if path.is_file() else "MISSING", path, flush=True)
    if not all(path.is_file() for path in paths):
        raise SystemExit("Install the missing SDK components. See README.md.")
    vs_environment()
    run(JDK / "bin/java.exe", "-version")
    run(CMAKE / "cmake.exe", "--version")
    run(ADB, "devices", "-l")


def vs_environment():
    result = subprocess.check_output(
        ["cmd.exe", "/d", "/c", r"call c\vs.bat x86_amd64 >nul && set"],
        env=env(), cwd=CHEZ, text=True, errors="replace")
    values = {k.upper(): v for line in result.splitlines() if "=" in line and not line.startswith("=")
              for k, v in [line.split("=", 1)]}
    if not shutil.which("cl.exe", path=values["PATH"]):
        raise SystemExit("Visual Studio's x64 C++ tools were not found.")
    return values


def prepare(target):
    if not HOST.exists() or not (CHEZ / "ta6nt/boot/ta6nt/scheme.boot").exists():
        run("cmd.exe", "/d", "/c", "build.bat ta6nt /only", cwd=CHEZ)
    machine = MACHINES[target]
    if target == "windows":
        return CHEZ / "ta6nt/boot/ta6nt", "host"
    boot = CHEZ / "boot" / machine
    patch = CHEZ / f"xc-{machine}/s/xpatch"
    if not all(f.is_file() for f in (patch, boot / "petite.boot", boot / "scheme.h", boot / "equates.h")):
        run(CHEZ / "zuo.exe", ".", "bootquick", machine, cwd=CHEZ, environ=vs_environment())
    return boot, patch


def compile_app(target, source):
    boot, patch = prepare(target)
    work = OUT / target
    assets = work / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    unit = work / "program.ss"
    unit.write_bytes((ROOT / "scheme/moi.ss").read_bytes() + b"\n" + source.read_bytes())
    run(HOST, "--script", ROOT / "tools/compile.ss", patch, unit, work / "program.so", assets / "app.boot")
    shutil.copyfile(boot / "petite.boot", assets / "petite.boot")
    notices = [CHEZ / "NOTICE", CHEZ / "LICENSE", SDL / "LICENSE.txt",
               CHEZ / "lz4/lib/LICENSE", CHEZ / "zlib/LICENSE"]
    (assets / "NOTICES.txt").write_bytes(b"\n\n".join(f.read_bytes() for f in notices))
    return assets


def build(target, source):
    assets = compile_app(target, source)
    if target == "windows":
        native = OUT / "windows/native"
        vs = vs_environment()
        run(CMAKE / "cmake.exe", "-S", ROOT / "native", "-B", native, "-G", "Ninja",
            "-DCMAKE_BUILD_TYPE=Release", f"-DCHEZ_ROOT={CHEZ.as_posix()}",
            f"-DSDL3_DIR={SDL.as_posix()}/cmake", environ=vs)
        run(CMAKE / "cmake.exe", "--build", native, environ=vs)
        for filename in ("app.boot", "petite.boot", "NOTICES.txt"):
            shutil.copyfile(assets / filename, native / filename)
        output = native / "moi.exe"
        with zipfile.ZipFile(OUT / "moi-windows-x64.zip", "w", zipfile.ZIP_DEFLATED) as bundle:
            for name in ("moi.exe", "SDL3.dll", "csv1041.dll", "app.boot", "petite.boot", "NOTICES.txt"):
                bundle.write(native / name, name)
    else:
        gradle = SDK / "gradle-8.11.1/bin/gradle.bat"
        if not gradle.exists():
            gradle = ROOT / "android/gradlew.bat"
        run(gradle, "-p", ROOT / "android", f"-Pabi={target}", ":app:assembleDebug", "--console=plain")
        apk = ROOT / "android/app/build/outputs/apk/debug/app-debug.apk"
        with zipfile.ZipFile(apk) as z:
            for name in ("app.boot", "petite.boot"):
                if z.read(f"assets/{name}") != (assets / name).read_bytes():
                    raise RuntimeError(f"Stale {name} in APK")
            for lib in ("libmain.so", "libSDL3.so"):
                z.getinfo(f"lib/{target}/{lib}")
        run(ANDROID / "build-tools/35.0.0/apksigner.bat", "verify", apk)
        run(ANDROID / "build-tools/35.0.0/zipalign.exe", "-c", "-P", "16", "4", apk)
        output = OUT / f"moi-{target}.apk"
        shutil.copyfile(apk, output)
    print("Built", output, flush=True)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["doctor", "prepare", "build", "run", "new"])
    parser.add_argument("file", type=Path, nargs="?")
    parser.add_argument("--target", choices=MACHINES, default="arm64-v8a")
    parser.add_argument("--serial", help="adb device for run")
    args = parser.parse_args()
    if args.command == "doctor":
        doctor()
    elif args.command == "new":
        if not args.file:
            parser.error("Provide the new Scheme file's path")
        args.file.parent.mkdir(parents=True, exist_ok=True)
        with args.file.open("x", encoding="utf-8") as f:
            f.write((ROOT / "examples/minimal.ss").read_text(encoding="utf-8"))
    elif args.command == "prepare":
        print(prepare(args.target))
    else:
        source = (args.file or ROOT / "examples/hello.ss").resolve()
        output = build(args.target, source)
        if args.command == "run":
            if args.target == "windows":
                run(output, cwd=output.parent)
            else:
                flags = ["-s", args.serial] if args.serial else []
                run(ADB, *flags, "install", "-r", output)
                run(ADB, *flags, "shell", "am", "start", "-W", "-n", "org.moi.scheme/.MoiActivity")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as e:
        sys.exit(e.returncode)
