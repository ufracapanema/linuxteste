#!/bin/sh
set -e

export DEBIAN_FRONTEND=noninteractive

# ==============================================================================
# BLOCO 0: VERIFICAÇÃO DE PRIVILÉGIOS (ROOT)
# ==============================================================================
if [ "$(id -u)" -ne 0 ]; then
    printf "Erro: Execute este script como root (use 'su -' antes de rodar).\n" >&2
    exit 1
fi


# ==============================================================================
# BLOCO 1: ATUALIZAÇÃO DO SISTEMA E REPOSITÓRIOS (DEBIAN 13)
# ==============================================================================
printf "\n=== [1/7] Atualizando repositórios e pacotes base ===\n"
apt-get update -qq
apt-get upgrade -y -qq


# ==============================================================================
# BLOCO 2: IDIOMA PORTUGUÊS DO BRASIL (pt_BR) E TECLADO ABNT2
# ==============================================================================
printf "=== [2/7] Configurando idioma pt_BR.UTF-8 e teclado ABNT2 ===\n"
apt-get install -y --no-install-recommends \
    locales \
    keyboard-configuration \
    console-setup

sed -i 's/^# *pt_BR.UTF-8/pt_BR.UTF-8/' /etc/locale.gen
locale-gen
update-locale LANG=pt_BR.UTF-8 LANGUAGE=pt_BR:pt:en

cat << 'EOF' > /etc/default/keyboard
XKBMODEL="abnt2"
XKBLAYOUT="br"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF

setupcon -k --force || true


# ==============================================================================
# BLOCO 3: BASE GRÁFICA (WAYLAND + SESSÃO + XORG MÍNIMO) E PLYMOUTH (BGRT)
# ==============================================================================
printf "=== [3/7] Instalando base gráfica, sessão Wayland e Plymouth (BGRT) ===\n"
apt-get install -y --no-install-recommends \
    xserver-xorg-core \
    xserver-xorg-input-libinput \
    libgl1-mesa-dri \
    xwayland \
    dbus-x11 \
    dbus-user-session \
    libpam-systemd \
    polkitd \
    wl-clipboard \
    grim \
    slurp \
    plymouth \
    plymouth-themes

plymouth-set-default-theme bgrt
if [ -f /etc/default/grub ]; then
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT=".*"/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"/' /etc/default/grub
    update-grub
fi
update-initramfs -u


# ==============================================================================
# BLOCO 4: COMPOSITOR WAYLAND (LABWC), PAINEL (WAYBAR), MENU, RESOLUÇÃO E LOGIN
# ==============================================================================
printf "=== [4/7] Instalando Labwc, Waybar, Wofi, wdisplays e LightDM ===\n"
apt-get install -y --no-install-recommends \
    labwc \
    waybar \
    wofi \
    wdisplays \
    menu-xdg \
    desktop-file-utils \
    xdg-user-dirs \
    lightdm \
    lightdm-gtk-greeter \
    accountsservice


# ==============================================================================
# BLOCO 5: REDE, NAVEGADOR, TEMAS E CONFIGURAÇÃO DO LIGHTDM
# ==============================================================================
printf "=== [5/7] Instalando rede, Chromium, temas e configurando LightDM ===\n"
apt-get install -y --no-install-recommends \
    network-manager \
    network-manager-gnome \
    wpasupplicant \
    wireless-tools \
    chromium \
    chromium-l10n \
    lxterminal \
    pcmanfm \
    gvfs \
    gvfs-backends \
    lxpolkit \
    fonts-dejavu-core \
    orchis-gtk-theme \
    papirus-icon-theme \
    hicolor-icon-theme \
    adwaita-icon-theme \
    librsvg2-common \
    gtk2-engines-murrine \
    curl \
    sudo

# Habilita gerenciamento total das interfaces pelo NetworkManager
if [ -f /etc/NetworkManager/NetworkManager.conf ]; then
    sed -i 's/managed=false/managed=true/g' /etc/NetworkManager/NetworkManager.conf
fi

# Configura o LightDM: greeter GTK, lista de usuários visível, sessão Labwc e tema escuro
mkdir -p /etc/lightdm/lightdm.conf.d
cat << 'EOF' > /etc/lightdm/lightdm.conf.d/01-wayland.conf
[Seat:*]
greeter-session=lightdm-gtk-greeter
greeter-hide-users=false
user-session=labwc
EOF

cat << 'EOF' > /etc/lightdm/lightdm-gtk-greeter.conf
[greeter]
theme-name=Orchis-Dark
icon-theme-name=Papirus-Dark
font-name=DejaVu Sans 10
background=#1e1e1e
EOF

systemctl set-default graphical.target
systemctl enable NetworkManager
systemctl enable lightdm


