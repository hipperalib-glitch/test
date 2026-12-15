
#!/usr/bin/env bash
#
# Hyprland installer for Void Linux
# Package manager: XBPS
# Repository: Black Hole
#

set -Eeuo pipefail

readonly REPO_URL="https://mirror.black-hole.dev/$(xbps-uhelper arch)"
readonly REPO_FILE="/etc/xbps.d/00-blackhole-hyprland.conf"

log() {
    printf '\033[1;32m[INFO]\033[0m %s\n' "$*"
}

warn() {
    printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2
}

die() {
    printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2
    exit 1
}

trap 'die "Falha na linha $LINENO. Verifique a mensagem acima."' ERR

# --------------------------------------------------
# Root verification
# --------------------------------------------------

[[ $EUID -eq 0 ]] || die "Execute como root: sudo bash install.sh"

# --------------------------------------------------
# Distribution verification
# --------------------------------------------------

[[ -r /etc/os-release ]] || die "Não foi possível identificar o sistema."

# shellcheck disable=SC1091
source /etc/os-release

[[ "${ID:-}" == "void" ]] || die "Este script é exclusivo do Void Linux."

command -v xbps-install >/dev/null 2>&1 || die "XBPS não encontrado."
command -v xbps-uhelper >/dev/null 2>&1 || die "xbps-uhelper não encontrado."

# --------------------------------------------------
# Architecture verification
# --------------------------------------------------

ARCH="$(xbps-uhelper arch)"

case "$ARCH" in
    x86_64|x86_64-musl|aarch64|aarch64-musl)
        log "Arquitetura detectada: $ARCH"
        ;;
    *)
        die "Arquitetura não contemplada pelo instalador: $ARCH"
        ;;
esac

# --------------------------------------------------
# User detection
# --------------------------------------------------

TARGET_USER="${SUDO_USER:-}"

if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
    read -r -p "Digite o nome do usuário que utilizará o Hyprland: " TARGET_USER
fi

id "$TARGET_USER" >/dev/null 2>&1 ||
    die "Usuário '$TARGET_USER' não existe."

USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

[[ -n "$USER_HOME" && -d "$USER_HOME" ]] ||
    die "Diretório pessoal do usuário não encontrado."

log "Usuário selecionado: $TARGET_USER"

# --------------------------------------------------
# Repository configuration
# --------------------------------------------------

install -d -m 0755 /etc/xbps.d

if [[ ! -f "$REPO_FILE" ]]; then
    printf 'repository=%s\n' "$REPO_URL" > "$REPO_FILE"
    chmod 0644 "$REPO_FILE"
    log "Repositório Black Hole configurado."
else
    log "Configuração do repositório já existe."
fi

# --------------------------------------------------
# Repository synchronization
# --------------------------------------------------

log "Sincronizando os repositórios XBPS..."

# Não usar -y aqui: uma nova chave de assinatura
# pode exigir confirmação explícita do usuário.
xbps-install -S

# --------------------------------------------------
# Package installation
# --------------------------------------------------

PACKAGES=(
    hyprland
    xdg-desktop-portal-hyprland
    xdg-desktop-portal-gtk

    dbus
    polkit

    pipewire
    wireplumber

    kitty
    waybar
    wofi

    grim
    slurp
    wl-clipboard

    brightnessctl
    playerctl
    pavucontrol

    fontconfig
    noto-fonts-ttf
    noto-fonts-emoji

    git
    curl
    wget
    unzip
)

log "Instalando Hyprland e dependências..."

xbps-install -y "${PACKAGES[@]}"

# --------------------------------------------------
# Hyprland configuration
# --------------------------------------------------

HYPR_DIR="$USER_HOME/.config/hypr"
HYPR_CONF="$HYPR_DIR/hyprland.conf"

install -d -m 0755 -o "$TARGET_USER" -g "$(id -gn "$TARGET_USER")" "$HYPR_DIR"

if [[ ! -e "$HYPR_CONF" ]]; then
    cat > "$HYPR_CONF" <<'EOF'
# Hyprland configuration
# Void Linux

monitor = ,preferred,auto,1

$mainMod = SUPER
$terminal = kitty
$fileManager = kitty
$menu = wofi --show drun

# Environment
env = XCURSOR_SIZE,24
env = QT_QPA_PLATFORM,wayland

# Applications
exec-once = waybar

# Keybindings
bind = $mainMod, RETURN, exec, $terminal
bind = $mainMod, D, exec, $menu
bind = $mainMod, Q, killactive
bind = $mainMod, M, exit
bind = $mainMod, E, exec, $fileManager
bind = $mainMod, V, togglefloating
bind = $mainMod, F, fullscreen

# Focus movement
bind = $mainMod, LEFT, movefocus, l
bind = $mainMod, RIGHT, movefocus, r
bind = $mainMod, UP, movefocus, u
bind = $mainMod, DOWN, movefocus, d

# Workspace
bind = $mainMod, 1, workspace, 1
bind = $mainMod, 2, workspace, 2
bind = $mainMod, 3, workspace, 3
bind = $mainMod, 4, workspace, 4

# Move windows
bind = $mainMod SHIFT, 1, movetoworkspace, 1
bind = $mainMod SHIFT, 2, movetoworkspace, 2
bind = $mainMod SHIFT, 3, movetoworkspace, 3
bind = $mainMod SHIFT, 4, movetoworkspace, 4

# Mouse
bindm = $mainMod, mouse:272, movewindow
bindm = $mainMod, mouse:273, resizewindow

# Appearance
general {
    gaps_in = 5
    gaps_out = 10
    border_size = 2

    col.active_border = rgba(89b4faff)
    col.inactive_border = rgba(45475aff)

    layout = dwindle
}

decoration {
    rounding = 10

    blur {
        enabled = true
        size = 5
        passes = 2
    }
}

animations {
    enabled = true
}

input {
    kb_layout = br
    follow_mouse = 1
    touchpad {
        natural_scroll = true
    }
}

dwindle {
    pseudotile = true
    preserve_split = true
}

misc {
    disable_hyprland_logo = true
}
EOF

    chown "$TARGET_USER:$(id -gn "$TARGET_USER")" "$HYPR_CONF"
    chmod 0644 "$HYPR_CONF"

    log "Configuração inicial criada."
else
    warn "Configuração existente preservada: $HYPR_CONF"
fi

# --------------------------------------------------
# Final verification
# --------------------------------------------------

if xbps-query -l | grep -q '^ii hyprland-'; then
    log "Hyprland instalado com sucesso!"
else
    die "Não foi possível confirmar a instalação do Hyprland."
fi

printf '\n'
printf '\033[1;32m========================================\033[0m\n'
printf '\033[1;32m       HYPRLAND INSTALADO!\033[0m\n'
printf '\033[1;32m========================================\033[0m\n'
printf '\n'
printf 'Usuário: %s\n' "$TARGET_USER"
printf 'Arquitetura: %s\n' "$ARCH"
printf 'Configuração: %s\n' "$HYPR_CONF"
printf '\n'
printf 'Para iniciar, faça login no TTY como %s e execute:\n' "$TARGET_USER"
printf '  dbus-run-session Hyprland\n'
printf '\n'
