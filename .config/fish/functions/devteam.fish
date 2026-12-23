function devteam
    set -l dir (pwd)

    for agent in B C
        set -l pane (herdr tab create --cwd "$dir" \
            | jq -r '.result.root_pane.pane_id')

        herdr pane run "$pane" pi
        sleep 2
        herdr pane run "$pane" "/agent $agent"
    end

    set -l pane (herdr tab create --cwd "$dir" --label glab-tui \
        | jq -r '.result.root_pane.pane_id')

    herdr pane run "$pane" glab-tui

    pi 'Agent A'
end
