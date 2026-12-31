# hc-scripts

What every homeCore repository shares: the CI and release workflows, and the
tooling that turns a folder of checkouts into one workspace.

```bash
# A fresh machine, from an empty folder:
git clone https://github.com/homeCore-io/hc-scripts
ln -s hc-scripts/workspace.toml workspace.toml
ln -s hc-scripts/Justfile.workspace Justfile
./hc-scripts/workspace-clone.sh     # every repo, where workspace.toml puts it
just check                          # fmt, clippy and tests, with CI's flags
```

Working on homeCore is covered in the docs:
https://homecore.io/docs/development/workspace

## The shared workflows

Every component repo calls these as `@main`, so **a change to them is live for
the whole org the moment it merges to `main`.** Work on `develop`, then PR to
`main`.

| Workflow | Used by |
|---|---|
| `.github/workflows/rust-ci.yml` | every Rust repo's `ci.yml`: fmt, clippy, test |
| `.github/workflows/rust-release.yml` | every Rust repo's `release.yml`: build, archive (plus any `extra_files`), the `hc-core` image, signed registry artifacts for plugins |
| `.github/workflows/node-ci.yml` | `hc-web-svelte`'s `ci.yml` and `release.yml` (typecheck, lint, format, test, build) |
| `.github/workflows/python-release.yml` | Python plugins' `release.yml`: a hermetic artifact a plugin runtime installs offline |
| `.github/workflows/node-release.yml` | Node.js plugins' `release.yml`: the plugin and its `node_modules`, pure JS, one file listed for every architecture |
| `.github/workflows/community-plugin-release.yml` | a third-party Rust plugin's `release.yml`, for the community plugins site |
| `.github/workflows/community-node-release.yml` | the same for a Node.js plugin (draft, never run) |
| `.github/workflows/community-python-release.yml` | the same for a Python plugin (draft, never run) |
| `.github/workflows/cleanup-containers.yml` | GHCR retention |

`node-ci.yml` is the TypeScript counterpart of `rust-ci.yml` and follows the
same rules below: the pinned toolchain, the `permissions` block, the
develop-red tracking issue. The web app publishes its own image from its own
`release.yml` (its `Dockerfile` lives in its repo, not in `homeCore-io/docker`).
`node-release.yml` is for plugins that run in a Node.js plugin runtime, not for
the app.
The app's https proxy, hc-proxy, is released apart from the app by its own
`proxy-release.yml` there, on a `hc-proxy-v*` tag.

`python-release.yml` builds against the Python SDK tag in its `sdk_ref` input.
Callers pass the tag their plugin was tested with: hc-plugins-py reads it from
the plugin's `pyproject.toml`, and hc-mcp names it in its `release.yml`. The
default (`v0.5.6`) is only a floor for a caller that passes none.
On a tag push it first checks that the tag's trailing `vX.Y.Z` equals the
plugin's `pyproject.toml` version and fails before building if not, the same
gate `rust-release.yml` applies to `Cargo.toml`.

