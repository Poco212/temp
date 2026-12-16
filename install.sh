
#!/usr/bin/env bash

set -e

root=""
boot=""
bios_boot=""

target_disk=""
target_start=""
target_end=""
target_size=""
init_gpt=""

language=""
timezone=""
BOOT_MODE=""

# ======================================
# ARROW SELECTION MENU
# ======================================

select_option() {
    local prompt="$1"
    shift

    local options=("$@")
    local selected=0
    local key
    local i

    if ((${#options[@]} == 0)); then
        echo "Error: No options available."
        return 1
    fi

    while true; do
        clear
        

        echo "$prompt"
        echo

        for i in "${!options[@]}"; do
            if [[ $i -eq $selected ]]; then
                printf "  > \e[1;32m%s\e[0m\n" "${options[$i]}"
            else
                printf "    %s\n" "${options[$i]}"
            fi
        done

        read -rsn1 key

        if [[ "$key" == $'\x1b' ]]; then
            read -rsn2 -t 1 key || true

            case "$key" in
                '[A')
                    if (( selected > 0 )); then
                        ((selected--)) || true
                    fi
                    ;;
                '[B')
                    if (( selected < ${#options[@]} - 1 )); then
                        ((selected++)) || true
                    fi
                    ;;
            esac

        elif [[ -z "$key" ]]; then
            REPLY="${options[$selected]}"
            return 0
        fi
    done
}


# ======================================
# LOCALE
# ======================================

install_lotim_loca() {
    local country
    local countries=()

    declare -A locales=(
        ["AE"]="ar_AE.UTF-8"
        ["AR"]="es_AR.UTF-8"
        ["AT"]="de_AT.UTF-8"
        ["AU"]="en_AU.UTF-8"
        ["BD"]="bn_BD.UTF-8"
        ["BE"]="nl_BE.UTF-8"
        ["BG"]="bg_BG.UTF-8"
        ["BR"]="pt_BR.UTF-8"
        ["BY"]="be_BY.UTF-8"
        ["CA"]="en_CA.UTF-8"
        ["CH"]="de_CH.UTF-8"
        ["CL"]="es_CL.UTF-8"
        ["CN"]="zh_CN.UTF-8"
        ["CO"]="es_CO.UTF-8"
        ["CZ"]="cs_CZ.UTF-8"
        ["DE"]="de_DE.UTF-8"
        ["DK"]="da_DK.UTF-8"
        ["EG"]="ar_EG.UTF-8"
        ["ES"]="es_ES.UTF-8"
        ["FI"]="fi_FI.UTF-8"
        ["FR"]="fr_FR.UTF-8"
        ["GB"]="en_GB.UTF-8"
        ["GR"]="el_GR.UTF-8"
        ["HK"]="zh_HK.UTF-8"
        ["HR"]="hr_HR.UTF-8"
        ["HU"]="hu_HU.UTF-8"
        ["ID"]="id_ID.UTF-8"
        ["IE"]="en_IE.UTF-8"
        ["IL"]="he_IL.UTF-8"
        ["IN"]="en_IN.UTF-8"
        ["IQ"]="ar_IQ.UTF-8"
        ["IR"]="fa_IR.UTF-8"
        ["IS"]="is_IS.UTF-8"
        ["IT"]="it_IT.UTF-8"
        ["JP"]="ja_JP.UTF-8"
        ["KE"]="en_KE.UTF-8"
        ["KR"]="ko_KR.UTF-8"
        ["KW"]="ar_KW.UTF-8"
        ["KZ"]="kk_KZ.UTF-8"
        ["LK"]="si_LK.UTF-8"
        ["LT"]="lt_LT.UTF-8"
        ["LV"]="lv_LV.UTF-8"
        ["MA"]="ar_MA.UTF-8"
        ["MM"]="my_MM.UTF-8"
        ["MN"]="mn_MN.UTF-8"
        ["MX"]="es_MX.UTF-8"
        ["MY"]="ms_MY.UTF-8"
        ["NG"]="en_NG.UTF-8"
        ["NL"]="nl_NL.UTF-8"
        ["NO"]="nb_NO.UTF-8"
        ["NP"]="ne_NP.UTF-8"
        ["NZ"]="en_NZ.UTF-8"
        ["OM"]="ar_OM.UTF-8"
        ["PE"]="es_PE.UTF-8"
        ["PH"]="en_PH.UTF-8"
        ["PK"]="ur_PK.UTF-8"
        ["PL"]="pl_PL.UTF-8"
        ["PT"]="pt_PT.UTF-8"
        ["QA"]="ar_QA.UTF-8"
        ["RO"]="ro_RO.UTF-8"
        ["RS"]="sr_RS.UTF-8"
        ["RU"]="ru_RU.UTF-8"
        ["SA"]="ar_SA.UTF-8"
        ["SE"]="sv_SE.UTF-8"
        ["SG"]="en_SG.UTF-8"
        ["SI"]="sl_SI.UTF-8"
        ["SK"]="sk_SK.UTF-8"
        ["TH"]="th_TH.UTF-8"
        ["TR"]="tr_TR.UTF-8"
        ["TW"]="zh_TW.UTF-8"
        ["UA"]="uk_UA.UTF-8"
        ["UK"]="en_GB.UTF-8"
        ["US"]="en_US.UTF-8"
        ["UY"]="es_UY.UTF-8"
        ["UZ"]="uz_UZ.UTF-8"
        ["VE"]="es_VE.UTF-8"
        ["VN"]="vi_VN.UTF-8"
        ["ZA"]="en_ZA.UTF-8"
    )

    mapfile -t countries < <(
        printf "%s\n" "${!locales[@]}" | sort
    )

    select_option "Select Country:" "${countries[@]}"

    country="$REPLY"
    language="${locales[$country]}"

    clear
    
    echo "Locale selected successfully: $language"
    sleep 1
}


# ======================================
# TIMEZONE
# ======================================

install_lotim_time() {
    local region
    local city
    local regions=()
    local cities=()

    mapfile -t regions < <(
        find /usr/share/zoneinfo -mindepth 1 -maxdepth 1 -type d \
            ! -name posix \
            ! -name right \
            -printf "%f\n" | sort
    )

    select_option "Select Region:" "${regions[@]}"

    region="$REPLY"

    mapfile -t cities < <(
        find "/usr/share/zoneinfo/$region" -maxdepth 1 -type f \
            -printf "%f\n" | sort
    )

    select_option "Select City:" "${cities[@]}"

    city="$REPLY"
    timezone="$region/$city"

    clear
    
    echo "Timezone selected successfully: $timezone"
    sleep 1
}


# ======================================
# LOCALE AND TIMEZONE
# ======================================

install_lotim() {
    install_lotim_loca
    install_lotim_time
}


# ======================================
# DETECT FREE SPACE
# ======================================

install_partisi_free() {
    local disk="$1"
    local table_type

    table_type=$(parted -m -s "$disk" print 2>/dev/null |
        awk -F: 'NR==2 {print $6}' | tr -d ';')

    # Blank disk
    if [[ "$table_type" == "unknown" || -z "$table_type" ]]; then
        local size_bytes
        local size_mib
        local end_mib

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
    if [[ -d /sys/firmware/efi ]]; then
        BOOT_MODE="UEFI"
    else
        BOOT_MODE="BIOS"
    fi
}


# ======================================
# GET LAST PARTITION NUMBER
# ======================================

install_partisi_lanu() {
    local disk="$1"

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
    local disk="$1"
    local number="$2"

    lsblk -nrpo NAME,PARTN "$disk" |
        awk -v n="$number" '$2 == n {print $1; exit}'
}


# ======================================
# PARTITION BOOT
# ======================================

install_partisi_boot() {
    local boot_size
    local boot_end
    local table_type
    local partition_number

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

    # UEFI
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

    # LEGACY BIOS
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
    local root_start
    local safe_end
    local partition_number

    echo
    echo "Creating root partition..."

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
    local entries=()
    local disks=()
    local disk
    local entry

    clear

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

    local selected=0
    local action_sel=0
    local total=${#entries[@]}
    local key
    local i

    tput civis 2>/dev/null || true

    while true; do
        clear
        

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

            ((i += 1))
        done

        echo

        if (( action_sel == 0 )); then
            printf " [Yes, install]     No, change it\n"
        else
            printf "  Yes, install     [No, change it]\n"
        fi

        IFS= read -rsn1 key

        if [[ "$key" == $'\x1b' ]]; then
            read -rsn2 -t 1 key || true

            case "$key" in
                '[A')
                    if (( selected > 0 )); then
                        ((selected -= 1)) || true
                    fi
                    ;;
                '[B')
                    if (( selected < total - 1 )); then
                        ((selected += 1)) || true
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
# PARTITION PROCESS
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
    install_lotim

    install_partisi

    # Variables available for next stage:
    #
    # language
    # timezone
    # target_disk
    # boot
    # bios_boot
    # root
    # BOOT_MODE
}

main "$@"
