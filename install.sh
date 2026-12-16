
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

    while true; do

        declare -a options=()
        declare -a disks=()
        declare -a starts=()
        declare -a ends=()
        declare -a sizes=()
        declare -a gpt_flags=()

        # ==================================
        # DETECT DISKS
        # ==================================

        while read -r disk; do

            [[ -z "$disk" ]] && continue

            pt=$(parted -s "$disk" print 2>/dev/null |
                 awk -F': ' '/Partition Table:/ {print $2}')

            # Blank disk
            if [[ "$pt" == "unknown" ]]; then

                size=$(lsblk -bdno SIZE "$disk")
                size_mib=$((size / 1024 / 1024))

                options+=(
                    "$disk (Blank Disk - $(format_size "$size_mib"))"
                )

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


        # ==================================
        # CHECK FREE SPACE
        # ==================================

        if [[ ${#options[@]} -eq 0 ]]; then

            clear
            echo "No free space found!"
            echo
            read -rp "Press Enter to continue..."

            return 0
        fi


        # ==================================
        # MENU NAVIGATION
        # ==================================

        disk_sel=0
        action_sel=0

        tput civis 2>/dev/null || true

        while true; do

            clear

            echo "Select target free space"
            echo

            # Free space options
            for i in "${!options[@]}"; do

                if [[ $i -eq $disk_sel ]]; then
                    echo "  > ${options[$i]}"
                else
                    echo "    ${options[$i]}"
                fi

            done

            echo
            echo

            # Yes / No options
            if [[ $action_sel -eq 0 ]]; then
                echo "  > Yes, install       No, change it"
            else
                echo "    Yes, install     > No, change it"
            fi

            echo
            echo "↑/↓ Select disk  •  ←/→ Select option  •  Enter"

            IFS= read -rsn1 key || break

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


        # ==================================
        # SELECTED DISK INFORMATION
        # ==================================

        target_disk="${disks[$disk_sel]}"
        target_start="${starts[$disk_sel]}"
        target_end="${ends[$disk_sel]}"
        target_size="${sizes[$disk_sel]}"
        init_gpt="${gpt_flags[$disk_sel]}"


        # ==================================
        # ACTION
        # ==================================

        if [[ "$action_sel" -eq 0 ]]; then

            # YES, INSTALL

            export target_disk
            export target_start
            export target_end
            export target_size
            export init_gpt

            clear

            echo "Installation selected!"
            echo
            echo "Disk       : $target_disk"
            echo "Start      : $target_start MiB"
            echo "End        : $target_end MiB"
            echo "Free space : $(format_size "$target_size")"
            echo "Initialize : $init_gpt"
            echo

            # Continue to partitioning
            break

        else

            # NO, CHANGE IT
            # Return to free space selection

            continue

        fi

    done
}


# ==========================================
# MAIN
# ==========================================

main() {
    install_partisi
}

main
