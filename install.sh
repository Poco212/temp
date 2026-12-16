#!/usr/bin/env bash
set -e

install_show_header() {
    echo "======================================================================"
    echo "                        RADOVA INSTALLER                              "
    echo "======================================================================"
    echo
}

# Tombol horizontal hitam-putih: [ Yes, install ]   No, change it
confirm_horizontal () {
    local prompt_text="$1"
    local sel=0 key
    tput civis 2>/dev/null || true

    echo "  ${prompt_text}"
    echo

    while true; do
        if [[ $sel -eq 0 ]]; then
            echo -ne "\r  \e[7m   Yes, install   \e[0m     No, change it   "
        else
            echo -ne "\r    Yes, install     \e[7m  No, change it  \e[0m   "
        fi
        echo -e "\n\n  ←/→ toggle • enter submit • y Yes, install • n No, change it"

        IFS= read -rsn1 key
        case "$key" in
            $'\x1b')
                read -rsn2 key
                [[ "$key" == '[C' || "$key" == '[D' ]] && sel=$((1 - sel))
                ;;
            y|Y) sel=0; break ;;
            n|N) sel=1; break ;;
            "")  break ;;
        esac
        tput cuu 3 2>/dev/null || true
    done

    tput cnorm 2>/dev/null || true
    echo
    return $sel
}

# Menu vertikal hitam-putih jika memilih "No, change it"
select_menu_arrow () {
    local -n _opts=$1
    local sel=0 key
    tput civis 2>/dev/null || true

    while true; do
        for i in "${!_opts[@]}"; do
            [[ $i -eq $sel ]] && echo "  > ${_opts[$i]}" || echo "    ${_opts[$i]}"
        done

        IFS= read -rsn1 key
        if [[ "$key" == $'\x1b' ]]; then
            read -rsn2 key
            [[ "$key" == '[A' ]] && sel=$(( (sel - 1 + ${#_opts[@]}) % ${#_opts[@]} ))
            [[ "$key" == '[B' ]] && sel=$(( (sel + 1) % ${#_opts[@]} ))
        elif [[ "$key" == "" ]]; then
            break
        fi
        tput cuu "${#_opts[@]}" 2>/dev/null || true
    done

    tput cnorm 2>/dev/null || true
    MENU_CHOICE=$sel
}

install_partisi () {
    declare -a options=() disks=() sizes=() gpt_flags=()

    for disk in $(lsblk -dnpo NAME,TYPE | awk '$2=="disk" {print $1}'); do
        pt=$(parted -s "$disk" print 2>/dev/null | awk -F': ' '/Partition Table:/ {print $2}')

        if [[ "$pt" != "gpt" && "$pt" != "msdos" ]]; then
            size=$(lsblk -dno SIZE "$disk")
            options+=("$disk ($size — Blank Disk)")
            disks+=("$disk")
            sizes+=("$size")
            gpt_flags+=("yes")
        else
            while IFS=: read -r _ start end size fs _; do
                if [[ "$fs" == "free;" ]]; then
                    options+=("$disk ($size free space: $start - $end)")
                    disks+=("$disk")
                    sizes+=("$size")
                    gpt_flags+=("no")
                fi
            done < <(parted -m "$disk" unit GB print free 2>/dev/null)
        fi
    done

    [[ ${#options[@]} -eq 0 ]] && { echo "  [!] No free space found!"; exit 1; }

    clear
    install_show_header
    echo "  Install Radova in the ${sizes[0]} of free space."
    echo

    if confirm_horizontal "Confirm installing on ${disks[0]}"; then
        target_disk="${disks[0]}"
        init_gpt="${gpt_flags[0]}"
    else
        clear
        install_show_header
        echo "  Select target free space (↑/↓ + Enter):"
        echo
        select_menu_arrow options
        target_disk="${disks[$MENU_CHOICE]}"
        init_gpt="${gpt_flags[$MENU_CHOICE]}"
    fi

    clear
}

testing() {
install_show_header
confirm_horizontal
select_menu_arrow
install_partisi
}
testing
