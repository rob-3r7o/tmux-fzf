#!/usr/bin/env bash

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/.envs"
set -e

# Light blue for windows linked into more than one session
colorize_linked() {
    local target="$1" text="$2"
    if [[ "$(tmux display-message -p -t "$target" '#{window_linked}')" == "1" ]]; then
        printf '\033[94m%s\033[0m' "$text"
    else
        printf '%s' "$text"
    fi
}

list_favorite_windows() {
    local -a list_options=(-a)
    local -a regular_windows=()
    local -a favorite_windows=()
    local -a client_args=()
    local current_window=""
    local windows line target details order prev_session=""
    local sep=$'\033[90m──────────────────────────────\033[0m'

    if [[ -n "$TMUX_FZF_WINDOW_FILTER" ]]; then
        list_options=(-f "$TMUX_FZF_WINDOW_FILTER")
    fi

    if [[ -z "$TMUX_FZF_WINDOW_FORMAT" ]]; then
        windows=$(tmux list-windows "${list_options[@]}")
    else
        windows=$(tmux list-windows "${list_options[@]}" -F "#S:#{window_index}: $TMUX_FZF_WINDOW_FORMAT")
    fi

    if [[ -z "$TMUX_FZF_SWITCH_CURRENT" ]]; then
        [[ -n "$TMUX_FZF_CLIENT" ]] && client_args=(-c "$TMUX_FZF_CLIENT")
        current_window=$(tmux display-message -p "${client_args[@]}" '#S:#I')
    fi

    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        if [[ "$line" != *": "* ]]; then
            printf 'Unable to parse tmux window entry: %s\n' "$line" >&2
            return 1
        fi

        target="${line%%: *}"
        [[ "$target" == "$current_window" ]] && continue
        details="${line#"$target: "}"
        order=$(tmux display-message -p -t "$target" '#{@tmux_fzf_favorite_order}')
        if [[ "$order" =~ ^[0-9]+$ ]]; then
            favorite_windows+=("$order"$'\t'"$(colorize_linked "$target" "$target: ★ $details")")
        else
            if [[ -n "$prev_session" && "${target%%:*}" != "$prev_session" ]]; then
                regular_windows+=("$sep")
            fi
            prev_session="${target%%:*}"
            regular_windows+=("$(colorize_linked "$target" "$line")")
        fi
    done <<< "$windows"

    if ((${#favorite_windows[@]} > 0)); then
        printf '%s\n' "${favorite_windows[@]}" |
            sort -t $'\t' -k1,1n |
            cut -f2-
    fi
    if ((${#regular_windows[@]} > 0)); then
        ((${#favorite_windows[@]} > 0)) && printf '%s\n' "$sep"
        printf '%s\n' "${regular_windows[@]}"
    fi
    printf '[cancel]\n'
}

toggle_favorite_windows() {
    local entry target order counter window_id seen_id
    local -a seen_window_ids=()

    for entry in "$@"; do
        [[ "$entry" == "[cancel]" ]] && continue
        if [[ "$entry" != *": "* ]]; then
            printf 'Unable to parse tmux window entry: %s\n' "$entry" >&2
            return 1
        fi

        target="${entry%%: *}"
        window_id=$(tmux display-message -p -t "$target" '#{window_id}')
        for seen_id in "${seen_window_ids[@]}"; do
            [[ "$seen_id" == "$window_id" ]] && continue 2
        done
        seen_window_ids+=("$window_id")
        order=$(tmux display-message -p -t "$target" '#{@tmux_fzf_favorite_order}')
        if [[ "$order" =~ ^[0-9]+$ ]]; then
            tmux set-option -w -u -t "$target" @tmux_fzf_favorite_order
        else
            counter=$(tmux show-option -gqv @tmux_fzf_favorite_order_counter)
            [[ "$counter" =~ ^[0-9]+$ ]] || counter=0
            counter=$((counter + 1))
            tmux set-option -g @tmux_fzf_favorite_order_counter "$counter"
            tmux set-option -w -t "$target" @tmux_fzf_favorite_order "$counter"
        fi
    done
}

case "$1" in
    list)
        list_favorite_windows
        ;;
    toggle)
        shift
        toggle_favorite_windows "$@"
        ;;
    *)
        printf 'Usage: %s {list|toggle} [window entries...]\n' "$0" >&2
        exit 2
        ;;
esac
