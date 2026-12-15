# Contributing and running a registry

An author can [publish a package](../docs/plugins.md) on any HTTPS host. A registry is one static UTF-8 JSON file. It can cover a single project, an organization or a public catalog.

## Submit a package

1. Choose an unused namespace. Include the manifest, README, license and trusted source. Specify exact versions for requirements. Document the imports, available targets, SDK range, lifecycle, permission use and third-party terms.
2. Run `moi publish my-package --output out` and test the resulting ZIP in a fresh project on every advertised target. Check the digest in the sidecar. Upload the archive to a versioned HTTPS URL. Keep an existing release immutable.
3. Submit an entry to the [public registry](https://github.com/moi-meta/moi-registry#contribute) in a pull request. The SDK refreshes its local snapshot at release time. Include source and documentation links that identify the exact revision. For third-party submissions use the public archive URL and SHA-256. Reserve `sdk:name` for versioned sources distributed inside moi. An independent registry can list your release immediately.
4. Include platform test results and describe compatibility changes. Never reuse a name and version for different bytes. For a new release, retain the previous entries, pins and artifacts. Reviewers should reproduce the archive, inspect the source and verify the license and any binary dependencies before merging.

## Schema 1

Use `{"schema": 1, "packages": [...]}`. Each entry contains all fields shown in the [live example](registry-v1.json).

| Fields | Meaning |
| --- | --- |
| `name`, `version` | Package namespace and exact SemVer identity. Each pair is unique. |
| `summary`, `license` | Short, plain description and license identifier or terms. |
| `documentation`, `repository` | HTTPS links for users and reviewers. |
| `sdk` | Numeric `min` inclusive and `before` exclusive. Both are three-component versions. |
| `targets` | Nonempty subset of `windows-x64`, `linux-x64`, `android-arm64-v8a`, `android-x86_64`. |
| `requires` | Map of exact dependency versions matching the manifest, or `{}`. Include all dependencies in the same index. |
| `source`, `sha256` | HTTPS ZIP and lowercase SHA-256 of that file. A local index can use an adjacent `name-version.zip`. Bundled sources use `sdk:name` and the SDK source digest. |

The CLI limits the index to 4 MiB and dependency graphs to 256 packages and 64 levels. It checks dependency declarations against the archive and rejects cycles. Android permission and runtime declarations remain in the native manifest. Review those before importing the package.

## Test and host the index

```sh
moi search --registry ./registry-v1.json
moi info my-package@1.0.0 --registry ./registry-v1.json --json
moi new TestApp
moi add my-package --registry ./registry-v1.json --project TestApp
moi deps TestApp --target arm64-v8a
```

A local index can sit beside its ZIPs during testing. For remote use, provide HTTPS archive URLs and host the JSON at a stable HTTPS address. Pass `--registry https://example.org/registry-v1.json` to search, info, add and update, or set `MOI_REGISTRY`. The flag overrides the environment, which overrides the SDK catalog. The CLI uses one index per command. Use the same selection when updating. There is no implicit fallback to another registry.

Treat an index like a source of executable code. A digest checks that the downloaded bytes match a pin. It cannot establish the trustworthiness of a new publisher. Inspect the changes to `moi.json`, including new indirect dependencies, before committing. Keep private credentials outside URLs and manifests.
