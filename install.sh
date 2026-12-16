
#!/usr/bin/env bash

set -e

#---- mounting ----
install_partisi_boot_mounti () {
mkdir -p /mnt/boot &&
if [[ -n "$boot" ]]; then
    mount -o uid=0,gid=0,fmask=0077,dmask=0077 "$boot" /mnt/boot
fi
if [[ -n "$bios_boot" ]]; then
    mount -o uid=0,gid=0,fmask=0077,dmask=0077 "$bios_boot" /mnt/boot
fi
clear
echo "Partitioning Successfully"

clear
}

install_partisi_prim_mounti () {
echo "Step 5"
BTRFS_OPTS="noatime,compress=zstd:3,space_cache=v2,discard=async"
mount -o "${BTRFS_OPTS},subvol=@" /dev/mapper/root /mnt
mkdir -p /mnt/{home,var/log,tmp}

mount -o "${BTRFS_OPTS},subvol=@home" /dev/mapper/root /mnt/home
mount -o "${BTRFS_OPTS},subvol=@var_log" /dev/mapper/root /mnt/var/log
mount -o "${BTRFS_OPTS},subvol=@temp" /dev/mapper/root /mnt/tmp

}

install_partisi_mount () {
install_show_header
install_partisi_prim_mounti
install_partisi_boot_mounti

}

#---- format ----
install_partisi_subv_setup () {
mount /dev/mapper/root /mnt
    
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@var_log
btrfs subvolume create /mnt/@temp    

umount /mnt

clear
}

install_partisi_boot_format () {
if [[ -n "$boot" ]]; then
    mkfs.vfat -F32 -n BOOT "$boot"
fi
if [[ -n "$bios_boot" ]]; then
    mkfs.vfat -F32 -n BOOT "$bios_boot"
fi


clear
}

install_partisi_prim_encrypt () {
echo "Step 4"
echo -n "$pw" | cryptsetup luksFormat $root
echo -n "$pw" | cryptsetup open "$root" root -
mkfs.btrfs -f -L "primary" /dev/mapper/root

clear
}

install_partisi_format () {
install_show_header
install_partisi_prim_encrypt
install_show_header
install_partisi_boot_format
install_show_header
install_partisi_subv_setup
}


install_verif () {
    clear
    install_show_header

    echo "WARNING!"
    echo
    echo "The following action will delete the data on the selected partition:"
    echo

    if [[ -n "$boot" ]]; then
        echo "  - Boot Partition: $boot"
    fi

    if [[ -n "$bios_boot" ]]; then
        echo "  - BIOS Boot Partition: $bios_boot"
    fi

    echo "  - Primary Partition: $root"
    echo "  - Username: $username"
    echo "  - Hostname: $hostname"
    echo "  - Region: $timezone"
    echo

    read -r -p "Are you sure you want to proceed with the installation? (type 'yes' to confirm): " confirm

    if [[ "$confirm" != "yes" ]]; then
        echo
        echo "Installation cancelled by the user."
        echo "Aborted."
        exit 0
    fi

    clear
}



