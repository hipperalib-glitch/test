
#!/usr/bin/env bash
#
# Artix Linux Base - OpenRC Automated Installer
# Target: Virtual Machines (UEFI / BIOS)
# Filesystem: ext4
#

set -Eeuo pipefail

MOUNT="/mnt"
TIMEZONE="America/Sao_Paulo"
LOCALE="pt_BR.UTF-8"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() {
    echo -e "${GREEN}[INSTALL]${NC} $*"
}

warn() {
    echo -e "${YELLOW}[WARNING]${NC} $*"
}

error() {
    echo -e "${RED}[ERROR]${NC} $*" >&2
    exit 1
}

[[ $EUID -eq 0 ]] || error "Execute como root."

for cmd in lsblk sfdisk mkfs.ext4 wipefs basestrap fstabgen artix-chroot; do
    command -v "$cmd" >/dev/null || error "Ferramenta ausente: $cmd"
done

echo
echo "======================================"
echo "     ARTIX LINUX - OPENRC INSTALLER"
echo "======================================"
echo

# Detect firmware
if [[ -d /sys/firmware/efi ]]; then
    BOOT_MODE="UEFI"
else
    BOOT_MODE="BIOS"
fi

log "Firmware detectado: $BOOT_MODE"

# List disks
echo
echo "Discos disponíveis:"
lsblk -d -o NAME,SIZE,MODEL,TYPE

echo
read -rp "Disco de destino (ex: /dev/sda): " DISK

[[ -b "$DISK" ]] || error "Disco inválido."

[[ "$(lsblk -dn -o TYPE "$DISK")" == "disk" ]] ||
    error "Selecione um disco inteiro, não uma partição."

# Ensure no mounted partitions on target
if lsblk -nrpo MOUNTPOINT "$DISK" | grep -q '/'; then
    error "O disco possui partições montadas."
fi

echo
warn "TODOS OS DADOS DO DISCO $DISK SERÃO APAGADOS!"
read -rp "Digite APAGAR para continuar: " CONFIRM

[[ "$CONFIRM" == "APAGAR" ]] || error "Instalação cancelada."

# User configuration
echo
read -rp "Hostname [artix-vm]: " HOSTNAME
HOSTNAME="${HOSTNAME:-artix-vm}"

read -rp "Nome do usuário: " USERNAME
[[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] ||
    error "Nome de usuário inválido."

# Determine partition naming
if [[ "$DISK" =~ [0-9]$ ]]; then
    PART="${DISK}p"
else
    PART="$DISK"
fi

log "Preparando disco..."

umount -R "$MOUNT" 2>/dev/null || true
wipefs -af "$DISK"

# Automatic GPT partitioning
if [[ "$BOOT_MODE" == "UEFI" ]]; then

    log "Criando partições UEFI..."

    sfdisk --wipe always --wipe-partitions always "$DISK" <<EOF
label: gpt
,512M,U
,,L
EOF

    EFI="${PART}1"
    ROOT="${PART}2"

else

    log "Criando partições BIOS..."

    sfdisk --wipe always --wipe-partitions always "$DISK" <<EOF
label: gpt
,2M,21686148-6449-6e6f-744e-656564454649
,,L
EOF

    ROOT="${PART}2"

fi

udevadm settle
sleep 2

# Format partitions
log "Formatando partições..."

if [[ "$BOOT_MODE" == "UEFI" ]]; then
    mkfs.fat -F32 "$EFI"
fi

mkfs.ext4 -F -L ARTIX_ROOT "$ROOT"

# Mount filesystem
log "Montando sistema..."

mkdir -p "$MOUNT"
mount "$ROOT" "$MOUNT"

if [[ "$BOOT_MODE" == "UEFI" ]]; then
    mkdir -p "$MOUNT/boot"
    mount "$EFI" "$MOUNT/boot"
fi

# Network check
log "Verificando conexão com a internet..."

if ! ping -c 2 -W 3 artixlinux.org >/dev/null 2>&1; then
    error "Sem conexão com a internet. Configure a rede e execute novamente."
fi

# Install base
log "Instalando sistema base OpenRC..."

basestrap "$MOUNT" \
    base \
    base-devel \
    openrc \
    elogind-openrc \
    linux \
    linux-firmware \
    grub \
    efibootmgr \
    dosfstools \
    e2fsprogs \
    networkmanager \
    sudo \
    nano

# Generate fstab
log "Gerando fstab..."

fstabgen -U "$MOUNT" > "$MOUNT/etc/fstab"

# System configuration
log "Configurando hostname, locale e timezone..."

echo "$HOSTNAME" > "$MOUNT/etc/hostname"

cat > "$MOUNT/etc/hosts" <<EOF
127.0.0.1 localhost
::1 localhost
127.0.1.1 $HOSTNAME.localdomain $HOSTNAME
EOF

ln -sf "/usr/share/zoneinfo/$TIMEZONE" \
    "$MOUNT/etc/localtime"

echo "LANG=$LOCALE" > "$MOUNT/etc/locale.conf"

sed -i "s/^#${LOCALE} UTF-8/${LOCALE} UTF-8/" \
    "$MOUNT/etc/locale.gen"

# Configure keyboard
echo "KEYMAP=br-abnt2" > "$MOUNT/etc/vconsole.conf"

# Configure GRUB
log "Instalando bootloader..."

if [[ "$BOOT_MODE" == "UEFI" ]]; then

    artix-chroot "$MOUNT" grub-install \
        --target=x86_64-efi \
        --efi-directory=/boot \
        --bootloader-id=Artix \
        --removable

else

    artix-chroot "$MOUNT" grub-install \
        --target=i386-pc \
        "$DISK"

fi

artix-chroot "$MOUNT" grub-mkconfig \
    -o /boot/grub/grub.cfg

# Locale generation
artix-chroot "$MOUNT" locale-gen

# Configure services
log "Configurando serviços OpenRC..."

artix-chroot "$MOUNT" rc-update add NetworkManager default || true
artix-chroot "$MOUNT" rc-update add dbus default || true

# User configuration
log "Configurando senhas..."

echo
echo "Defina a senha do ROOT:"
artix-chroot "$MOUNT" passwd

log "Criando usuário $USERNAME..."

artix-chroot "$MOUNT" useradd \
    -m -G wheel -s /bin/bash "$USERNAME"

echo
echo "Defina a senha de $USERNAME:"
artix-chroot "$MOUNT" passwd "$USERNAME"

# Enable sudo for wheel
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' \
    "$MOUNT/etc/sudoers"

# Finish
log "Instalação concluída!"

echo
echo "======================================"
echo "        ARTIX INSTALADO!"
echo "======================================"
echo
echo "Hostname: $HOSTNAME"
echo "Usuário:  $USERNAME"
echo "Firmware: $BOOT_MODE"
echo "Disco:    $DISK"
echo
echo "Remova a ISO da VM antes do próximo boot."
echo

read -rp "Deseja desmontar e reiniciar? [s/N]: " REBOOT

if [[ "$REBOOT" =~ ^[Ss]$ ]]; then
    sync
    umount -R "$MOUNT"
    reboot
fi
