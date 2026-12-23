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
