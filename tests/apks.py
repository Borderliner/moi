"""Check the signed demo APKs including every native library's 16 KiB alignment."""
import argparse
import hashlib
from pathlib import Path
import struct
import subprocess
import sys
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from moi import ANDROID, ROOT, env


def check_elf(image, expected_machine):
    if image[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", image, 18)[0] != expected_machine:
        raise ValueError("Unexpected ELF machine or encoding")
    offset = struct.unpack_from("<Q", image, 32)[0]
    size, count = struct.unpack_from("<HH", image, 54)
    loads = 0
    for i in range(count):
        kind, _, file_pos, addr, _, _, _, alignment = struct.unpack_from(
            "<IIQQQQQQ", image, offset + i * size)
        if kind == 1:  # PT_LOAD
            if alignment < 16384 or (addr - file_pos) % 16384:
                raise ValueError("LOAD segment does not support 16 KiB pages")
            loads += 1
    if not loads:
        raise ValueError("ELF library has no LOAD segments")


def check(apk, abi):
    tools = ANDROID / "build-tools/35.0.0"
    for command in ([tools / "apksigner.bat", "verify", apk],
                    [tools / "zipalign.exe", "-c", "-P", "16", "4", apk]):
        subprocess.run(command, env=env(), check=True)
    metadata = subprocess.check_output([tools / "aapt2.exe", "dump", "permissions", apk],
                                       encoding="utf-8")
    if "package: org.moi.scheme" not in metadata.splitlines() or "ACTIVITY_RECOGNITION" in metadata:
        raise RuntimeError(f"Unexpected package or test-only permission: {metadata}")
    with zipfile.ZipFile(apk) as bundle:
        libs = [name for name in bundle.namelist() if name.endswith(".so")]
        for required in ("libmain.so", "libSDL3.so"):
            bundle.getinfo(f"lib/{abi}/{required}")
        for lib in libs:
            if not lib.startswith(f"lib/{abi}/"):
                raise RuntimeError(f"Unexpected ABI in {lib}")
            check_elf(bundle.read(lib), {"arm64-v8a": 183, "x86_64": 62}[abi])
            print("16 KiB aligned", lib)
        for asset in ("app.boot", "petite.boot"):
            if not bundle.read(f"assets/{asset}"):
                raise RuntimeError("Empty boot image " + asset)
    print("PASS", apk.name, apk.stat().st_size, hashlib.sha256(apk.read_bytes()).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apk-dir", type=Path, default=ROOT / "build")
    options = parser.parse_args()
    for arch in ("arm64-v8a", "x86_64"):
        check(options.apk_dir / f"moi-{arch}.apk", arch)
