#!/usr/bin/env bash
# stage-icon.sh — Put a plugin's icon into its package and beside its artifact.
#
# A plugin may declare an icon and one for dark themes: `icon` / `icon_dark` in
# [package.metadata.homecore] (Rust), "homecore" in package.json (Node) or
# [tool.homecore] in pyproject.toml (Python), a path inside the plugin's folder.
# The release workflows and build scripts call this once per icon. It
#
#   - copies the file into the package's staging folder as icon.<ext> or
#     icon-dark.<ext>, the name plugin.toml gives it, and
#   - copies it beside the artifact as <asset-prefix>-icon.<ext> or
#     <asset-prefix>-icon-dark.<ext>, the release asset the registry fetches,
#
# and prints the staged name (icon.svg). <ext> is svg or png, told from the
# file's bytes, never its name.
#
# Only the cheap rules are checked here, so a release fails early on a plain
# mistake: the file is there, inside the plugin's folder, and no larger than an
# icon may be (PNG 200 KB, SVG 100 KB). The full rules (docs/plugin-development.md
# in core) are applied by the registry when it lists the icon and by homeCore
# when it installs the package; an icon they refuse is left out, and the plugin
# is listed and installed without it.
#
# Usage: stage-icon.sh <plugin-dir> <declared-path> <stage-dir> <icon|icon-dark> <out-dir> <asset-prefix>
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
[[ $# -eq 6 ]] || die "usage: stage-icon.sh <plugin-dir> <declared-path> <stage-dir> <icon|icon-dark> <out-dir> <asset-prefix>"
PLUGIN_DIR="$1"; DECLARED="$2"; STAGE="$3"; STEM="$4"; OUT_DIR="$5"; PREFIX="$6"
[[ "$STEM" == icon || "$STEM" == icon-dark ]] || die "the fourth argument is icon or icon-dark, not $STEM"
[[ -n "$DECLARED" && "$DECLARED" != /* && "$DECLARED" != *..* ]] \
  || die "$STEM: \`$DECLARED\` must be a path inside the plugin's folder"
SRC="$PLUGIN_DIR/$DECLARED"
[[ -f "$SRC" && ! -L "$SRC" ]] || die "$STEM: $DECLARED is declared but is not a file in $PLUGIN_DIR"

if [[ "$(head -c 8 "$SRC" | od -An -tx1 | tr -d ' \n')" == "89504e470d0a1a0a" ]]; then
  EXT=png; MAX=$((200 * 1024))
else
  EXT=svg; MAX=$((100 * 1024))
  grep -qi '<svg' "$SRC" || die "$STEM: $DECLARED is neither a PNG nor an SVG"
fi
SIZE="$(wc -c < "$SRC" | tr -d ' ')"
(( SIZE <= MAX )) || die "$STEM: $DECLARED is $((SIZE / 1024)) KB; a ${EXT^^} icon is at most $((MAX / 1024)) KB"

mkdir -p "$STAGE" "$OUT_DIR"
install -m644 "$SRC" "$STAGE/$STEM.$EXT"
install -m644 "$SRC" "$OUT_DIR/$PREFIX-$STEM.$EXT"
echo "$STEM.$EXT"