install_lotim_time () {
    clear
    install_show_header

    echo " Step 2"
    echo
    echo " Select your region:"
    echo

    local regions=()
    local cities=()
    local region
    local city
    local selected=0
    local total
    local start=0
    local end
    local visible=12
    local key
    local i

    # ======================================
    # SELECT REGION
    # ======================================

    mapfile -t regions < <(
        find /usr/share/zoneinfo \
            -mindepth 1 -maxdepth 1 \
            -type d \
            ! -name posix \
            ! -name right \
            -printf '%f\n' | sort
    )

    total=${#regions[@]}
    printf '\033[s'
    while true; do

        # Calculate visible menu range
        if (( selected < start )); then
            start=$selected
        elif (( selected >= start + visible )); then
            start=$((selected - visible + 1))
        fi

        end=$((start + visible))

        if (( end > total )); then
            end=$total
        fi

        # Display menu
        printf '\033[u\033[J'
        for ((i=start; i<end; i++)); do

            region="${regions[i]}"

            if (( i == selected )); then
                printf "  \033[7m > %s \033[0m\n" "$region"
            else
                printf "    %s\n" "$region"
            fi

        done

        echo
        echo "  Use ↑/↓ to navigate"
        echo "  ENTER to select | ESC to cancel"

        # Read keyboard input
        IFS= read -rsn1 key || true

        case "$key" in

            $'\x1b')

                IFS= read -rsn2 -t 1 key || key=""

                case "$key" in
                    "[A")
                        if (( selected > 0 )); then
                            selected=$((selected - 1))
                        fi
                        ;;

                    "[B")
                        if (( selected < total - 1 )); then
                            selected=$((selected + 1))
                        fi
                        ;;

                    "")
                        echo
                        echo "Installation aborted."
                        echo
                        echo "Installer has been cancelled."
                        return 1
                        ;;
                esac
                ;;

            "")
                break
                ;;

        esac

    done

    region="${regions[selected]}"

    # ======================================
    # SELECT CITY
    # ======================================
        clear
        install_show_header

        echo "Step 2"
        echo
        echo "Region: $region"
        echo
        echo "Select your city:"
        echo
    selected=0
    start=0

    mapfile -t cities < <(
        find "/usr/share/zoneinfo/$region" \
            -mindepth 1 -maxdepth 1 \
            -type f \
            -printf '%f\n' | sort
    )

    total=${#cities[@]}

    if (( total == 0 )); then
        echo
        echo "No cities found in region '$region'!"
        return 1
    fi
    printf '\033[s'
    while true; do

        # Calculate visible menu range
        if (( selected < start )); then
            start=$selected
        elif (( selected >= start + visible )); then
            start=$((selected - visible + 1))
        fi

        end=$((start + visible))

        if (( end > total )); then
            end=$total
        fi

        # Display menu
        printf '\033[u\033[J'
        for ((i=start; i<end; i++)); do

            city="${cities[i]}"

            if (( i == selected )); then
                printf "  \033[7m > %s \033[0m\n" "$city"
            else
                printf "    %s\n" "$city"
            fi

        done

        echo
        echo "  Use ↑/↓ to navigate"
        echo "  ENTER to select | ESC to cancel"

        # Read keyboard input
        IFS= read -rsn1 key || true

        case "$key" in

            $'\x1b')

                IFS= read -rsn2 -t 1 key || key=""

                case "$key" in
                    "[A")
                        if (( selected > 0 )); then
                            selected=$((selected - 1))
                        fi
                        ;;

                    "[B")
                        if (( selected < total - 1 )); then
                            selected=$((selected + 1))
                        fi
                        ;;

                    "")
                        echo
                        echo "Installation aborted."
                        echo
                        echo "Installer has been cancelled."                        
                        return 1
                        ;;
                esac
                ;;

            "")
                break
                ;;

        esac

    done

    city="${cities[selected]}"

    # Save timezone
    timezone="$region/$city"

    clear

    echo "Configuration Region Successfully"

    clear
}



