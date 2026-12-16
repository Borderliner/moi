## Choose a download

**Try the apps** with one archive for your device. Each includes all @count@ [examples](@repo@/tree/v@version@/examples) and a README. Try Daybreak for task planning, Folio for notes or Sona with your own music and videos. You can also download just the robot demo.

| Device | All @count@ apps | Robot only | Getting started |
| --- | --- | --- | --- |
| Windows x64 | [ZIP](@assets@/moi-examples-windows-x64.zip) | [ZIP](@assets@/moi-windows-x64.zip) | Extract first. Keep each EXE with its DLLs and assets. |
| Linux x64 | [tar.gz](@assets@/moi-examples-linux-x64.tar.gz) | [tar.gz](@assets@/moi-linux-x64.tar.gz) | Extract with `tar -xzf`. Check [system libraries](@repo@/blob/v@version@/docs/linux.md#media-playback) for Sona. |
| Mac with Apple silicon | [ZIP](@assets@/moi-examples-macos-arm64.zip) | [ZIP](@assets@/moi-macos-arm64.zip) | For M-series Macs. |
| Intel Mac | [ZIP](@assets@/moi-examples-macos-x64.zip) | [ZIP](@assets@/moi-macos-x64.zip) | Both Mac downloads are ad-hoc signed, without Developer ID or notarization. |
| Android ARM64 | [ZIP](@assets@/moi-examples-android-arm64-v8a.zip) | [APK](@assets@/moi-arm64-v8a.apk) | Most phones and tablets. Extract and install only the APKs you want. |
| Android x86-64 | [ZIP](@assets@/moi-examples-android-x86_64.zip) | [APK](@assets@/moi-x86_64.apk) | For x86-64 Android emulators. |

**Build your own app** with the [one-line SDK installer](@repo@/blob/v@version@/README.md#installation). It downloads the toolchain for your platform. For editor support, get [VS Code](@assets@/moi-language-@editor@.vsix) or [Zed](@assets@/moi-zed-@editor@.zip) and follow [editor setup](@repo@/blob/v@version@/docs/editors.md).

<details>
<summary>Legacy Android upgrades, installer files and checksums</summary>

| File | When you need it |
| --- | --- |
| Legacy [ARM64](@assets@/moi-legacy-arm64-v8a.apk) · [x86-64](@assets@/moi-legacy-x86_64.apk) | Only for a robot demo originally installed with the 0.1.1–0.7.0 signing key. Choose the same architecture and key for upgrades. |
| [moi-source.zip](@assets@/moi-source.zip) | Versioned SDK sources used by the installer. GitHub also generates two source archives automatically. |
| [moi-sdk-windows-x64.zip](@assets@/moi-sdk-windows-x64.zip) | Prebuilt Chez toolchain and cache used by the Windows installer. |
| [registry-v1.json](@assets@/registry-v1.json) | Package versions, supported targets and checksums used by the CLI. |
| [SHA256SUMS.txt](@assets@/SHA256SUMS.txt) · [signature](@assets@/SHA256SUMS.txt.asc) | SHA-256 checksums of the downloads and a detached OpenPGP signature for that list. |
| [CHANGELOG.md](@assets@/CHANGELOG.md) | Changes by SDK version. |

</details>
