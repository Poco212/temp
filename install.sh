
#!/usr/bin/env bash

set -e

# ======================================
# DETECT FREE SPACE
# ======================================

install_partisi_free() {
    disk="$1"

    table_type=$(parted -m -s "$disk" print 2>/dev/null |
        awk -F: 'NR==2 {print $6}' | tr -d ';')

    # Blank disk
    if [[ "$table_type" == "unknown" || -z "$table_type" ]]; then
        size_bytes=$(lsblk -bdno SIZE "$disk" | head -n1)
        size_mib=$((size_bytes / 1024 / 1024))
        end_mib=$((size_mib - 1))

        if (( end_mib > 1025 )); then
            echo "$disk|1|$end_mib|$((end_mib - 1))|1"
        fi

        return
    fi

    # Existing partition table
    parted -m -s "$disk" unit MiB print free 2>/dev/null |
        awk -F: '
            $5 ~ /Free Space/ {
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

install_partisi_bomo() {
    BOOT_MODE=""

    if [[ -d /sys/firmware/efi ]]; then
        BOOT_MODE="UEFI"
    else
        BOOT_MODE="BIOS"
    fi

    echo
    echo "Boot mode detected: $BOOT_MODE"
}

# ======================================
# GET LAST PARTITION NUMBER
# ======================================

install_partisi_lanu() {
    disk="$1"

    parted -m -s "$disk" print |
        awk -F: '
            $1 ~ /^[0-9]+$/ {
                if ($1 > max) max=$1
            }
            END {
                print max+0
            }
        '
}

# ======================================
# GET PARTITION DEVICE
# ======================================

install_partisi_devi() {
    disk="$1"
    number="$2"

    lsblk -nrpo NAME,PARTN "$disk" |
        awk -v n="$number" '$2 == n {print $1; exit}'
}

# ======================================
# PARTITION BOOT
# ======================================

install_partisi_boot() {
    boot=""
    bios_boot=""

    boot_size=""
    boot_end=""
    table_type=""
    partition_number=""

    echo
    echo "Creating boot partition..."

    # Create GPT for blank disk
    if [[ "$init_gpt" == "1" ]]; then

        parted -s "$target_disk" mklabel gpt

    else

        table_type=$(parted -m -s "$target_disk" print |
            awk -F: 'NR==2 {print $6}' | tr -d ';')

        if [[ "$table_type" != "gpt" ]]; then
            echo "Error: GPT partition table required."
            return 1
        fi

    fi

    # ======================================
    # UEFI
    # ======================================

    if [[ "$BOOT_MODE" == "UEFI" ]]; then

        boot_size=1024

        boot_end=$(awk -v s="$target_start" -v b="$boot_size" '
            BEGIN {
                gsub(/MiB/, "", s)
                printf "%.3f", s+b
            }
        ')

        echo "Creating EFI partition (1 GB)..."

        parted -s "$target_disk" \
            mkpart ESP fat32 "${target_start}MiB" "${boot_end}MiB"

        partition_number=$(install_partisi_lanu "$target_disk")

        parted -s "$target_disk" \
            set "$partition_number" esp on

        boot=$(install_partisi_devi "$target_disk" "$partition_number")

        if [[ -z "$boot" ]]; then
            echo "Error: Cannot detect EFI partition."
            return 1
        fi

        echo "EFI partition: $boot"

    # ======================================
    # LEGACY BIOS
    # ======================================

    else

        boot_size=2

        boot_end=$(awk -v s="$target_start" -v b="$boot_size" '
            BEGIN {
                gsub(/MiB/, "", s)
                printf "%.3f", s+b
            }
        ')

        echo "Creating BIOS Boot partition (2 MiB)..."

        parted -s "$target_disk" \
            mkpart BIOSGRUB "${target_start}MiB" "${boot_end}MiB"

        partition_number=$(install_partisi_lanu "$target_disk")

        parted -s "$target_disk" \
            set "$partition_number" bios_grub on

        bios_boot=$(install_partisi_devi "$target_disk" "$partition_number")

        if [[ -z "$bios_boot" ]]; then
            echo "Error: Cannot detect BIOS boot partition."
            return 1
        fi

        echo "BIOS boot partition: $bios_boot"

    fi

    echo "Boot partition created successfully."
}

# ======================================
# PARTITION ROOT
# ======================================

install_partisi_root() {
    root=""

    root_start=""
    safe_end=""
    partition_number=""

    echo
    echo "Creating root partition..."

    # Calculate root start
    root_start=$(awk -v s="$target_start" -v b="$BOOT_MODE" '
        BEGIN {
            gsub(/MiB/, "", s)

            if (b == "UEFI")
                printf "%.3f", s+1024
            else
                printf "%.3f", s+2
        }
    ')

    # Leave 1 MiB at the end
    safe_end=$(awk -v e="$target_end" '
        BEGIN {
            gsub(/MiB/, "", e)
            printf "%.3f", e-1
        }
    ')

    # Check available space
    if ! awk -v s="$root_start" -v e="$safe_end" '
        BEGIN {
            exit !(e-s > 1)
        }
    '; then
        echo "Error: Not enough space for root partition."
        return 1
    fi

    # Create root partition
    parted -s "$target_disk" \
        mkpart primary ext4 "${root_start}MiB" "${safe_end}MiB"

    partition_number=$(install_partisi_lanu "$target_disk")

    root=$(install_partisi_devi "$target_disk" "$partition_number")

    if [[ -z "$root" ]]; then
        echo "Error: Cannot detect root partition."
        return 1
    fi

    echo "Root partition: $root"
    echo "Root partition created successfully."
}

# ======================================
# PARTITION LIST
# ======================================

install_partisi_list() {
    entries=()
    disks=()
    disk=""
    entry=""

    target_disk=""
    target_start=""
    target_end=""
    target_size=""
    init_gpt=""

    clear
    echo "Displays a list of partitions available on your system."
    echo

    lsblk -o NAME,FSTYPE,SIZE,MOUNTPOINTS

    echo
    echo "======================================"
    echo "Available Free Space"
    echo "======================================"
    echo

    mapfile -t disks < <(
        lsblk -dnpo NAME,TYPE |
            awk '$2 == "disk" {print $1}'
    )

    for disk in "${disks[@]}"; do

        while IFS= read -r entry; do
            [[ -n "$entry" ]] && entries+=("$entry")
        done < <(install_partisi_free "$disk")

    done

    if ((${#entries[@]} == 0)); then
        echo "No free space found."
        exit 1
    fi

    selected=0
    action_sel=0
    total=${#entries[@]}
    key=""

    tput civis 2>/dev/null || true

    while true; do

        clear
        install_show_header

        echo "Select free space:"
        echo

        i=0

        for entry in "${entries[@]}"; do

            IFS='|' read -r disk start end size init_gpt <<< "$entry"

            if (( i == selected )); then
                printf "> %s | Start: %s MiB | End: %s MiB | Size: %s MiB\n" \
                    "$disk" "$start" "$end" "$size"
            else
                printf "  %s | Start: %s MiB | End: %s MiB | Size: %s MiB\n" \
                    "$disk" "$start" "$end" "$size"
            fi

            i=$((i + 1))

        done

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
                    if (( selected > 0 )); then
                        selected=$((selected - 1))
                    fi
                    ;;

                '[B')
                    if (( selected < total - 1 )); then
                        selected=$((selected + 1))
                    fi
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

    # Save selected free space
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

    # Abort installer
    if [[ "$action_sel" -eq 1 ]]; then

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
# PARTITION
# ======================================

install_partisi() {
    install_partisi_list
    install_partisi_bomo
    install_partisi_boot
    install_partisi_root

    partprobe "$target_disk"
    udevadm settle
}

# ======================================
# MAIN INSTALLER
# ======================================

main() {

    install_partisi

    # Variables available for next stage:
    #
    # target_disk
    # boot
    # bios_boot
    # root
    # BOOT_MODE

}

main "$@"
