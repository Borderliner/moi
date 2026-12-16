# The moi toolchain

The [architecture guide](architecture.md) follows the app at runtime. Here the entry point is [tools/moi.ss](../tools/moi.ss). The [CLI modules](../tools/cli/) handle project loading, package resolution, build planning, target selection and integration tests. Put new commands there so all hosts run the same implementation.

From a checkout, use `./moi` on Linux and macOS or `.\moi.cmd` on Windows. The installed command is `moi` everywhere. The Windows PowerShell entry point remains available for existing projects.

## Bootstrap

The launcher picks the host compiler under `MOI_SDK`, which defaults to `~/.moi/sdk`. The first source installation verifies the Chez 10.4.1 archive, builds Chez and compiles a small [host adapter](../tools/cli/host.c). Windows SDK archives include both binaries. Linux uses system zlib and libcrypto.so.3. macOS uses zlib and CommonCrypto. Windows uses the pinned Chez zlib sources and BCrypt.

After bootstrap the launcher runs [tools/moi.ss](../tools/moi.ss). The adapter provides direct argument-vector process creation, locks, digest and compression primitives. Platform choices, package formats, compilation, signing and cleanup belong to [the Scheme CLI](../tools/cli). It passes arguments to the platform toolchains directly. On Windows, the Visual Studio batch file supplies the C++ build environment. Android builds start Gradle through the JDK.

## Working on the CLI

- Add commands and argument checks in [options.ss](../tools/cli/options.ss) and dispatch in [main.ss](../tools/cli/main.ss). Keep help in [help.txt](../tools/cli/help.txt).
- Keep application paths relative to the caller and build outputs relative to the SDK. Validate paths before writing to generated directories. Use `scratch` for intermediate files.
- Keep package resolution separate from compilation. A build verifies existing pins without consulting the registry. Dependency edits validate a complete graph before atomically replacing the project file.
- Run `moi tools test-cli` for portable tooling checks, `moi test` for framework tests and `moi test <project>` for application suites. Use `moi check <project>` to compile the application without invoking a platform build.
- On Linux and macOS, `moi tools test-plugin` creates a native plugin, builds an application that uses it and runs the extracted release. Linux also supports `test-provider` and `test-tar`.

The CLI runs native code in developer-selected projects and plugins. Only build projects and install packages whose sources you trust. Signing credentials are read from the environment and removed before project compilation. The Android signer receives passwords through environment variables.
