# Configuration validation

The `Validate shell scripts and configuration` GitHub Actions workflow runs on pushes
and pull requests. To reproduce it locally, use Fish 4, Lua, Python 3.11+, PyYAML,
and TOML support (`tomllib`):

```sh
while IFS= read -r -d '' file; do
  case "$file" in
    *.fish) fish -n "$file" ;;
    *.sh|*.bash|install-arch.sh|.bashrc|.local/bin/*|.config/hypr/bin/hypr-toggle-edp) bash -n "$file" ;;
    *.lua) luac -p "$file" ;;
    .config/zed/keymap.json|.config/zed/settings.json) : ;; # Zed JSONC
    *.json) python -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$file" ;;
    *.toml) python -c 'import sys,tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$file" ;;
    *.yml|*.yaml) python -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1], encoding="utf-8"))' "$file" ;;
  esac
done < <(git ls-files -z)
```

Only tracked files are checked. Zed's `keymap.json` and `settings.json` are excluded because Zed intentionally
accepts JSONC (comments and trailing commas); other `.json` files are strict JSON. Application-specific `.conf` and `.theme` formats have no universal
strict parser; Zsh scripts are also excluded because the workflow does not install
Zsh. The checks parse files only: they do not execute configuration scripts or
contact configured services.
