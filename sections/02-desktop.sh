#!/bin/bash
# 02-desktop.sh — (pc) XFCE, il desktop scelto: piu' leggero di GNOME, con il pannello "stile Ubuntu"
# (desktop/xfce/install.sh), tema scuro e ~/.xsessionrc che fa partire XFCE (e ogni sessione X11
# che non e' GNOME) anche dopo GNOME con il linger attivo.
# Su Xubuntu e Linux Mint Xfce XFCE c'e' gia': aggiunge solo quello che manca. Su un PC con GNOME,
# Cinnamon o MATE lo mette accanto: si sceglie alla schermata di accesso. Il gestore dell'accesso che
# c'e' (gdm3 o lightdm) resta; se non ce n'e' nessuno mette lightdm.
# On Debian, GNOME on request (default no) and, when GNOME is there, the look it has on Ubuntu: dock on
# the left, tray icons, dark Yaru theme.
# Da sola: ./sections/02-desktop.sh [--ask] [--defaults] [--no-sudo] [--role pc|server] [--lang en|it]

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

PACCHETTI_XFCE=(xfce4 xfce4-goodies xfce4-terminal thunar mousepad xfce4-power-manager xfce4-notifyd
    xfce4-pulseaudio-plugin network-manager-gnome)
PACCHETTI_TEMA=(yaru-theme-gtk yaru-theme-icon adwaita-icon-theme fonts-cantarell)

# gnome-core: GNOME without the games and the office suite of the full "gnome" package
PACCHETTI_GNOME=(gnome-core gdm3 gnome-tweaks)
PACCHETTI_GNOME_UBUNTU=(gnome-shell-extension-dashtodock gnome-shell-extension-appindicator dconf-cli
    yaru-theme-gtk yaru-theme-icon yaru-theme-sound)
ESTENSIONI_GNOME=(dash-to-dock@micxgx.gmail.com ubuntu-appindicators@ubuntu.com)

gestore_accesso() { basename "$(cat /etc/X11/default-display-manager 2>/dev/null || echo nessuno)"; }
# lo stesso, per i messaggi ("nessuno" nella lingua scelta)
nome_gestore_accesso() {
    local dm
    dm="$(gestore_accesso)"
    if [ "$dm" = nessuno ]; then t none nessuno; else echo "$dm"; fi
}

installa_xfce() {
    local dm
    if ha_xfce; then
        ok "XFCE already installed" "XFCE gia' installato"
        installa_se_esistono "${PACCHETTI_XFCE[@]}"
        return 0
    fi
    dm="$(gestore_accesso)"
    if [ "$SUDO_OK" = 1 ] && [ "$dm" != nessuno ]; then
        # il gestore dell'accesso che c'e' resta quello predefinito, anche se arriva lightdm
        printf '%s shared/default-x-display-manager select %s\n' gdm3 "$dm" lightdm "$dm" | sudo debconf-set-selections
    fi
    installa_se_esistono "${PACCHETTI_XFCE[@]}"
    if [ "$dm" = nessuno ]; then
        installa_pacchetti lightdm lightdm-gtk-greeter
    fi
    da_fare "Log out and back in choosing the Xfce session (gear or menu on the login screen)" \
            "Esci e rientra scegliendo la sessione Xfce (ingranaggio o menu nella schermata di accesso)"
}

# XFCE come sessione predefinita di questo utente (AccountsService, vale per gdm3 e lightdm)
sessione_predefinita() {
    local percorso attuale def=S
    [ "$SUDO_OK" = 1 ] || return 0
    ha busctl || return 0
    percorso="/org/freedesktop/Accounts/User$(id -u)"
    attuale="$(busctl get-property org.freedesktop.Accounts "$percorso" org.freedesktop.Accounts.User XSession 2>/dev/null | sed -E 's/^s "(.*)"$/\1/' || true)"
    if [ "$attuale" = xfce ]; then
        ok "XFCE is already the default session of $USER" "XFCE e' gia' la sessione predefinita di $USER"
        return 0
    fi
    # GNOME chosen here: XFCE is the second one
    [ "$(scelta desktop.gnome)" = si ] && def=N
    chiedi_sn desktop.predefinito "Make XFCE the default session of $USER?" "Rendere XFCE la sessione predefinita di $USER?" "$def" || return 0
    if sudo busctl call org.freedesktop.Accounts "$percorso" org.freedesktop.Accounts.User SetXSession s xfce; then
        sudo busctl call org.freedesktop.Accounts "$percorso" org.freedesktop.Accounts.User SetSession s xfce 2>/dev/null || true
        ok "Default session: XFCE" "Sessione predefinita: XFCE"
    else
        avviso "Cannot set it: choose Xfce on the login screen (then it stays that way)." \
               "Non riesco a impostarla: scegli Xfce alla schermata di accesso (poi resta quella)."
    fi
}

xsessionrc() {
    blocco_file "$HOME/.xsessionrc" "agents-pc-setup xsessionrc" "$(cat "$LINUX_SETUP_DIR/desktop/xfce/xsessionrc")"
    ok "~/.xsessionrc: X11 sessions other than GNOME start even after GNOME (agents-pc-setup block)" \
       "~/.xsessionrc: le sessioni X11 diverse da GNOME partono anche dopo GNOME (blocco agents-pc-setup)"
}

pannello() {
    chiedi_sn desktop.pannello "Ubuntu-style XFCE panel (pinned apps at the bottom, windows at the top; a copy of the old one)?" \
        "Pannello di XFCE stile Ubuntu (app fisse in basso, finestre in alto; copia di quello di prima)?" S || return 0
    if in_sessione_xfce; then
        bash "$LINUX_SETUP_DIR/desktop/xfce/install.sh"
    else
        bash "$LINUX_SETUP_DIR/desktop/xfce/install.sh" --at-next-login
    fi
}