install_lotim_loca () {
    clear
    install_show_header

    echo " Step 3"
    echo
    echo " Select your country:"
    echo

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

    local countries=()
    local country
    local selected=0
    local total
    local key
    local start
    local end
    local visible=12
    local i

    mapfile -t countries < <(
        printf '%s\n' "${!locales[@]}" | sort
    )

    total=${#countries[@]}
    printf '\033[s'
    while true; do

         # Calculate visible menu range
        if (( selected < start )); then
            start=$selected
        elif (( selected >= start + visible )); then
            start=$((selected - visible + 1))
        fi
        end=$((start + visible))
        if (( end > total )); then
            end=$total
        fi

        # Display menu
        printf '\033[u\033[J'
        for ((i=start; i<end; i++)); do

            country="${countries[i]}"

            if (( i == selected )); then
                printf "  \033[7m > %-4s %s \033[0m\n" \
                    "$country" "${locales[$country]}"
            else
                printf "    %-4s %s\n" \
                    "$country" "${locales[$country]}"
            fi

        done

        echo
        echo "  Use ↑/↓ to navigate"
        echo "  ENTER to select | ESC to cancel"

        # Read keyboard input
        IFS= read -rsn1 key || true

        case "$key" in

            $'\x1b')

                # Read arrow key sequence
                IFS= read -rsn2 -t 1 key || key=""

                case "$key" in

                    "[A")
                        # Arrow UP
                        if (( selected > 0 )); then
                            selected=$((selected - 1))
                        fi
                        ;;

                    "[B")
                        # Arrow DOWN
                        if (( selected < total - 1 )); then
                            selected=$((selected + 1))
                        fi
                        ;;

                    "")
                        # ESC
                        echo
                        echo "Installation aborted."
                        echo
                        echo "Installer has been cancelled."
                        return 1
                        ;;

                esac
                ;;

            "")
                # ENTER
                break
                ;;

        esac

    done
    country="${countries[selected]}"
    language="${locales[$country]}"

    clear
}

install_lotim () {
install_show_header
install_lotim_loca
install_lotim_time
}

#---- authentication & hostname ----
install_auth_host () {
read -p "  Insert Hostname: " hostname
while [[ -z "$hostname" ]]; do
    echo " [!] Hostname cannot be empty!"
    read -p "  Insert Hostname: " hostname
done
clear
echo "Configuration Authentication Successfully"

}

install_auth_pass () {
while true; do
    read -sp "  Insert Password for $username: " pw
    echo
    if [[ -z "$pw" ]]; then
        echo "  [!] Password cannot be empty!"
        continue
    fi
    read -sp "  Confirm Password: " pw_confirm
    echo
    if [[ "$pw" == "$pw_confirm" ]]; then
        unset pw_confirm
        break
    else
        echo "  [!] Passwords do not match. Please try again."
    fi
done
}

install_auth_user () {
clear
install_show_header
echo "Step 3"
echo "User Identity & Credential:"
read -p "  Insert Username: " username
while [[ -z "$username" ]]; do
    echo "Username cannot be empty!"
    read -p "  Insert username: " username
done
}
install_auth () {
install_auth_user
install_auth_pass
install_auth_host

}

#---- partisi ----

# Get free space on a disk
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

# Get boot mode (UEFI or BIOS)
install_partisi_bomo() {
    BOOT_MODE=""

    if [[ -d /sys/firmware/efi ]]; then
        BOOT_MODE="UEFI"
    else
        BOOT_MODE="BIOS"
    fi
}

# Get the last partition number on a disk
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

# Get partition device by number
install_partisi_devi() {
disk="$1"
number="$2"
lsblk -nrpo NAME,PARTN "$disk" |
    awk -v n="$number" '$2 == n {print $1; exit}'
}

install_partisi_boot () {
boot=""
bios_boot=""
boot_size=""
boot_end=""
table_type=""
partition_number=""
clear
install_show_header
echo "step 1"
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
# bios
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

install_partisi_root () {
root=""
root_start=""
safe_end=""
partition_number=""
clear
install_show_header
echo "step 2"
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
 partprobe "$target_disk"
}

install_partisi_list () {
clear

entries=()
disks=()
disk=""
entry=""
target_disk=""
target_start=""
target_end=""
target_size=""
init_gpt=""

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

install_partisi () {
install_partisi_list
install_partisi_bomo
install_partisi_boot
install_partisi_root
}

install_show_header() {
    echo -e "======================================================================"
    echo -e "                        RADOVA INSTALLER                           "
    echo -e "======================================================================"
    echo
}

install () {
install_partisi
install_auth
install_lotim
install_verif
install_partisi_format
install_partisi_mount
}
install
