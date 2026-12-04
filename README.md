# cl-stack-systems

Manifest repo for **third-party / unmodified** source-only OCI publish into
`ghcr.io/egao1980/cl-systems`.

Publish is **convention-only**: `imports/<name>/qlfile` + shared `publish.yml` /
`scripts/publish-import.lisp` — **no** per-package publish scripts.

**First-party `egao1980/<repo>` packages publish from the owning repo**
(`publish-checkout.yml` or the native reusable workflow). GHCR package write is
tied to the owning GitHub repo — `cl-stack-systems` cannot push those packages
(`permission_denied: write_package`).

Packages with native overlays stay in their own repos and use cl-repository’s
reusable native publish workflow.

Each import is an isolated unit under `imports/<name>/qlfile` so CI never co-loads
incompatible dependency graphs.

## Layout

```text
imports/
  <name>/qlfile     # usually one github/git root pin
```

Example:

```text
# imports/alexandria/qlfile
github alexandria/alexandria v1.4
```

## Adding an import

```bash
./scripts/add-import.sh alexandria/alexandria v1.4
# → imports/alexandria/qlfile
```

Or hand-write `imports/<name>/qlfile`. Prefer pinned tags/SHAs.

Optional sibling files: `system` (ASDF system to publish), `version` (OCI tag when
the .asd has no `:version`), `provides` (one system per line), `root` (clone-relative
directory to pack instead of the .asd's own, e.g. `.` for `slynk`, whose
`slynk/slynk.asd` loads `../contrib/`).

### Imports that share a checkout

Several imports can pin one repository (`cffi` and `cffi-grovel` both pin
`cffi/cffi`). The packager pushes the version tag into the repository of every
name an image provides, so two imports that provide each other's names
overwrite each other's tags (#96: `cffi:0.24.1` held the cffi-grovel image).
`scripts/shared-checkout.lisp` keeps them apart: no import provides a sibling's
name, the import named after the repository (`cffi`) provides the checkout's
other systems (`cffi-toolchain`, …), and every other import provides only its
own system. `sbcl --script scripts/test-shared-checkout.lisp` checks the rule
against `imports/`.

### When to use this vs a fork / native repo

| Situation | Action |
|-----------|--------|
| Unmodified third-party (source-only) | Add import here |
| First-party egao1980 (Lisp-only) | Publish from that repo (`publish-checkout.yml`) — **not** here |
| Patches only (still source-only) | Fork to `egao1980`, publish from the fork (or import the fork pin here only if you will never own the GHCR package under the fork) |
| Native overlays / grovel / CFFI libs | Own repo + cl-repository native publish workflow |

**Exclusive:** never import upstream `owner/X` while also keeping a workspace fork of `X`.

## CI

`.github/workflows/publish.yml` discovers `imports/*/qlfile` and publishes each in a
separate matrix job (`fail-fast: false`).

```bash
# manual: one import
gh workflow run publish.yml -f import=alexandria
```

## Local publish

Requires SBCL, Quicklisp, git, oras, and `cl-repository-packager` under
`~/.local/share/cl-systems/` (same as other egao1980 publish workflows).

```bash
export OCI_REGISTRY=ghcr.io
export OCI_NAMESPACE=egao1980/cl-systems
export GITHUB_ACTOR=egao1980
export GITHUB_TOKEN=…   # packages:write
export PKG_QLFILE=imports/alexandria/qlfile
sbcl --non-interactive --load scripts/publish-import.lisp
```
