
#!/usr/bin/env bash

WALLPAPER_DIR="$HOME/Videos/Wallpapers"
SCRIPT_DIR="$HOME/File/Script/mpvpaper"
MPVPAPER_SCRIPT="$SCRIPT_DIR/mpvpaper.sh"
SORT_FILE="$SCRIPT_DIR/mpvpaper-startup.sort"

UWU_SHELL="${UWU_SHELL:-${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/scripts/UwU-shell}"

# Get MP4 files ordered by modification time (newest first)
get_videos() {
    find "$WALLPAPER_DIR" -maxdepth 1 -type f -iname '*.mp4' \
        -printf '%T@ %f\n' |
        sort -nr |
        cut -d ' ' -f 2-
}

# Get the latest modified video
get_latest_video() {
    get_videos | head -n 1
}

# Create priority file if it does not exist
init_sort_file() {
    if [[ ! -f "$SORT_FILE" ]]; then
        local latest
        latest=$(get_latest_video)

        if [[ -n "$latest" ]]; then
            printf '%s\n' "$latest" > "$SORT_FILE"
        else
            touch "$SORT_FILE"
        fi
    fi
}

# Select the first existing video from priority list
get_priority_video() {
    local video

    while IFS= read -r video; do
        [[ -z "$video" ]] && continue

        if [[ -f "$WALLPAPER_DIR/$video" && ! -L "$WALLPAPER_DIR/$video" ]]; then
            printf '%s\n' "$WALLPAPER_DIR/$video"
            return 0
        fi
    done < "$SORT_FILE"

    return 1
}

# Run wallpaper
run_wallpaper() {
    init_sort_file

    if [[ ! -f "$MPVPAPER_SCRIPT" ]]; then
        echo "Error: mpvpaper.sh not found"
        exit 1
    fi

    local video_path

    video_path=$(get_priority_video)

    # Fallback to latest modified video
    if [[ -z "$video_path" ]]; then
        local latest
        latest=$(get_latest_video)

        if [[ -z "$latest" ]]; then
            echo "Error: No MP4 video found"
            exit 1
        fi

        video_path="$WALLPAPER_DIR/$latest"
    fi

    exec bash "$MPVPAPER_SCRIPT" videoplay "$video_path"
}

# Open UwU Shell menu
open_menu() {
    init_sort_file

    if [[ ! -x "$UWU_SHELL" ]]; then
        echo "Error: UwU Shell not found or not executable: $UWU_SHELL"
        exit 1
    fi

    mapfile -t videos < <(get_videos)

    if [[ ${#videos[@]} -eq 0 ]]; then
        echo "Error: No MP4 video found"
        exit 1
    fi

    local selected

    selected=$(
        printf '%s\n' "${videos[@]}" |
        "$UWU_SHELL" --dmenu --prompt "Select wallpaper" --no-custom
    ) || return 0

    [[ -z "$selected" ]] && return 0

    # Verify selection
    if [[ ! -f "$WALLPAPER_DIR/$selected" || -L "$WALLPAPER_DIR/$selected" ]]; then
        echo "Error: Selected video does not exist"
        exit 1
    fi

    # Build priority position menu
    local -a positions=()
    local i

    for ((i = 1; i <= ${#videos[@]}; i++)); do
        positions+=("$i")
    done

    local position

    position=$(
        printf '%s\n' "${positions[@]}" |
        "$UWU_SHELL" --dmenu --prompt "Priority position" --no-custom
    ) || return 0

    [[ -z "$position" ]] && return 0

    if [[ ! "$position" =~ ^[0-9]+$ ]] ||
       (( position < 1 || position > ${#videos[@]} )); then
        echo "Error: Invalid priority position"
        exit 1
    fi

    # Read current priority list
    local -a current=()
    local entry

    while IFS= read -r entry; do
        [[ -z "$entry" ]] && continue

        # Keep only existing MP4 files
        if [[ -f "$WALLPAPER_DIR/$entry" && ! -L "$WALLPAPER_DIR/$entry" ]]; then
            current+=("$entry")
        fi
    done < "$SORT_FILE"

    # Add missing videos to the end
    for entry in "${videos[@]}"; do
        local found=0

        for selected_entry in "${current[@]}"; do
            if [[ "$selected_entry" == "$entry" ]]; then
                found=1
                break
            fi
        done

        if (( found == 0 )); then
            current+=("$entry")
        fi
    done

    # Remove selected video from current list
    local -a reordered=()

    for entry in "${current[@]}"; do
        [[ "$entry" == "$selected" ]] && continue
        reordered+=("$entry")
    done

    # Insert selected video at requested position
    reordered=(
        "${reordered[@]:0:position-1}"
        "$selected"
        "${reordered[@]:position-1}"
    )

    # Save priority list
    printf '%s\n' "${reordered[@]}" > "$SORT_FILE"

    echo "Priority updated:"
    cat "$SORT_FILE"
}

# Arguments
case "${1:-menu}" in
    run)
        run_wallpaper
        ;;
    menu)
        open_menu
        ;;
    *)
        echo "Usage: $0 [run]"
        exit 1
        ;;
esac
