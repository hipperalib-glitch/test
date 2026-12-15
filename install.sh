
#!/bin/bash
set -euo pipefail

# Artix Linux - Instalacao minima OpenRC
# Executar no Live USB como root.
# Requer UEFI e particoes previamente montadas em /mnt.

if [[ $EUID -ne 0 ]]; then
    echo "Execute este script como root."
    exit 1
fi

if [[ ! -d /sys/firmware/efi ]]; then
    echo "Erro: inicialize o Live USB em modo UEFI."
    exit 1
fi

if ! mountpoint -q /mnt ||
   ! mountpoint -q /mnt/boot; then
    echo "Erro: monte a raiz em /mnt e a EFI em /mnt/boot."
    exit 1
fi

echo "=== ARTIX LINUX OPENRC ==="
echo "Iniciando instalacao minima..."

# Instalar sistema base
basestrap /mnt \
    base \
    openrc \
    linux \
    linux-firmware \
    grub \
    efibootmgr \
    networkmanager \
    networkmanager-openrc \
    dbus \
    dbus-openrc \
    sudo \
    nano \
    git

# Gerar tabela de montagem
fstabgen -U /mnt >> /mnt/etc/fstab

# Preparar configuracao interna
cat > /mnt/root/configurar.sh <<'CHROOT'
#!/bin/bash
set -euo pipefail

echo "=== CONFIGURACAO DO ARTIX ==="

# Fuso horario
ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime
hwclock --systohc

# Idioma
sed -i 's/^#pt_BR.UTF-8 UTF-8/pt_BR.UTF-8 UTF-8/' /etc/locale.gen
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen

echo "LANG=pt_BR.UTF-8" > /etc/locale.conf

# Teclado do console
echo "KEYMAP=br-abnt2" > /etc/vconsole.conf

# Nome do computador
read -rp "Nome do computador [artix]: " HOSTNAME
HOSTNAME=${HOSTNAME:-artix}

echo "$HOSTNAME" > /etc/hostname

cat > /etc/hosts <<EOF
127.0.0.1 localhost
::1 localhost
127.0.1.1 $HOSTNAME.localdomain $HOSTNAME
EOF

# Senha root
echo "Defina a senha do root:"
passwd

# Criar usuario
read -rp "Nome do usuario: " USERNAME

if [[ -z "$USERNAME" ]]; then
    echo "Usuario invalido."
    exit 1
fi

useradd -m -G wheel -s /bin/bash "$USERNAME"

echo "Defina a senha do usuario:"
passwd "$USERNAME"

# Habilitar sudo para grupo wheel
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

# Configurar OpenRC
rc-update add dbus default
rc-update add NetworkManager default

# Instalar GRUB UEFI
grub-install \
    --target=x86_64-efi \
    --efi-directory=/boot \
    --bootloader-id=Artix

# Gerar configuracao do boot
grub-mkconfig -o /boot/grub/grub.cfg

# Gerar initramfs
mkinitcpio -P

echo "=== INSTALACAO CONCLUIDA ==="
CHROOT

chmod +x /mnt/root/configurar.sh

# Entrar no sistema instalado
artix-chroot /mnt /bin/bash /root/configurar.sh

rm -f /mnt/root/configurar.sh

echo "================================"
echo "Artix Linux instalado!"
echo "Execute:"
echo "umount -R /mnt"
echo "reboot"
echo "================================"
