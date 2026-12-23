#!/usr/bin/env bash
set -euo pipefail

while IFS= read -r -d '' file; do
  case "$file" in
    *.fish) fish -n "$file" ;;
    *.sh|*.bash|install-arch.sh|.bashrc|.local/bin/*|.config/hypr/bin/hypr-toggle-edp) bash -n "$file" ;;
    *.lua) luac -p "$file" ;;
    .config/zed/keymap.json|.config/zed/settings.json)
      # Zed accepts JSONC in these files (comments and trailing commas).
      ;;
    *.json)
      python -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$file"
      ;;
    *.toml)
      python -c 'import sys,tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$file"
      ;;
    *.yml|*.yaml)
      python -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1], encoding="utf-8"))' "$file"
      ;;
  esac
done < <(git ls-files -z)

# Exercise the real Stow package in an isolated HOME and target; never deploy into the runner HOME.
# --no-folding keeps target directories traversable so nested dangling links are checked.
repo_root=$(git rev-parse --show-toplevel)
test_home=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-stow.XXXXXX")
trap 'rm -rf "$test_home"' EXIT

if ! HOME="$test_home" stow --dir="$repo_root" --target="$test_home" --no-folding --simulate --verbose .; then
  echo "GNU Stow dry-run failed; check package conflicts and .stow-local-ignore." >&2
  exit 1
fi

if ! HOME="$test_home" stow --dir="$repo_root" --target="$test_home" --no-folding --verbose .; then
  echo "GNU Stow deployment into disposable HOME failed; check package layout and ignore rules." >&2
  exit 1
fi

while IFS= read -r -d '' link; do
  if [[ ! -e "$link" ]]; then
    echo "GNU Stow created a dangling link: ${link#"$test_home"/}" >&2
    exit 1
  fi
done < <(find "$test_home" -type l -print0)

echo "GNU Stow deployment passed in isolated HOME: no conflicts or dangling links."