# ==============================================================================
# BLOCO 6: CONFIGURAÇÃO DO PERFIL DO USUÁRIO (WAYLAND, TEMAS, MENU E PAINEL)
# ==============================================================================
printf "=== [6/7] Configurando ambiente Wayland do usuário ===\n"
USUARIO=$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd)

if [ -n "$USUARIO" ]; then
    HOME_DIR=$(eval echo "~$USUARIO")

    # Adiciona usuário aos grupos sudo, video e input
    usermod -aG sudo,video,input "$USUARIO"

    # --- SUB-BLOCO 6.1: Diretórios e pastas padrão pt_BR ---
    mkdir -p "$HOME_DIR/.config/labwc"
    mkdir -p "$HOME_DIR/.config/waybar"
    mkdir -p "$HOME_DIR/.config/wofi"
    mkdir -p "$HOME_DIR/.config/gtk-3.0"
    mkdir -p "$HOME_DIR/.config/gtk-4.0"
    mkdir -p "$HOME_DIR/.local/share/applications"

    su - "$USUARIO" -c "LANG=pt_BR.UTF-8 xdg-user-dirs-update --force" || true

    # --- SUB-BLOCO 6.2: Temas GTK 2, GTK 3 e GTK 4 (Orchis-Dark + Papirus-Dark) ---
    cat << 'EOF' > "$HOME_DIR/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Orchis-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-fallback-icon-theme=Papirus
gtk-font-name=DejaVu Sans 10
gtk-cursor-theme-name=Adwaita
gtk-application-prefer-dark-theme=1
EOF
    cp "$HOME_DIR/.config/gtk-3.0/settings.ini" "$HOME_DIR/.config/gtk-4.0/settings.ini"

    cat << 'EOF' > "$HOME_DIR/.gtkrc-2.0"
gtk-theme-name="Orchis-Dark"
gtk-icon-theme-name="Papirus-Dark"
gtk-fallback-icon-theme="Papirus"
gtk-font-name="DejaVu Sans 10"
EOF

    cat << 'EOF' >> "$HOME_DIR/.profile"

# Tema visual e suporte Wayland nativo
export GTK_THEME=Orchis-Dark
export MOZ_ENABLE_WAYLAND=1
export XDG_SESSION_TYPE=wayland
export XDG_CURRENT_DESKTOP=labwc
EOF

    # --- SUB-BLOCO 6.3: Teclado ABNT2 e Variáveis de Ambiente do Labwc ---
    cat << 'EOF' > "$HOME_DIR/.config/labwc/environment"
XKB_DEFAULT_MODEL=abnt2
XKB_DEFAULT_LAYOUT=br
GTK_THEME=Orchis-Dark
WLR_NO_HARDWARE_CURSORS=1
EOF

    # Ativa renderização por software automaticamente se rodar em Máquina Virtual
    if systemd-detect-virt -q 2>/dev/null; then
        printf "WLR_RENDERER=pixman\n" >> "$HOME_DIR/.config/labwc/environment"
    fi

    # --- SUB-BLOCO 6.4: Autostart do Labwc ---
    cat << 'EOF' > "$HOME_DIR/.config/labwc/autostart"
# Inicia o painel inferior Waybar
waybar &

# Agente de autenticação (montagem de discos e rede)
lxpolkit &

# Ícone do gerenciador de rede na bandeja
nm-applet --indicator &
EOF

    # --- SUB-BLOCO 6.5: Menu de clique direito do Labwc (pt_BR) ---
    cat << 'EOF' > "$HOME_DIR/.config/labwc/menu.xml"
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu>
  <menu id="root-menu" label="Menu">
    <item label="Terminal">
      <action name="Execute" command="lxterminal" />
    </item>
    <item label="Navegador Web">
      <action name="Execute" command="chromium --ozone-platform-hint=auto" />
    </item>
    <item label="Gerenciador de Arquivos">
      <action name="Execute" command="pcmanfm" />
    </item>
    <separator />
    <menu id="config-menu" label="Configurações">
      <item label="Resolução de Tela">
        <action name="Execute" command="wdisplays" />
      </item>
      <item label="Conexões de Rede">
        <action name="Execute" command="nm-connection-editor" />
      </item>
      <item label="Recarregar Configurações">
        <action name="Reconfigure" />
      </item>
    </menu>
    <separator />
    <item label="Encerrar Sessão">
      <action name="Exit" />
    </item>
    <item label="Reiniciar">
      <action name="Execute" command="systemctl reboot" />
    </item>
    <item label="Desligar">
      <action name="Execute" command="systemctl poweroff" />
    </item>
  </menu>
</openbox_menu>
EOF

    # --- SUB-BLOCO 6.6: Configuração e Tema Escuro do Menu Wofi ---
    cat << 'EOF' > "$HOME_DIR/.config/wofi/config"
