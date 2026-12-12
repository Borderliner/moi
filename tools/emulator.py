"""Prepare or start a dedicated Android test emulator."""
import argparse
import subprocess
from moi import ANDROID, ROOT, env


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("abi", choices=["x86_64", "arm64-v8a", "16k"])
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--headless", action="store_true")
    args = parser.parse_args()
    api = 30
    if args.abi == "16k":
        name, port, tag = "moi16k", "5584", "google_apis_ps16k"
        api = 35
    elif args.abi == "x86_64":
        name, port, tag = "moi30", "5580", "default"
    else:
        # This Google APIs image includes Android's ARM64 translation layer.
        name, port, tag = "moiarm", "5582", "google_apis"
    subprocess.run(["pwsh", "-NoProfile", "-File", ROOT / "tools/setup.ps1",
                    "-Emulator", name], check=True)
    image = f"system-images/android-{api}/{tag}/x86_64"
    user = ANDROID / "moi-user"
    avds = ANDROID / "avd"
    avd = avds / (name + ".avd")
    user.mkdir(exist_ok=True)
    avd.mkdir(parents=True, exist_ok=True)
    index = avds / (name + ".ini")
    config = avd / "config.ini"
    if not index.exists():
        index.write_text(f"avd.ini.encoding=UTF-8\npath={avd}\ntarget=android-{api}\n", encoding="utf-8")
    if not config.exists():
        config.write_text(f"""AvdId={name}
avd.ini.displayname={name}
abi.type=x86_64
hw.cpu.arch=x86_64
hw.cpu.ncore=2
hw.ramSize={3072 if api == 35 else 2048}
hw.lcd.height=1280
hw.lcd.width=720
hw.lcd.density=320
hw.keyboard=yes
hw.accelerometer=yes
hw.gpu.enabled=yes
hw.gpu.mode=swiftshader
hw.camera.back=none
hw.camera.front=none
hw.audioInput=no
hw.mainKeys=no
image.sysdir.1={image}/
tag.id={tag}
disk.dataPartition.size={4096 if api == 35 else 2048}M
showDeviceFrame=no
vm.heapSize=256
""", encoding="utf-8")
    print(f"{name} uses emulator-{port}", flush=True)
    if not args.prepare_only:
        settings = dict(env(), ANDROID_AVD_HOME=str(avds), ANDROID_USER_HOME=str(user),
                        ANDROID_EMULATOR_HOME=str(user))
        subprocess.run([ANDROID / "emulator/emulator.exe", "-avd", name, "-port", port,
                        "-no-audio", "-no-snapshot", "-gpu", "swiftshader", "-no-boot-anim",
                        "-no-metrics", *(["-no-window"] if args.headless else [])],
                       env=settings, check=True)


if __name__ == "__main__":
    main()
