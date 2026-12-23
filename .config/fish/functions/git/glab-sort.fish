function glab-sort --description 'Sort open GitLab issues by numeric roadmap label'
    argparse 'n/dry-run' 'h/help' -- $argv; or return 2
    if set -q _flag_help
        echo 'Usage: glab-sort [--dry-run] [group/project]'
        return 0
    end
    if test (count $argv) -gt 1
        echo 'Expected at most one project path' >&2
        return 2
    end
    for dep in glab jq
        command -q $dep; or begin
            echo "Missing dependency: $dep" >&2
            return 1
        end
    end
    set -l project $argv[1]
    if test -z "$project"
        set project (command glab repo view -F json | command jq -er '.path_with_namespace')
        or return 1
    end
    set -l encoded (printf '%s' "$project" | command jq -sRr @uri)
    set -l pages (command glab api --hostname gitlab.com --paginate "projects/$encoded/issues?state=opened&per_page=100")
    or return 1
    set -l ordered (printf '%s\n' $pages | command jq -sr '
        add // [] | map(. + {step: ([.labels[] | select(test("^[0-9]+$")) | tonumber] | min)})
        | map(select(.step != null)) | sort_by(.step, .iid)
        | .[] | [.iid, .id, .step, .title] | @tsv')
    or return 1
    set -l previous
    # GitLab boards display the reverse of the reorder API direction.
    for entry in $ordered
        set -l fields (string split -m 3 \t -- "$entry")
        set -l iid $fields[1]
        printf '#%s [%s] %s\n' $iid $fields[3] $fields[4]
        if not set -q _flag_dry_run; and test -n "$previous"
            command glab api --hostname gitlab.com -X PUT "projects/$encoded/issues/$iid/reorder" -F move_before_id=$previous >/dev/null
            or return 1
        end
        set previous $fields[2]
    end
end
