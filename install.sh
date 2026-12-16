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
# CUSTOM ARROW MENU
# ==========================================

select_menu_arrow() {
    local -n opts=$1
    local sel=0 key
    local count=${#opts[@]}

    [[ $count -eq 0 ]] && return 1

    tput civis 2>/dev/null || true

    while true; do
        clear

        echo "Select target free space"
        echo

        for i in "${!opts[@]}"; do
            if [[ $i -eq $sel ]]; then
                echo "  > ${opts[$i]}"
            else
                echo "    ${opts[$i]}"
            fi
        done

        echo
        echo "↑/↓ Navigate • Enter Select"

        IFS= read -rsn1 key || break

        if [[ "$key" == $'\x1b' ]]; then
            IFS= read -rsn2 key

            case "$key" in
                '[A')
                    sel=$(( (sel - 1 + count) % count ))
                    ;;
                '[B')
                    sel=$(( (sel + 1) % count ))
                    ;;
            esac

        elif [[ "$key" == "" ]]; then
            break
        fi
    done

    tput cnorm 2>/dev/null || true

    MENU_CHOICE=$sel
}


# ==========================================
# HORIZONTAL YES / NO MENU
# ==========================================

select_confirm() {
    local sel=0 key

    tput civis 2>/dev/null || true

    while true; do
        clear

        echo "Confirm installation"
        echo
        echo "Disk       : $target_disk"
        echo "Free space : $(format_size "$target_size")"
        echo
        echo "  Start    : ${target_start} MiB"
        echo "  End      : ${target_end} MiB"
        echo
        echo -n "  "

        if [[ $sel -eq 0 ]]; then
            echo "> Yes, install       No, change it"
        else
            echo "  Yes, install     > No, change it"
        fi

        echo
        echo "←/→ Navigate • Enter Select"

        IFS= read -rsn1 key || break

        if [[ "$key" == $'\x1b' ]]; then
            IFS= read -rsn2 key

            case "$key" in
                '[D') sel=0 ;;
                '[C') sel=1 ;;
            esac

        elif [[ "$key" == "" ]]; then
            break
        fi
    done

    tput cnorm 2>/dev/null || true

    return "$sel"
}


# ==========================================
# DETECT FREE SPACE
# ==========================================

install_partisi() {

    while true; do

        declare -a options=()
        declare -a disks=()
        declare -a starts=()
        declare -a ends=()
        declare -a sizes=()
        declare -a gpt_flags=()

        # Detect physical disks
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

            # Disk with partition table
            elif [[ -n "$pt" ]]; then

                while IFS='|' read -r start end size; do

                    [[ -z "$size" ]] && continue

                    options+=(
                        "$disk ($size free space)"
                    )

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


        # No free space
        if [[ ${#options[@]} -eq 0 ]]; then

            clear
            echo "No free space found!"
            echo
            read -rp "Press Enter to continue..."
            return 0

        fi


        # ==================================
        # SELECT FREE SPACE
        # ==================================

        select_menu_arrow options

        target_disk="${disks[$MENU_CHOICE]}"
        target_start="${starts[$MENU_CHOICE]}"
        target_end="${ends[$MENU_CHOICE]}"
        target_size="${sizes[$MENU_CHOICE]}"
        init_gpt="${gpt_flags[$MENU_CHOICE]}"


        # ==================================
        # CONFIRM INSTALLATION
        # ==================================

        if select_confirm; then

            clear

            echo "Installation confirmed!"
            echo
            echo "Disk       : $target_disk"
            echo "Start      : $target_start MiB"
            echo "End        : $target_end MiB"
            echo "Free space : $(format_size "$target_size")"
            echo "Initialize : $init_gpt"
            echo

            # Variables for next installation process
            export target_disk
            export target_start
            export target_end
            export target_size
            export init_gpt

            echo "Continue to partitioning..."

            break

        else

            # No, change it
            # Return to free space selection
            continue

        fi

    done
}


# ==========================================
# MAIN
# ==========================================

install_partisi