`node-release.yml` runs `build-node-artifact.sh` and `smoke-node-artifact.sh`.
The plugin's `package.json` carries `"homecore": { "id", "name", "category",
"ui" }` and depends on `homecore-plugin-sdk`; its `package-lock.json` is what
gets installed (`npm ci --omit=dev --omit=optional --ignore-scripts`), and a
native addon anywhere in it fails the build, since one artifact serves every
CPU. The artifact is tested on the Node the registry would place it with,
the newest patch of `node_version` (default `24`).

**Community plugin workflows.** The three `community-*-release.yml` workflows
are for plugins that people outside homeCore publish in their own repos and
list in the community plugins site (`plugins.homecore.io`). On a `v*` tag each builds
the package with the same scripts the official plugins use, writes
`homecore-plugin.json` (the manifest the site reads) and creates a GitHub
Release in the author's repo, manifest last. They send nothing to homeCore's
registry and use no homeCore secret; the site finds the release by itself.
A run that is not a tag builds and stops. The Rust one is proven (`homeCore-io/hc-example-plugin` is released with
it). **The Node.js and Python ones are drafts that have never run on
GitHub**: each file's header says what to prove before an author is pointed at
it. The author's side is on the docs site, "Listing a plugin in
the community plugins site".

**A plugin's icon.** `icon` and `icon_dark` (optional; a path in the plugin's
folder, SVG or PNG) in `[package.metadata.homecore]`, `"homecore"` in
`package.json` or `[tool.homecore]`. All three release workflows call
`stage-icon.sh`, which packs the file as `icon.<ext>` / `icon-dark.<ext>`
(named in `plugin.toml`) and writes it beside the package as
`<id>-<version>-icon.<ext>`; the release uploads that and names it to the
registry (`about.icon_url`, `icon_sha256`, and the `icon_dark_` pair). The
build fails only on a plain mistake (no such file, too large). The rules
proper are the registry's and homeCore's, and an icon they refuse is left out
without failing anything. See core's `docs/plugin-development.md`.

## Workspace tooling

The homeCore workspace is a plain directory holding every repo at the path
`workspace.toml` gives it (`core/`, `clients/hc-web-svelte/`, `hc-scripts/`,
and so on). It is not a repository itself, so the files it needs at its root
live here:

| Here | At the workspace root | |
|---|---|---|
| `workspace.toml` | `workspace.toml` (symlink) | the repo list; `workspace-clone.sh` clones from it |
| `Justfile.workspace` | `Justfile` (symlink) | local checks, builds, the sandbox |
| `devenv/` | `devenv.nix`, `devenv.yaml`, `devenv.lock`, `.envrc` (copies) | the dev shell; see [`devenv/README.md`](devenv/README.md) |

```bash
ln -s hc-scripts/workspace.toml workspace.toml
ln -s hc-scripts/Justfile.workspace Justfile
```

### The Justfile

`just check` runs fmt, clippy and tests across core's cargo workspace (the
server, its crates, the Rust SDK and every Rust plugin) and `hc-tui`.
`just check-plugin <name>` checks one workspace member. Clippy runs with the
flags CI uses (`-D warnings -A clippy::type_complexity`), so green here means
green there.

`just sandbox` builds `homecore` and runs it on `<workspace>/sandbox/`, a
real home directory laid out like any install: config in
`sandbox/config/homecore.toml`, state in `sandbox/data/`. `sandbox-run` skips
the build; `sandbox-build` builds the whole workspace and runs
`sandbox/reinstall-plugins.sh`, which you provide. No `clean` recipe touches
`sandbox/`.

### deploy.sh

`deploy.sh` (or `just deploy-local`) builds from the workspace and installs a
prod-like tree to `/var/tmp/homeCore` or `--dest`. `homecore` and the plugins
are built in core's cargo workspace in one run, and the plugin list comes from
`core/Cargo.toml`'s members (less `hc-captest` and `hc-plugin-template`), so a
new plugin needs no edit here. The `hc-web-svelte` component builds the web
app with npm and installs it under `web/`; it is a Node server you start
yourself (the summary prints the command), and the usual way to run it is its
container. `--list` prints the components and `--dry-run` shows what would be
built and installed without doing either.

---

## Cutting a release: tag last, after CI is green

**Push the branch, watch the run, tag only when it is green.** Tagging is the
step that makes a mistake expensive, so it is the one to do last. To prove the
whole pipeline before committing to a version, run `release.yml` by
`workflow_dispatch` — it builds and archives without creating a Release.

**Local green is not CI green.** `rust-ci.yml` pins the toolchain to the version
the Dockerfiles ship (see *The toolchain is pinned, on purpose*, below) while a
dev machine tracks a newer stable, and clippy's lint set differs between them.
Two releases have been tagged off a commit whose CI then failed on exactly that:
`v0.1.66`, which had to be superseded by `v0.1.67` because its artifacts were
already published, and `v0.1.68`, which was recoverable only because the release
run was cancelled before it published anything. A published tag that changes
underneath somebody is worse than a wasted version number — so if artifacts are
out, fix forward.

### Every release gets notes

An entry in `homeCore-io.github.io/docs/release-notes.md`, written as part of
cutting it. That page is the operator-facing history and the only place a person
can read what changed without reading commits. A round containing nothing an
operator would notice still gets an entry saying so.

### There is no cross-repo tag ordering

This section used to say that `homeCore-io/docker` and
the retired Leptos web app had to be tagged *before* core or any plugin, and
that getting it wrong failed the release. **Both halves of that are now
historical.**

- **The Dockerfile moved in-repo.** A caller that sets `docker_context_dir`
  stages the recipe from its own repository, so the tag alone reproduces the
  image and `rust-release.yml` skips the `homeCore-io/docker` pre-flight
  entirely. Core does this (`docker_context_dir: docker`).
- **The WASM build is gone.** `rust-release.yml` no longer bakes a UI into
  `hc-core`; the UI is `hc-web-svelte`, with its own image and its own release.
- **Plugins publish no image at all** — they ship as signed registry artifacts
  (`publish_registry`), which involves neither repo. A plugin that carries its
  own screens (`<source_dir>/ui/package.json`) has them built (`npm ci && npm
  run build`, which must write `dist/manifest.json`) and packed into the same
  artifact as `ui/`, beside the program, with `ui = "ui"` in its `plugin.toml`;
  core installs the folder beside the binary and the plugin serves it.
  A plugin that owns MQTT topics outside `homecore/` (`topics = ["espresense"]`
  in `[package.metadata.homecore]`) gets the same line in its `plugin.toml`;
  the script refuses a branch that isn't one plain level or is `homecore`.

The evidence, if this is ever doubted again: neither repo carries a `v0.1.6x`
tag, and core `v0.1.63`–`v0.1.68` all shipped without one.

The legacy path still exists for a caller that leaves `docker_context_dir`
empty: the Dockerfile and entrypoints are then fetched from `homeCore-io/docker`
at `docker_repo_ref`, that ref is part of the build recipe, and the pre-flight
fails the release by name if the tag is missing — which is still better than
silently falling back to `develop` and publishing an artifact nobody can
reproduce. **No caller in this workspace is that caller:** `hc-tui` publishes no
image, and `hc-web-svelte` ships its own `Dockerfile` from its own repo.

### This does NOT apply to `develop`

Ordinary day-to-day pushes need no ceremony. Everything above is about pushing
a `v*` tag.

## Core's CI checks what a push changed

Core's `ci.yml` starts with a **Scope** job
(`core/.github/scripts/ci-scope.sh`) that decides what the push needs, and
says why in the run's summary:

| Scope | When | What runs |
|---|---|---|
| everything | anything outside single plugins changed, a pull request, or a run started by hand | fmt, clippy and every test |
| some plugins | nothing changed outside `plugins/hc-<name>/` since the last passing run (a version bump's one line in `Cargo.lock` counts as the plugin's) | fmt, then clippy and tests for those plugins |
| nothing Rust | only `*.md` or `sdk/ui/` changed | the plugin screens build |
| skip | a merge whose files are exactly the merged branch's, and CI passed there | nothing: it already passed |

The comparison is against the last commit on the branch that **passed**, so a
failed or cancelled run's changes are still checked by the next one. A newer
push to `develop` cancels the run before it; `main` is never cancelled.

**"Skip" is what makes a release merge quick.** `git merge --no-ff develop`
on `main` makes a commit with develop's exact files, so `main` goes green in
seconds when develop's run passed. The rule below is unchanged: tag after
`main` is green. If `main` holds anything develop does not, the files differ
and it is checked in full.

To check the whole workspace regardless: `gh workflow run ci.yml --ref develop`.

`rust-ci.yml` takes `packages` (check only these) and `nextest` (run the test
programs side by side with cargo-nextest, then the doc tests) for this. A
caller that passes neither runs as before.

## The server is compiled on main, before its tag

A server release is a sixteen-minute compile. It used to happen on the tag,
so the first attempt at the release build came after the tag existed.

Now core's `release.yml` also runs on pushes to `main`. When the push changes
the version in `homecore/Cargo.toml` (a release merge), its **prebuild** job
compiles `homecore` and `hc-cli` exactly as a release does and stores them
for that commit. The tag run finds them, skips compiling, and packs and
publishes: about five minutes instead of twenty-two.

- **Wait for the prebuild before tagging** if you want the short tag run. It
  is the run named Release on `main`, right after the merge.
- Tag early, or tag a commit `main` never built, and the tag run compiles as
  before. Nothing breaks; it is only slow.
- To build one by hand: `gh workflow run release.yml --ref main -f prebuild=true`.
- Nothing is published from `main`: no archive, no Release, no image.

In `rust-release.yml` this is `prebuild_only` (compile and store) and
`reuse_build` (use a stored build of this commit if there is one). The stored
build's name carries the target, the Rust version, the binaries and the
commit, so the two calls must agree on those.

## CI: the `permissions` block is not optional

Every caller's `ci.yml` must declare:

```yaml
permissions:
  contents: read
  issues: write
