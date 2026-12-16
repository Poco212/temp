
#!/usr/bin/env bash

set -e

# ======================================
# DETECT FREE SPACE
# ======================================

get_free_space() {
    local disk="$1"
    local table_type

    table_type=$(parted -m -s "$disk" print 2>/dev/null |
        awk -F: 'NR==2 {print $6}' | tr -d ';')

    # Blank disk: treat the whole disk as free space
    if [[ "$table_type" == "unknown" || -z "$table_type" ]]; then
        local size_bytes
        local size_mib

        size_bytes=$(lsblk -bdno SIZE "$disk" | head -n1)
        size_mib=$((size_bytes / 1024 / 1024))

        if (( size_mib > 1025 )); then
            echo "$disk|1|$size_mib|$((size_mib - 1))|1"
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
# DETECT BOOT MODE
# ======================================

detect_boot_mode() {
    if [[ -d /sys/firmware/efi ]]; then
        BOOT_MODE="UEFI"
    else
        BOOT_MODE="BIOS"
    fi

    echo
    echo "Boot mode detected: $BOOT_MODE"
}

# ======================================
# GET NEXT AVAILABLE PARTITION NUMBER
# ======================================

get_next_partition_number() {
    local disk="$1"

    parted -m -s "$disk" print |
        awk -F: '
            NR > 2 && $1 ~ /^[0-9]+$/ {
                used[$1]=1
            }
            END {
                i=1
                while (used[i]) i++
                print i
            }
        '
}

# ======================================
# PARTITION DISK
# ======================================

partition_disk() {
    local DISK="$1"
    local START="$2"
    local END="$3"
    local INIT_GPT="$4"

    local BOOT_SIZE
    local BOOT_END
    local SAFE_END
    local ROOT_START
    local BOOT_PART_NUM

    echo
    echo "Creating partitions..."
    echo "Disk: $DISK"
    echo "Mode: $BOOT_MODE"
    echo

    # ======================================
    # CREATE GPT IF DISK IS BLANK
    # ======================================

    if [[ "$INIT_GPT" == "1" ]]; then
        echo "Creating GPT partition table..."

        parted -s "$DISK" mklabel gpt
    else
        local TABLE_TYPE

        TABLE_TYPE=$(parted -m -s "$DISK" print 2>/dev/null |
            awk -F: 'NR==2 {print $6}' | tr -d ';')

        if [[ "$TABLE_TYPE" != "gpt" ]]; then
            echo "Error: Existing disk must use GPT."
            return 1
        fi
    fi

    # ======================================
    # PARTITION SIZE
    # ======================================

    if [[ "$BOOT_MODE" == "UEFI" ]]; then
        BOOT_SIZE=1024
    else
        BOOT_SIZE=2
    fi

    # Leave 1 MiB before the end of free space
    SAFE_END=$(awk -v e="$END" '
        BEGIN {
            gsub(/MiB/, "", e)
            printf "%.3f", e-1
        }
    ')

    # Calculate boot partition end
    BOOT_END=$(awk -v s="$START" -v b="$BOOT_SIZE" '
        BEGIN {
            gsub(/MiB/, "", s)
            printf "%.3f", s+b
        }
    ')

    ROOT_START="$BOOT_END"

    # Check available space
    if ! awk -v s="$START" -v e="$SAFE_END" -v b="$BOOT_SIZE" '
        BEGIN {
            gsub(/MiB/, "", s)
            gsub(/MiB/, "", e)
            exit !(e-s > b+1)
        }
    '; then
        echo "Error: Not enough free space."
        return 1
    fi

    # ======================================
    # GET PARTITION NUMBER
    # ======================================

    BOOT_PART_NUM=$(get_next_partition_number "$DISK")

    # ======================================
    # UEFI PARTITIONING
    # ======================================

    if [[ "$BOOT_MODE" == "UEFI" ]]; then

        echo "Creating EFI partition (1 GB)..."

        parted -s "$DISK" \
            mkpart ESP fat32 "${START}MiB" "${BOOT_END}MiB"

        parted -s "$DISK" \
            set "$BOOT_PART_NUM" esp on

    # ======================================
    # LEGACY BIOS PARTITIONING
    # ======================================

    else

        echo "Creating BIOS Boot partition (2 MiB)..."

        parted -s "$DISK" \
            mkpart BIOSGRUB "${START}MiB" "${BOOT_END}MiB"

        parted -s "$DISK" \
            set "$BOOT_PART_NUM" bios_grub on

    fi

    # ======================================
    # ROOT PARTITION
    # ======================================

    echo "Creating ROOT partition..."

    parted -s "$DISK" \
        mkpart primary ext4 "${ROOT_START}MiB" "${SAFE_END}MiB"

    # ======================================
    # UPDATE PARTITION TABLE
    # ======================================

    partprobe "$DISK"
    udevadm settle

    echo
    echo "======================================"
    echo "PARTITIONING COMPLETED!"
    echo "======================================"

    echo
    echo "Partition layout:"
    lsblk "$DISK"

    echo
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

        detect_boot_mode

        partition_disk \
            "$target_disk" \
            "$target_start" \
            "$target_end" \
            "$init_gpt"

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

    # Selected variables:
    # target_disk
    # target_start
    # target_end
    # target_size
    # init_gpt
    # BOOT_MODE
}

main "$@"
