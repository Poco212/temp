
#!/usr/bin/env bash
set -e

# ==========================================
# FORMAT SIZE
# ==========================================

format_size() {
    awk -v size="$1" 'BEGIN {
        printf "%.2f GB", size / 1024
    }'
}


# ==========================================
# INSTALL PARTITION
# ==========================================

install_partisi() {

    declare -a options=()
    declare -a disks=()
    declare -a starts=()
    declare -a ends=()
    declare -a sizes=()
    declare -a gpt_flags=()

    # ======================================
    # DETECT DISKS
    # ======================================

    while read -r disk; do

        [[ -z "$disk" ]] && continue

        pt=$(parted -s "$disk" print 2>/dev/null |
             awk -F': ' '/Partition Table:/ {print $2}')

        # Blank disk
        if [[ "$pt" == "unknown" ]]; then

            size=$(lsblk -bdno SIZE "$disk")
            size_mib=$((size / 1024 / 1024))

            options+=("$disk (Blank Disk - $(format_size "$size_mib"))")
            disks+=("$disk")
            starts+=("0")
            ends+=("$size_mib")
            sizes+=("$size_mib")
            gpt_flags+=("yes")

        # Existing partition table
        elif [[ -n "$pt" ]]; then

            while IFS='|' read -r start end size; do

                [[ -z "$size" ]] && continue

                options+=("$disk ($size free space)")
                disks+=("$disk")
                starts+=("$start")
                ends+=("$end")
                sizes+=("$size")
                gpt_flags+=("no")

            done < <(
                parted -m -s "$disk" unit MiB print free 2>/dev/null |
                awk -F: '
                    $5 ~ /^free/ {
                        gsub(/MiB/, "", $2)
                        gsub(/MiB/, "", $3)
                        gsub(/MiB/, "", $4)
                        print $2 "|" $3 "|" $4
                    }
                '
            )

        fi

    done < <(
        lsblk -dnpo NAME,TYPE |
        awk '$2=="disk" {print $1}'
    )


    # ======================================
    # CHECK FREE SPACE
    # ======================================

    if [[ ${#options[@]} -eq 0 ]]; then
        clear
        echo "No free space found!"
        return 1
    fi


    # ======================================
    # MENU NAVIGATION
    # ======================================

    local disk_sel=0
    local action_sel=0
    local key

    tput civis 2>/dev/null || true

    while true; do

        clear

        echo "Select target free space"
        echo

        for i in "${!options[@]}"; do

            if [[ $i -eq $disk_sel ]]; then
                echo "  > ${options[$i]}"
            else
                echo "    ${options[$i]}"
            fi

        done

        echo
        echo

        if [[ $action_sel -eq 0 ]]; then
            echo "  > Yes, install       No, change it"
        else
            echo "    Yes, install     > No, change it"
        fi

        echo
        echo "↑/↓ Select disk  •  ←/→ Select option  •  Enter"

        IFS= read -rsn1 key || {
            tput cnorm 2>/dev/null || true
            return 1
        }

        if [[ "$key" == $'\x1b' ]]; then

            IFS= read -rsn2 key

            case "$key" in
                '[A')
                    disk_sel=$(( (disk_sel - 1 + ${#options[@]}) % ${#options[@]} ))
                    ;;
                '[B')
                    disk_sel=$(( (disk_sel + 1) % ${#options[@]} ))
                    ;;
                '[D')
                    action_sel=0
                    ;;
                '[C')
                    action_sel=1
                    ;;
            esac

        elif [[ "$key" == "" ]]; then
            break
        fi

    done

    tput cnorm 2>/dev/null || true


    # ======================================
    # SELECTED DISK
    # ======================================

    target_disk="${disks[$disk_sel]}"
    target_start="${starts[$disk_sel]}"
    target_end="${ends[$disk_sel]}"
    target_size="${sizes[$disk_sel]}"
    init_gpt="${gpt_flags[$disk_sel]}"

    export target_disk
    export target_start
    export target_end
    export target_size
    export init_gpt


    # ======================================
    # ACTION
    # ======================================

    if [[ "$action_sel" -eq 0 ]]; then

        # YES: Continue to next script step
        return 0

    else

        # NO: Exit installer script
        clear
        exit 0

    fi
}


# ==========================================
# MAIN
# ==========================================

main() {
    install_partisi

    # Lanjutkan proses partitioning di sini
    # setelah user memilih Yes, install.
}

main
