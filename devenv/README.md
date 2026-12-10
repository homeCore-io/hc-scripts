# devenv for the homeCore workspace

These files set up the development shell for the whole workspace: the pinned
Rust toolchain, Python 3.15 with uv, Node 26, the .NET 11 and 10 SDKs,
`just`, `gh` and the build
libraries. They belong at the workspace root (the directory that holds
`core/`, `clients/`, `hc-scripts/` and the rest), which is not a repository,
so they are kept here.

| File here | Goes to the workspace root as |
|---|---|
| `devenv.nix` | `devenv.nix` |
| `devenv.yaml` | `devenv.yaml` |
| `devenv.lock` | `devenv.lock` |
| `envrc` | `.envrc` |

`envrc` has no leading dot here so that direnv does not offer to load it
inside `hc-scripts/`.

## Setting it up

You need [devenv](https://devenv.sh) and, for the automatic shell,
[direnv](https://direnv.net). From the workspace root:

```bash
cp hc-scripts/devenv/devenv.nix hc-scripts/devenv/devenv.yaml hc-scripts/devenv/devenv.lock .
cp hc-scripts/devenv/envrc .envrc
direnv allow        # or run `devenv shell` by hand
```

The first load builds the toolchain and takes a while; later loads are quick.

Copies drift from this directory once you edit them. To pick up changes made
here, copy again; to share a change you made at the root, copy it back here
and commit it.

## What it sets

- `HOMECORE_HOME` is `<workspace>/sandbox` and `HOMECORE_CONFIG` is
  `<workspace>/sandbox/config/homecore.toml`, so a bare `homecore` run from
  anywhere in the shell uses the sandbox. That is the same home and config the
  workspace `Justfile`'s `sandbox` recipes pass on the command line.
- `core/target/debug` is put on `PATH`, so a fresh `cargo build` is the
  `homecore` you run.

The Rust version is pinned to the one CI uses (`rust_version` in
`.github/workflows/rust-ci.yml` and `rust-release.yml`). Bump them together.

`.devenv/` and `.direnv/` are caches; `just clean-env` removes both and the
next load rebuilds them.

## Python

The workspace's Python is chosen once, by `python = pkgs.python315;` at the
top of `devenv.nix`. uv is held to it (`UV_PYTHON`) and never downloads an
interpreter of its own.

Repos with their own `.venv` (`clients/hc-mcp`, `sdks/hc-plugin-sdk-py`,
listed in `pythonRepos`) are built with `py-sync`, which recreates each
`.venv` on the workspace Python and installs it the way CI does
(`uv pip install -e '.[dev]'`), leaving the tracked `uv.lock` files alone.
`py-sync clients/hc-mcp` does one. A `.venv` made with another Python stops
working once that Python leaves the shell, so the shell says when one needs
`py-sync`. To move to a new Python, change the one line and run `py-sync`.

## .NET

The .NET SDK (`sdks/hc-plugin-sdk-dotnet`) builds its library for net10.0 and
its tests for net11.0, so the shell combines the 11 and 10 SDKs, each with its
runtime. CI uses `setup-dotnet` 11.0.x; bump them and the csproj
`TargetFramework`s together. Telemetry and the first-run banner are off.