```

Both `rust-ci.yml` and `node-ci.yml` open and close a tracking issue when
`develop` goes red, and a called workflow can never hold more permissions than
its caller. The default workflow token is read-only, so without this the run dies
at **startup** — zero jobs, no annotation, and a red X that explains nothing. CI
was dead org-wide for weeks this way before anyone noticed, because `release.yml`
had its own `permissions` block and kept working, which made it look like a code
problem.

This binds on **every** caller, not just `ci.yml`. `hc-web-svelte`'s `release.yml` runs
CI as a gate before it publishes an image, so it must grant `issues: write`
alongside its `packages: write` — declare it at the workflow level, where it is
hard to miss, rather than on the calling job.

## The toolchain is pinned, on purpose

`rust-ci.yml` pins `rust_version` (matching the `rust:<ver>-alpine` digest the
Dockerfiles build from), so **CI compiles with the toolchain that actually
ships**. Do not pass `rust_version: "stable"` from a caller — that gates merges
on a compiler you never ship with, and turns CI red on Rust release day with no
code change.

`node-ci.yml` pins `node_version` (26) for the same reason. Keep it equal to the
`node:26-alpine` the web app's Dockerfile builds from, and bump the two
together, or CI is no longer testing what ships.

Each repo has a weekly `canary.yml` that runs the same checks against latest
stable, on `develop`, and gates nothing. A red canary means *stable moved*, not
*develop is broken* — read it as a preview of what the next pin bump will demand.