show=drun
width=340
height=460
location=bottom_left
xoffset=0
yoffset=-36
allow_images=true
image_size=22
insensitive=true
prompt=Pesquisar aplicativo...
no_actions=true
EOF

    cat << 'EOF' > "$HOME_DIR/.config/wofi/style.css"
window {
    margin: 0px;
    border: 1px solid #383838;
    background-color: #1e1e1e;
    font-family: "DejaVu Sans", sans-serif;
    font-size: 13px;
}
#input {
    margin: 6px;
    border: none;
    color: #ffffff;
    background-color: #2b2b2b;
    padding: 6px 10px;
    border-radius: 4px;
}
#inner-box {
    margin: 4px;
    background-color: #1e1e1e;
}
#entry {
    padding: 6px 8px;
    border-radius: 4px;
    color: #eeeeee;
}
#entry:selected {
    background-color: #2b5b84;
    color: #ffffff;
}
EOF

    # --- SUB-BLOCO 6.7: Painel Waybar (Botão Menu + Barra só de Ícones + Bandeja + Relógio) ---
    cat << 'EOF' > "$HOME_DIR/.config/waybar/config"
{
    "layer": "top",
    "position": "bottom",
    "height": 34,
    "spacing": 4,
    "modules-left": ["custom/menu", "wlr/taskbar"],
    "modules-right": ["tray", "clock"],

    "custom/menu": {
        "format": "☰ Menu",
        "tooltip": false,
        "on-click": "pkill wofi || wofi --show drun"
    },
    "wlr/taskbar": {
        "format": "{icon}",
        "icon-size": 20,
        "icon-theme": "Papirus-Dark",
        "tooltip-format": "{title}",
        "on-click": "activate",
        "on-click-middle": "close"
    },
    "tray": {
        "icon-size": 18,
        "spacing": 8
    },
    "clock": {
        "format": "{:%H:%M\n%d/%m/%Y}",
        "tooltip-format": "{:%A, %d de %B de %Y}"
    }
}
EOF

    cat << 'EOF' > "$HOME_DIR/.config/waybar/style.css"
* {
    font-family: "DejaVu Sans", sans-serif;
    font-size: 12px;
    border: none;
    border-radius: 0;
}
window#waybar {
    background-color: rgba(30, 30, 30, 0.96);
    color: #ffffff;
}
#custom-menu {
    background-color: #2b5b84;
    color: #ffffff;
    font-weight: bold;
    padding: 0 14px;
    margin: 3px 6px 3px 3px;
    border-radius: 4px;
}
#taskbar button {
    padding: 0 8px;
    margin: 3px 2px;
    border-radius: 4px;
    background-color: transparent;
}
#taskbar button.active {
    background-color: #333333;
}
#taskbar button:hover {
    background-color: #2b5b84;
}
#tray {
    padding: 0 8px;
}
#clock {
    padding: 0 10px;
    font-weight: bold;
    font-size: 11px;
}
EOF

    # --- SUB-BLOCO 6.8: Ajuste de categorias e remoção de itens duplicados no menu ---
    OCULTAR_APPS="pcmanfm-desktop-pref.desktop nm-connection-editor.desktop"
    for app in $OCULTAR_APPS; do
        if [ -f "/usr/share/applications/$app" ]; then
            cp "/usr/share/applications/$app" "$HOME_DIR/.local/share/applications/$app"
            sed -i '/^NoDisplay=/d;/^Hidden=/d' "$HOME_DIR/.local/share/applications/$app"
            printf "\nNoDisplay=true\nHidden=true\n" >> "$HOME_DIR/.local/share/applications/$app"
        fi
    done

    # --- SUB-BLOCO 6.9: Atualização de caches e permissões ---
    update-desktop-database /usr/share/applications 2>/dev/null || true
    su - "$USUARIO" -c "update-desktop-database ~/.local/share/applications" 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/Papirus 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true

    chown -R "$USUARIO":"$USUARIO" "$HOME_DIR/.config" "$HOME_DIR/.local" "$HOME_DIR/.gtkrc-2.0" "$HOME_DIR/.profile"
    printf "=== Ambiente Wayland configurado com sucesso para: %s ===\n" "$USUARIO"
fi


# ==============================================================================
# BLOCO 7: LIMPEZA FINAL DE PACOTES E CACHE
# ==============================================================================
printf "=== [7/7] Limpando cache de pacotes ===\n"
apt-get autoremove -y -qq
apt-get clean

printf "\n=================================================================\n"
printf "Instalação Wayland concluída com sucesso!\n"
printf "Reinicie o sistema digitando: reboot\n"
printf "=================================================================\n"
