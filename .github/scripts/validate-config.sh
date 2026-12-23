#!/usr/bin/env bash
set -euo pipefail

if ! command -v git >/dev/null 2>&1; then
  echo "Git is required; install Git and run this validator inside a Git working tree." >&2
  exit 1
fi

repo_root=$(pwd -P)
while [[ ! -e "$repo_root/.git" ]]; do
  if [[ "$repo_root" == / ]]; then
    echo "A genuine Git working tree is required to validate tracked files." >&2
    exit 1
  fi
  repo_root=${repo_root%/*}
  [[ -n "$repo_root" ]] || repo_root=/
done

# actions/checkout writes safe.directory using a temporary HOME that is not the
# job container's /github/home. Trust only this checkout for each Git command.
if ! resolved_root=$(git -C "$repo_root" -c "safe.directory=$repo_root" rev-parse --show-toplevel); then
  echo "Git could not validate the working tree at '$repo_root'; see the Git diagnostic above." >&2
  exit 1
fi
if [[ "$resolved_root" != "$repo_root" ]]; then
  echo "Git resolved '$repo_root' to unexpected working tree '$resolved_root'." >&2
  exit 1
fi

validation_tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-validation.XXXXXX")
trap 'rm -rf "$validation_tmp"' EXIT
tracked_files="$validation_tmp/tracked-files"
if ! git -C "$repo_root" -c "safe.directory=$repo_root" ls-files -z > "$tracked_files"; then
  echo "Failed to enumerate tracked files with Git; validation cannot continue." >&2
  exit 1
fi

enumerated_files=0
parsed_files=0
skipped_files=0
while IFS= read -r -d '' file; do
  enumerated_files=$((enumerated_files + 1))
  case "$file" in
    *.fish)
      fish -n "$file"
      parsed_files=$((parsed_files + 1))
      ;;
    *.sh|*.bash|install-arch.sh|.bashrc|.local/bin/*|.config/hypr/bin/hypr-toggle-edp)
      bash -n "$file"
      parsed_files=$((parsed_files + 1))
      ;;
    *.lua)
      luac -p "$file"
      parsed_files=$((parsed_files + 1))
      ;;
    .config/zed/keymap.json|.config/zed/settings.json)
      # Zed accepts JSONC in these files (comments and trailing commas).
      skipped_files=$((skipped_files + 1))
      ;;
    *.json)
      python -c '
import json, sys

def reject_constant(value):
    raise ValueError(f"non-standard JSON constant: {value}")

with open(sys.argv[1], encoding="utf-8") as source:
    json.load(source, parse_constant=reject_constant)
' "$file"
      parsed_files=$((parsed_files + 1))
      ;;
    *.toml)
      python -c 'import sys,tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$file"
      parsed_files=$((parsed_files + 1))
      ;;
    *.yml|*.yaml)
      python -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1], encoding="utf-8"))' "$file"
      parsed_files=$((parsed_files + 1))
      ;;
    *)
      skipped_files=$((skipped_files + 1))
      ;;
  esac
done < "$tracked_files"

if (( enumerated_files == 0 )); then
  echo "Git reported no tracked files; refusing to claim validation succeeded." >&2
  exit 1
fi
if (( parsed_files == 0 )); then
  echo "No supported tracked files were parsed; refusing to claim validation succeeded." >&2
  exit 1
fi
printf 'Tracked-file validation: %d enumerated, %d parsed, %d skipped (unsupported formats or intentional JSONC).\n' \
  "$enumerated_files" "$parsed_files" "$skipped_files"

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
