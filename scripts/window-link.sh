#!/usr/bin/env bash
# Link the given window entries ("session:index: details") into the client's current session.

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/.envs"

if [[ "$1" == "unlink" ]]; then
    shift
    for entry in "$@"; do
        [[ "$entry" == *": "* ]] || continue
        # without -k tmux refuses to unlink a window's only link, so nothing gets killed
        tmux unlink-window -t "${entry%%: *}" 2>/dev/null
    done
    exit
fi

cur_ses=$(tmux display-message -p $TMUX_FZF_CLIENT_ARG '#{session_id}')
existing=$(tmux list-windows -t "$cur_ses" -F '#{window_id}')

count=0
for entry in "$@"; do
    [[ "$entry" == *": "* ]] || continue
    target="${entry%%: *}"
    wid=$(tmux display-message -p -t "$target" '#{window_id}' 2>/dev/null) || continue
    grep -qxF "$wid" <<<"$existing" && continue
    tmux link-window -s "$wid" -t "$cur_ses:" && count=$((count + 1))
done

tmux display-message "Linked $count window(s)"
