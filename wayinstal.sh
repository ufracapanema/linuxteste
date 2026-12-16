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
# BLOCO 3: SERVIDOR WAYLAND BASE, XWAYLAND E TELA DE BOOT (PLYMOUTH + BGRT)
# ==============================================================================
printf "=== [3/7] Instalando base Wayland, Xwayland e Plymouth (BGRT) ===\n"
apt-get install -y --no-install-recommends \
    seatd \
    xwayland \
    wl-clipboard \
    grim \
    slurp \
    plymouth \
    plymouth-themes

systemctl enable seatd

plymouth-set-default-theme bgrt
if [ -f /etc/default/grub ]; then
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT=".*"/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"/' /etc/default/grub
    update-grub
fi
update-initramfs -u


# ==============================================================================
# BLOCO 4: COMPOSITOR WAYLAND (LABWC), PAINEL (SFWBAR), MENU (WOFI) E RESOLUÇÃO
# ==============================================================================
printf "=== [4/7] Instalando Labwc, SFWBar, Wofi e wdisplays ===\n"
apt-get install -y --no-install-recommends \
    labwc \
    sfwbar \
    wofi \
    wdisplays \
    menu-xdg \
    desktop-file-utils \
    xdg-user-dirs


# ==============================================================================
# BLOCO 5: REDE, NAVEGADOR, TEMAS, LINUX TOYS E COMPILAÇÃO DO LY
# ==============================================================================
printf "=== [5/7] Instalando rede, Chromium, temas e compilando o Ly ===\n"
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
    sudo \
    zenity \
    gir1.2-gtk-3.0 \
    git \
    ca-certificates \
    build-essential \
    libpam0g-dev \
    libxcb-xkb-dev \
    xz-utils

# Habilita gerenciamento total das interfaces pelo NetworkManager
if [ -f /etc/NetworkManager/NetworkManager.conf ]; then
    sed -i 's/managed=false/managed=true/g' /etc/NetworkManager/NetworkManager.conf
fi

# Baixa o binário oficial do Zig em /tmp (para compilar o Ly)
rm -rf /tmp/zig /tmp/zig.tar.xz /tmp/ly
curl -fsSL https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz -o /tmp/zig.tar.xz
tar -xf /tmp/zig.tar.xz -C /tmp
mv /tmp/zig-linux-x86_64-0.13.0 /tmp/zig

# Clona, compila e instala o Ly (fairyglade/ly)
git clone --depth 1 https://github.com/fairyglade/ly.git /tmp/ly
cd /tmp/ly
/tmp/zig/zig build
/tmp/zig/zig build installexe -Dinit_system=systemd
cd /

# Remove arquivos temporários e pacotes de compilação
rm -rf /tmp/ly /tmp/zig /tmp/zig.tar.xz
apt-get purge -y --auto-remove git build-essential libpam0g-dev libxcb-xkb-dev xz-utils

# Configura o Ly para salvar último usuário e sessão Wayland (Labwc)
if [ -f /etc/ly/config.ini ]; then
    sed -i 's/^#* *save *=.*/save = true/' /etc/ly/config.ini
    sed -i 's/^#* *load *=.*/load = true/' /etc/ly/config.ini
    sed -i 's/^#* *hide_borders *=.*/hide_borders = false/' /etc/ly/config.ini
    sed -i 's/^#* *blank_password *=.*/blank_password = false/' /etc/ly/config.ini
fi

systemctl disable getty@tty2.service 2>/dev/null || true
systemctl set-default graphical.target
systemctl enable NetworkManager
systemctl enable ly.service


# ==============================================================================
# BLOCO 6: CONFIGURAÇÃO DO PERFIL DO USUÁRIO (WAYLAND, TEMAS, MENU E PAINEL)
# ==============================================================================
printf "=== [6/7] Configurando ambiente Wayland do usuário ===\n"
USUARIO=$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd)

if [ -n "$USUARIO" ]; then
    HOME_DIR=$(eval echo "~$USUARIO")

    # Adiciona usuário aos grupos sudo (para Linux Toys) e video/input/seat (para Wayland)
    usermod -aG sudo,video,input "$USUARIO"
    usermod -aG seat "$USUARIO" 2>/dev/null || true

    # --- SUB-BLOCO 6.1: Diretórios e pastas padrão pt_BR ---
    mkdir -p "$HOME_DIR/.config/labwc"
    mkdir -p "$HOME_DIR/.config/sfwbar"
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
EOF

    # --- SUB-BLOCO 6.4: Autostart do Labwc ---
    cat << 'EOF' > "$HOME_DIR/.config/labwc/autostart"
# Inicia o painel inferior SFWBar
sfwbar &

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

    # --- SUB-BLOCO 6.7: Painel SFWBar (Botão Menu + Barra só de Ícones + Bandeja + Relógio) ---
    cat << 'EOF' > "$HOME_DIR/.config/sfwbar/sfwbar.config"
# Estilo escuro alinhado ao Orchis-Dark
window#sfwbar {
    background-color: rgba(30, 30, 30, 0.96);
    color: #ffffff;
    font-family: "DejaVu Sans";
    font-size: 12px;
}
button#menu_btn {
    background-color: #2b5b84;
    color: #ffffff;
    font-weight: bold;
    padding: 4px 12px;
    margin: 2px 4px 2px 0px;
    border-radius: 4px;
}
button#taskbar_normal, button#taskbar_active {
    padding: 2px 6px;
    margin: 2px;
    border-radius: 4px;
}
button#taskbar_active {
    background-color: #333333;
}
label#clock {
    padding: 0px 10px;
    font-weight: bold;
}

layout {
    pos = "bottom"
    layer = "top"
    exclusive_zone = "auto"

    button {
        id = "menu_btn"
        value = "☰ Menu"
        action = "pkill wofi || wofi --show drun"
    }

    taskbar {
        icons = true
        labels = false
        sort = true
        action[1] = Minimize
        action[3] = Close
    }

    spacer {}

    tray {
        rows = 1
    }

    label {
        id = "clock"
        value = Time("%H:%M  %d/%m/%Y")
        interval = 1000
    }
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

    # --- SUB-BLOCO 6.9: Instalação do Linux Toys (Central/Loja de Aplicativos) ---
    printf "=== Instalando Linux Toys para o usuário: %s ===\n" "$USUARIO"
    su - "$USUARIO" -c "curl -fsSL https://linux.toys/install.sh | bash" || true

    # --- SUB-BLOCO 6.10: Atualização de caches e permissões ---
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
printf "Na tela do Ly, selecione 'labwc' como sessão e faça login.\n"
printf "=================================================================\n"
