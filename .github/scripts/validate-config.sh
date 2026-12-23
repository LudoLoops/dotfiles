#!/usr/bin/env bash
set -euo pipefail

if ! command -v git >/dev/null 2>&1; then
  echo "Git is required; install Git and run this validator inside a Git working tree." >&2
  exit 1
fi

if ! repo_root=$(git rev-parse --show-toplevel 2>/dev/null); then
  echo "A genuine Git working tree is required to validate tracked files." >&2
  exit 1
fi
if [[ ! -d "$repo_root/.git" && ! -f "$repo_root/.git" ]]; then
  echo "Git did not identify a working tree with repository metadata." >&2
  exit 1
fi

validation_tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-validation.XXXXXX")
trap 'rm -rf "$validation_tmp"' EXIT
tracked_files="$validation_tmp/tracked-files"
if ! git -C "$repo_root" ls-files -z > "$tracked_files"; then
  echo "Failed to enumerate tracked files with Git; validation cannot continue." >&2
  exit 1
fi

validated_files=0
while IFS= read -r -d '' file; do
  validated_files=$((validated_files + 1))
  case "$file" in
    *.fish) fish -n "$file" ;;
    *.sh|*.bash|install-arch.sh|.bashrc|.local/bin/*|.config/hypr/bin/hypr-toggle-edp) bash -n "$file" ;;
    *.lua) luac -p "$file" ;;
    .config/zed/keymap.json|.config/zed/settings.json)
      # Zed accepts JSONC in these files (comments and trailing commas).
      ;;
    *.json)
      python -c '
import json, sys

def reject_constant(value):
    raise ValueError(f"non-standard JSON constant: {value}")

with open(sys.argv[1], encoding="utf-8") as source:
    json.load(source, parse_constant=reject_constant)
' "$file"
      ;;
    *.toml)
      python -c 'import sys,tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$file"
      ;;
    *.yml|*.yaml)
      python -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1], encoding="utf-8"))' "$file"
      ;;
  esac
done < "$tracked_files"

if (( validated_files == 0 )); then
  echo "Git reported no tracked files; refusing to claim validation succeeded." >&2
  exit 1
fi
printf 'Validated %d tracked files.\n' "$validated_files"

# Exercise the real Stow package in an isolated HOME and target; never deploy into the runner HOME.
# --no-folding keeps target directories traversable so nested dangling links are checked.
test_home="$validation_tmp/stow-home"
mkdir -p "$test_home"

if ! HOME="$test_home" stow --dir="$repo_root" --target="$test_home" --no-folding --simulate --verbose .; then
  echo "GNU Stow dry-run failed; check package conflicts and .stow-local-ignore." >&2
  exit 1
fi

if ! HOME="$test_home" stow --dir="$repo_root" --target="$test_home" --no-folding --verbose .; then
  echo "GNU Stow deployment into disposable HOME failed; check package layout and ignore rules." >&2
  exit 1
fi

symlinks="$validation_tmp/deployed-symlinks"
if ! find "$test_home" -type l -print0 > "$symlinks"; then
  echo "Failed to inspect deployed symlinks under the temporary Stow target." >&2
  exit 1
fi

while IFS= read -r -d '' link; do
  if [[ ! -e "$link" ]]; then
    echo "GNU Stow created a dangling link: ${link#"$test_home"/}" >&2
    exit 1
  fi
done < "$symlinks"

echo "GNU Stow deployment passed in isolated HOME: no conflicts or dangling links."
