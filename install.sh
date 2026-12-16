
#!/usr/bin/env bash

set -e

# ======================================
# DETECT FREE SPACE
# ======================================

get_free_space() {
    local disk="$1"
    local table_type

    table_type=$(parted -m -s "$disk" print 2>/dev/null | awk -F: 'NR==2 {print $6}' | tr -d ';')

    # Blank disk: treat the whole disk as free space
    if [[ "$table_type" == "unknown" || -z "$table_type" ]]; then
        local size_bytes
        local size_mib

        size_bytes=$(lsblk -bdno SIZE "$disk" | head -n1)
        size_mib=$((size_bytes / 1024 / 1024))

        if (( size_mib > 0 )); then
            echo "$disk|1|$size_mib|$size_mib|1"
        fi

        return
    fi

    # Existing partition table: find free regions
    parted -m -s "$disk" unit MiB print free 2>/dev/null |
        awk -F: '
            $5 ~ /^free/ {
                start=$2
                end=$3
                size=$4

                gsub(/MiB/, "", start)
                gsub(/MiB/, "", end)
                gsub(/MiB/, "", size)

                if (size > 0) {
                    print start "|" end "|" size
                }
            }
        ' |
        while IFS='|' read -r start end size; do
            echo "$disk|$start|$end|$size|0"
        done
}

# ======================================
# INSTALL PARTITION MENU
# ======================================

install_partisi() {
    local entries=()
    local disks=()

    local disk
    local entry

    mapfile -t disks < <(
        lsblk -dnpo NAME,TYPE |
            awk '$2 == "disk" {print $1}'
    )

    # Collect free space from all disks
    for disk in "${disks[@]}"; do
        while IFS= read -r entry; do
            [[ -n "$entry" ]] && entries+=("$entry")
        done < <(get_free_space "$disk")
    done

    if ((${#entries[@]} == 0)); then
        clear
        echo "No free space found."
        exit 1
    fi

    local selected=0
    local action_sel=0
    local key

    local total=${#entries[@]}

    tput civis 2>/dev/null || true

    while true; do
        clear

        echo "Select free space:"
        echo

        local i=0

        for entry in "${entries[@]}"; do
            IFS='|' read -r disk start end size init_gpt <<< "$entry"

            if (( i == selected )); then
                printf "> %s | Start: %s MiB | End: %s MiB | Size: %s MiB\n" \
                    "$disk" "$start" "$end" "$size"
            else
                printf "  %s | Start: %s MiB | End: %s MiB | Size: %s MiB\n" \
                    "$disk" "$start" "$end" "$size"
            fi

            ((i += 1))
        done

        echo
        echo

        if (( action_sel == 0 )); then
            printf " [Yes, install]     No, change it\n"
        else
            printf "  Yes, install     [No, change it]\n"
        fi

        echo
        echo "Use UP/DOWN to select free space."
        echo "Use LEFT/RIGHT to select action."
        echo "Press ENTER to confirm."

        IFS= read -rsn1 key

        if [[ "$key" == $'\x1b' ]]; then
            read -rsn2 -t 1 key || true

            case "$key" in
                '[A')
                    (( selected > 0 )) && ((selected -= 1))
                    ;;
                '[B')
                    (( selected < total - 1 )) && ((selected += 1))
                    ;;
                '[C')
                    action_sel=1
                    ;;
                '[D')
                    action_sel=0
                    ;;
            esac

        elif [[ -z "$key" ]]; then
            break
        fi
    done

    tput cnorm 2>/dev/null || true

    # ======================================
    # SAVE SELECTED FREE SPACE
    # ======================================

    IFS='|' read -r \
        target_disk \
        target_start \
        target_end \
        target_size \
        init_gpt <<< "${entries[$selected]}"

    export target_disk
    export target_start
    export target_end
    export target_size
    export init_gpt

    # ======================================
    # ACTION
    # ======================================

    if [[ "$action_sel" -eq 0 ]]; then

        # YES: Continue installation
        return 0

    else

        # NO: Abort installer
        clear

        echo
        echo "Installation aborted."
        echo
        echo "Installer has been cancelled."
        echo

        exit 0

    fi
}

# ======================================
# MAIN INSTALLER
# ======================================

main() {
    install_partisi

    # Continue to the next installer stage here.
    # Selected variables are available:
    # target_disk
    # target_start
    # target_end
    # target_size
    # init_gpt

    # Example:
    # install_next_stage
}

main "$@"
