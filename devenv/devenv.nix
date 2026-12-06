{ pkgs, config, ... }:

let
  # The one place the workspace's Python is chosen. Bumping it is all it
  # takes: uv is held to it below, and `py-sync` rebuilds every repo's .venv
  # on it (the shell says when one was made with another).
  python = pkgs.python315;

  # Repos with a Python project and a .venv of their own, from the root.
  pythonRepos = [
    "clients/hc-mcp"
    "sdks/hc-plugin-sdk-py"
  ];
in
{
  packages = with pkgs; [
    gh
    just
    jq
    curl
    unzip
    cmake
    pkg-config
    openssl
  ];

  # Pinned to the toolchain CI and the release builds use (hc-scripts'
  # rust-ci.yml / rust-release.yml `rust_version`), so a local clippy run sees
  # the same lints CI does. Bump all of them together.
  languages.rust = {
    enable = true;
    channel = "stable";
    version = "1.100.0";
  };

  # Python plugins and the Python SDK. 3.15 is the minor python-release.yml
  # builds plugins for by default, and the newest the registry ships an
  # interpreter for (homeCore-io/interpreters). Bump them together.
  languages.python = {
    enable = true;
    package = python;
    uv.enable = true;
  };

  # Rebuild each Python repo's .venv on the workspace Python, the way CI
  # installs (`uv pip install -e '.[dev]'`), so the tracked uv.lock files are
  # left alone. `py-sync` does them all; `py-sync clients/hc-mcp` just one.
  scripts.py-sync.exec = ''
    set -eu
    cd "$DEVENV_ROOT"
    repos="''${*:-${toString pythonRepos}}"
    for repo in $repos; do
      echo "== $repo"
      # --python names the venv: with UV_PYTHON set, uv pip would otherwise
      # install into the (read-only) Nix interpreter itself.
      (cd "$repo" && uv venv --clear --quiet .venv \
        && uv pip install --quiet --python .venv/bin/python -e '.[dev]')
      echo "   $("$repo/.venv/bin/python" --version)"
    done
  '';

  # The web app (hc-web-svelte) and the JS SDK. Node 26 (LTS) matches the
  # node:26-alpine image the app builds from and node-ci.yml's pin.
  languages.javascript = {
    enable = true;
    package = pkgs.nodejs_26;
  };

  # The .NET SDK (hc-plugin-sdk-dotnet). Its library targets net10.0 and its
  # tests net11.0, and CI builds with setup-dotnet 11.0.x; both SDKs are
  # combined so each target has its own runtime and targeting pack. Bump with
  # dotnet-ci.yml's `dotnet-version` and the csproj TargetFrameworks.
  languages.dotnet = {
    enable = true;
    package = with pkgs.dotnetCorePackages; combinePackages [ sdk_11_0 sdk_10_0 ];
  };

  # --home > HOMECORE_HOME > cwd, per core/homecore/src/main.rs. Anchor both to
  # the workspace root so entering the shell from core/ or clients/ still points
  # at sandbox/ rather than the subdirectory. The config sits where core looks
  # under any home, config/homecore.toml; HOMECORE_CONFIG outranks that default,
  # so it must name the same file.
  env = {
    HOMECORE_HOME = "${config.devenv.root}/sandbox";
    HOMECORE_CONFIG = "${config.devenv.root}/sandbox/config/homecore.toml";
    # uv uses the workspace Python and never fetches one of its own, so a
    # .venv always runs on what this shell has.
    UV_PYTHON = "${python}/bin/python3";
    UV_PYTHON_DOWNLOADS = "never";
    # No usage reports to Microsoft, and no first-run banner on every shell.
    DOTNET_CLI_TELEMETRY_OPTOUT = "1";
    DOTNET_NOLOGO = "1";
  };

  enterShell = ''
    export PATH="$DEVENV_ROOT/core/target/debug:$PATH"

    echo "homeCore dev environment ready"
    echo "  rust: $(rustc --version)"
    echo "  node: $(node --version)"
    echo "  python: $(python --version)"
    echo "  dotnet: $(dotnet --version)"

    # A .venv made with another Python breaks once that one is gone.
    want="${python.pythonVersion}"
    for repo in ${toString pythonRepos}; do
      cfg="$DEVENV_ROOT/$repo/.venv/pyvenv.cfg"
      have=$(sed -n 's/^version_info *= *\([0-9]*\.[0-9]*\).*/\1/p; s/^version *= *\([0-9]*\.[0-9]*\).*/\1/p' "$cfg" 2>/dev/null | head -1)
      if [ "$have" != "$want" ]; then
        echo "  $repo/.venv is ''${have:-missing}, not Python $want: run py-sync"
      fi
    done
  '';
}
