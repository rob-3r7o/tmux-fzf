#!/usr/bin/env bash

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/.envs"
set -e

# Light blue for windows linked into more than one session
colorize_linked() {
    local target="$1" text="$2" linked="$3"
    if [[ "$target" == "$current_window" ]]; then
        printf '\033[91m%s\033[0m' "$text"
    elif [[ "$linked" == "1" ]]; then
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
    local -a window_lines=()
    local -a window_metadata=()
    local current_window=""
    local windows metadata line target details order prev_session=""
    local metadata_separator=$'\x1f'
    local metadata_line metadata_target metadata_values linked index
    local sep=$'\033[90m──────────────────────────────\033[0m'

    if [[ -n "$TMUX_FZF_WINDOW_FILTER" ]]; then
        list_options=(-f "$TMUX_FZF_WINDOW_FILTER")
    fi

    if [[ -z "$TMUX_FZF_WINDOW_FORMAT" ]]; then
        windows=$(tmux list-windows "${list_options[@]}")
    else
        windows=$(tmux list-windows "${list_options[@]}" -F "#S:#{window_index}: $TMUX_FZF_WINDOW_FORMAT")
    fi
    metadata=$(tmux list-windows "${list_options[@]}" -F "#S:#{window_index}${metadata_separator}#{@tmux_fzf_favorite_order}${metadata_separator}#{window_linked}")
    if [[ -n "$windows" ]]; then
        while IFS= read -r line; do
            window_lines+=("$line")
        done <<< "$windows"
    fi
    if [[ -n "$metadata" ]]; then
        while IFS= read -r line; do
            window_metadata+=("$line")
        done <<< "$metadata"
    fi
    if ((${#window_lines[@]} != ${#window_metadata[@]})); then
        printf 'Window list changed while loading favorites; try again.\n' >&2
        return 1
    fi

    [[ -n "$TMUX_FZF_CLIENT" ]] && client_args=(-c "$TMUX_FZF_CLIENT")
    current_window=$(tmux display-message -p "${client_args[@]}" '#S:#I')

    for ((index = 0; index < ${#window_lines[@]}; index++)); do
        line="${window_lines[index]}"
        [[ -z "$line" ]] && continue
        if [[ "$line" != *": "* ]]; then
            printf 'Unable to parse tmux window entry: %s\n' "$line" >&2
            return 1
        fi

        target="${line%%: *}"
        details="${line#"$target: "}"
        metadata_line="${window_metadata[index]}"
        metadata_target="${metadata_line%%"$metadata_separator"*}"
        if [[ "$metadata_target" != "$target" ]]; then
            printf 'Window list changed while loading favorites; try again.\n' >&2
            return 1
        fi
        metadata_values="${metadata_line#*"$metadata_separator"}"
        order="${metadata_values%%"$metadata_separator"*}"
        linked="${metadata_values#*"$metadata_separator"}"
        if [[ "$order" =~ ^[0-9]+$ ]]; then
            favorite_windows+=("$order"$'\t'"$(colorize_linked "$target" "$target: ★ $details" "$linked")")
        else
            if [[ -n "$prev_session" && "${target%%:*}" != "$prev_session" ]]; then
                regular_windows+=("$sep")
            fi
            prev_session="${target%%:*}"
            regular_windows+=("$(colorize_linked "$target" "$line" "$linked")")
        fi
    done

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
