# Configuration validation

The `Validate shell scripts and configuration` GitHub Actions workflow runs on pushes
and pull requests. Locally, run the same validator from the repository root:

```sh
bash .github/scripts/validate-config.sh
```

The validator parses only tracked files; it does not execute configuration scripts
or contact configured services. It checks Fish, Bash, Lua, strict JSON, TOML and YAML.
Zed's `keymap.json` and `settings.json` are excluded because Zed intentionally accepts
JSONC (comments and trailing commas); other `.json` files are strict JSON.
Application-specific `.conf` and `.theme` formats have no universal strict parser.
Zsh scripts are excluded because the workflow does not install Zsh.

The validator also runs GNU Stow's dry-run and deploys the package into a temporary
HOME/target using the repository's `.stow-local-ignore` rules. Stow runs with
`--no-folding` so deployed directories remain traversable when checking every
symlink, including nested links, for dangling targets. Both invocations set `HOME`
to the temporary target, so a runner's personal `.stowrc` cannot affect the check;
the real HOME is never used as a deployment target. Temporary files are removed on
success or failure. GNU Stow (`stow`) is required to run the validator locally.