# ---------- GNOME (Debian) ----------
# dconf of this user, also from ssh or before the first graphical login (then on a bus of its own)
dconf_utente() {
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        dconf "$@"
    elif [ -S "/run/user/$(id -u)/bus" ]; then
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus" dconf "$@"
    else
        dbus-run-session -- dconf "$@"
    fi
}

# adds the two extensions to the ones already enabled: prints the new list, in the format of dconf
estensioni_gnome() {  # $1 the list now ("" or @as [] = none)
    python3 - "$1" "${ESTENSIONI_GNOME[@]}" <<'PY'
import ast, sys
now = sys.argv[1].replace("@as", "").strip()
exts = ast.literal_eval(now) if now else []
print(exts + [e for e in sys.argv[2:] if e not in exts])
PY
}

gnome_come_ubuntu() {
    local estensioni copia
    chiedi_sn desktop.gnome-ubuntu "Give GNOME the look it has on Ubuntu (dock on the left, tray icons, dark Yaru theme)?" \
        "Dare a GNOME l'aspetto che ha su Ubuntu (dock a sinistra, icone nella barra, tema Yaru scuro)?" "$1" || return 0
    installa_se_esistono "${PACCHETTI_GNOME_UBUNTU[@]}"
    if ! ha dconf || ! installato gnome-shell-extension-dashtodock; then
        avviso "GNOME look: packages missing, skipping." "Aspetto di GNOME: mancano dei pacchetti, salto."
        return 0
    fi
    if [ -f "$CONFIG_DIR/gnome-before.dconf" ]; then
        # already applied once: what you changed afterwards stays yours
        ok "GNOME: Ubuntu look already applied" "GNOME: aspetto di Ubuntu gia' applicato"
        return 0
    fi
    copia="$STATO_DIR/gnome-before.dconf"
    dconf_utente dump /org/gnome/ > "$copia"
    estensioni="$(estensioni_gnome "$(dconf_utente read /org/gnome/shell/enabled-extensions)")"
    dconf_utente load /org/gnome/ <<EOF
[shell]
enabled-extensions=$estensioni
disable-user-extensions=false

[shell/extensions/dash-to-dock]
dock-position='LEFT'
dock-fixed=true
extend-height=true
dash-max-icon-size=48
click-action='focus-or-previews'

[desktop/interface]
gtk-theme='Yaru-dark'
icon-theme='Yaru'
color-scheme='prefer-dark'

[desktop/wm/preferences]
button-layout=':minimize,maximize,close'
EOF
    install -m 0600 "$copia" "$CONFIG_DIR/gnome-before.dconf"
    ok "GNOME: Ubuntu look applied (the settings before: $CONFIG_DIR/gnome-before.dconf)" \
       "GNOME: aspetto di Ubuntu applicato (le impostazioni di prima: $CONFIG_DIR/gnome-before.dconf)"
    da_fare "Log out and back in to GNOME: the dock and the tray icons show up from the next login" \
            "Esci e rientra in GNOME: la dock e le icone nella barra compaiono dal prossimo accesso"
    annota "✅ desktop: GNOME with the look of Ubuntu" "✅ desktop: GNOME con l'aspetto di Ubuntu"
}

gnome_debian() {
    local dm
    e_debian || return 0
    if ha gnome-shell; then
        # the installer's GNOME: nobody asked for a change of look
        if [ "$(scelta desktop.gnome)" = si ]; then gnome_come_ubuntu S; else gnome_come_ubuntu N; fi
        return 0
    fi
    info "GNOME: the desktop of Ubuntu, nicer and heavier than XFCE (better with more than 8 GB of RAM)." \
         "GNOME: il desktop di Ubuntu, piu' curato e piu' pesante di XFCE (meglio con piu' di 8 GB di RAM)."
    chiedi_sn desktop.gnome "Install GNOME?" "Installare GNOME?" N || return 0
    dm="$(gestore_accesso)"
    if [ "$SUDO_OK" = 1 ] && [ "$dm" != nessuno ]; then
        printf '%s shared/default-x-display-manager select %s\n' gdm3 "$dm" lightdm "$dm" | sudo debconf-set-selections
    fi
    installa_pacchetti "${PACCHETTI_GNOME[@]}"
    ha gnome-shell || return 0
    da_fare "Reboot: the login screen comes up, choose the GNOME session there" \
            "Riavvia: parte la schermata di accesso, li' scegli la sessione GNOME"
    gnome_come_ubuntu S
}

sezione_desktop() {
    local d dm
    gnome_debian
    if ! ha_xfce; then
        d="$(desktop_installati)"
        info "Installed desktops: $d. XFCE is added alongside: choose the session on the login screen." \
             "Desktop installati: $d. XFCE si aggiunge: alla schermata di accesso scegli la sessione."
        if ! chiedi_sn desktop.xfce "Install XFCE?" "Installare XFCE?" S; then
            info "XFCE not installed: skipping the rest of the section." "XFCE non installato: salto il resto della sezione."
            return 0
        fi
    fi
    installa_xfce
    installa_se_esistono "${PACCHETTI_TEMA[@]}"
    sessione_predefinita
    xsessionrc
    pannello
    d="$(desktop_installati)"
    dm="$(nome_gestore_accesso)"
    annota "✅ desktop: XFCE ($d), login manager $dm" "✅ desktop: XFCE ($d), gestore dell'accesso $dm"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    esegui_da_sola sezione_desktop "$@"
fi
