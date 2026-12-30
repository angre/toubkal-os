#!/usr/bin/env bash
# Vérifie, avant la construction de l'ISO, que les thèmes Toubkal-Light et
# Toubkal-Dark, leurs
# icônes, leurs fonds d'écran et tous les fichiers référencés par la
# configuration sont présents et valides.
#
# Usage : scripts/validate-theme.sh        (ou : make validate)
# Code de sortie : 0 si tout est correct, 1 si au moins une erreur.
set -uo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ROOT="$REPO/config/includes.chroot"
DEB="$REPO/config/packages.chroot/toubkal-artwork_1.0.0_all.deb"
THEMES="Toubkal-Light Toubkal-Dark"
THEME=Toubkal-Dark   # Thème sombre par défaut

ERRORS=0; WARNINGS=0; CHECKS=0
if [ -t 1 ]; then R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'; else R= G= Y= B= N=; fi
ok()      { CHECKS=$((CHECKS+1)); [ "${VERBOSE:-0}" = 1 ] && echo "  ${G}OK${N}    $*"; return 0; }
fail()    { CHECKS=$((CHECKS+1)); ERRORS=$((ERRORS+1)); echo "  ${R}ERREUR${N} $*"; }
warn()    { WARNINGS=$((WARNINGS+1)); echo "  ${Y}ATTENTION${N} $*"; }
section() { echo "${B}== $*${N}"; }
rel()     { echo "${1#$REPO/}"; }

# Contenu du paquet toubkal-artwork (installé dans l'ISO), pour les chemins
# qui ne sont pas dans config/includes.chroot.
DEB_LIST=""
if [ -f "$DEB" ] && command -v dpkg-deb >/dev/null 2>&1; then
  DEB_LIST=$(dpkg-deb -c "$DEB" | awk '{print $6}' | sed 's|^\./|/|')
elif [ -f "$DEB" ] && command -v ar >/dev/null 2>&1; then
  DATA=$(ar t "$DEB" | grep '^data\.tar' | head -1)
  [ -n "$DATA" ] && DEB_LIST=$(ar p "$DEB" "$DATA" | tar -t -a -f - 2>/dev/null || ar p "$DEB" "$DATA" | tar -tJ 2>/dev/null) || true
  DEB_LIST=$(sed 's|^\./|/|' <<<"$DEB_LIST")
fi

need_file() { # chemin_absolu [description]
  if [ -f "$1" ] && [ -s "$1" ]; then ok "$(rel "$1")"
  elif [ -f "$1" ]; then fail "fichier vide : $(rel "$1")${2:+ ($2)}"
  else fail "fichier manquant : $(rel "$1")${2:+ ($2)}"; fi
}
need_dir() { [ -d "$1" ] && ok "$(rel "$1")/" || fail "dossier manquant : $(rel "$1")/${2:+ ($2)}"; }
need_png() { # vérifie la signature PNG et, si possible, les dimensions attendues
  need_file "$1" "${3:-}" || return 0
  [ -f "$1" ] || return 0
  if [ "$(head -c 8 "$1" | od -An -tx1 | tr -d ' \n')" != "89504e470d0a1a0a" ]; then
    fail "pas une image PNG valide : $(rel "$1")"; return 0
  fi
  if [ -n "${2:-}" ]; then
    local wh; wh=$(od -An -tu1 -j16 -N8 "$1" | awk '{printf "%dx%d", $1*16777216+$2*65536+$3*256+$4, $5*16777216+$6*65536+$7*256+$8}')
    [ "$wh" = "$2" ] || fail "taille inattendue pour $(rel "$1") : $wh au lieu de $2"
  fi
}
need_exec() {
  need_file "$1" || return 0
  if [ -x "$1" ]; then return 0; fi
  # Certains espaces de travail ne conservent pas le bit exécutable : le mode
  # Git reste alors la source de vérité pour les fichiers déjà suivis.
  local relpath mode
  relpath=${1#$REPO/}
  mode=$(git -C "$REPO" ls-files -s -- "$relpath" 2>/dev/null | awk 'NR==1 {print $1}')
  [ "$mode" = 100755 ] || fail "non exécutable : $(rel "$1") (chmod +x)"
}

# Un chemin absolu du système cible (ex. /usr/share/...) doit exister soit
# dans config/includes.chroot, soit dans le paquet toubkal-artwork.
need_target() { # chemin_cible source_de_la_référence
  local p="$1" src="$2"
  if [ -e "$ROOT$p" ]; then ok "$p (référencé par $src)"
  elif [ -n "$DEB_LIST" ] && grep -qxF "$p" <<<"$DEB_LIST"; then ok "$p (paquet toubkal-artwork, référencé par $src)"
  elif [[ "$p" == *toubkal-light* || "$p" == *Toubkal-Light* || "$p" == *toubkal-dark* || "$p" == *Toubkal-Dark* ]]; then
    fail "$p référencé par $src est introuvable dans config/includes.chroot"
  elif [ -z "$DEB_LIST" ] && [[ "$p" == /usr/share/* || "$p" == /usr/bin/toubkal-* ]]; then
    warn "$p référencé par $src : absent de includes.chroot, présence dans toubkal-artwork non vérifiable (dpkg-deb et ar absents)"
  else fail "$p référencé par $src est introuvable"; fi
}

check_theme() { # Nom_du_thème
local THEME="$1" T="$ROOT/usr/share/themes/$1" I="$ROOT/usr/share/icons/$1"
section "Thème $THEME"
need_dir "$T"
need_file "$T/index.theme"
grep -q "^Name=$THEME$" "$T/index.theme" 2>/dev/null && ok "index.theme : Name=$THEME" || fail "index.theme ne déclare pas Name=$THEME"
for f in gtk-3.0/gtk.css gtk-4.0/gtk.css gtk-2.0/gtkrc xfce4-panel/panel.css plank/dock.theme; do need_file "$T/$f"; done
# Un settings.ini dans le dossier d'un thème GTK 3 fait boucler GTK au
# chargement du thème : toutes les applications GTK 3 se figent.
[ -e "$T/gtk-3.0/settings.ini" ] && fail "$(rel "$T")/gtk-3.0/settings.ini doit être supprimé (bloque les applications GTK 3)" || ok "pas de settings.ini dans $THEME/gtk-3.0"
grep -q 'gtk-contained\(-dark\)\?\.css' "$T/gtk-3.0/gtk.css" 2>/dev/null && ok "gtk-3.0 importe la base Adwaita" || fail "gtk-3.0/gtk.css n'importe pas la base Adwaita"
need_file "$ROOT/usr/share/plank/themes/$THEME/dock.theme"

section "Décorations de fenêtres Xfwm4 ($THEME)"
need_file "$T/xfwm4/themerc"
for st in active inactive; do
  for n in 1 2 3 4 5; do need_file "$T/xfwm4/title-$n-$st.xpm"; done
  for part in top-left top-right left right bottom bottom-left bottom-right; do need_file "$T/xfwm4/$part-$st.xpm"; done
done
for b in close hide maximize maximize-toggled; do
  for st in active inactive prelight pressed; do need_file "$T/xfwm4/$b-$st.xpm"; done
done
for x in "$T"/xfwm4/*.xpm; do
  [ -f "$x" ] || continue
  head -1 "$x" | grep -q '/\* XPM \*/' || fail "en-tête XPM invalide : $(rel "$x")"
done

section "Icônes $THEME"
need_file "$I/index.theme"
DIRS=$(sed -n 's/^Directories=//p' "$I/index.theme" 2>/dev/null | tr ',' ' ')
[ -n "$DIRS" ] || fail "index.theme des icônes : Directories= vide"
for d in $DIRS; do
  need_dir "$I/$d"
  grep -q "^\[$d\]$" "$I/index.theme" || fail "index.theme des icônes : section [$d] absente"
done
for s in 16 22 24 32 48 64 128 256 512; do
  for n in distributor-logo-toubkal start-here; do
    need_png "$I/${s}x${s}/apps/$n.png" "${s}x${s}"
  done
done
INHERITS=$(sed -n 's/^Inherits=//p' "$I/index.theme" 2>/dev/null)
case ",$INHERITS," in *,Toubkal-Atlas,*) need_target /usr/share/icons/Toubkal-Atlas/index.theme "Inherits des icônes";; esac
}
for th in $THEMES; do check_theme "$th"; done
for s in 48 128 256; do need_png "$ROOT/usr/share/icons/hicolor/${s}x${s}/apps/distributor-logo-toubkal.png" "${s}x${s}"; done
need_png "$ROOT/usr/share/pixmaps/toubkal-logo.png"
need_png "$ROOT/usr/share/pixmaps/distributor-logo-toubkal.png"

section "Fonds d'écran"
for th in $THEMES; do
  slug=${th,,}
  need_png "$ROOT/usr/share/backgrounds/toubkal/$slug-4k.png" 3840x2160
  need_png "$ROOT/usr/share/backgrounds/toubkal/$slug-1080p.png" 1920x1080
done

section "Démarrage Plymouth"
for th in $THEMES; do
  slug=${th,,}; P="$ROOT/usr/share/plymouth/themes/$slug"
  need_file "$P/$slug.plymouth"
  need_file "$P/$slug.script"
  for k in ImageDir ScriptFile; do
    v=$(sed -n "s/^$k=//p" "$P/$slug.plymouth" 2>/dev/null)
    [ -n "$v" ] && need_target "$v" "$slug.plymouth ($k)" || fail "$slug.plymouth : $k absent"
  done
  for img in $(grep -o 'Image("[^"]*")' "$P/$slug.script" 2>/dev/null | sed 's/Image("\(.*\)")/\1/'); do
    need_png "$P/$img" "" "chargé par $slug.script"
  done
done
th=$(sed -n 's/^Theme=//p' "$ROOT/etc/plymouth/plymouthd.conf" 2>/dev/null)
[ "$th" = toubkal-dark ] && ok "plymouthd.conf : Theme=toubkal-dark" || fail "plymouthd.conf : Theme=$th (attendu toubkal-dark)"

section "Références dans la configuration"
X="$ROOT/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml"
check_value() { # fichier motif valeur_attendue
  grep -q "$2\"[^>]*value=\"$3\"" "$1" 2>/dev/null && ok "$(rel "$1") : $3" || fail "$(rel "$1") n'utilise pas $3"
}
check_value "$X/xsettings.xml" 'name="ThemeName' "$THEME"
check_value "$X/xsettings.xml" 'name="IconThemeName' "$THEME"
check_value "$X/xfwm4.xml" 'name="theme' "$THEME"
for p in $(grep -o 'value="/[^"]*"' "$X/xfce4-desktop.xml" | sed 's/value="\(.*\)"/\1/' | sort -u); do need_target "$p" xfce4-desktop.xml; done
GREETER="$ROOT/etc/lightdm/lightdm-gtk-greeter.conf"
for k in background default-user-image logo; do
  v=$(sed -n "s/^$k=//p" "$GREETER" 2>/dev/null); [ -n "$v" ] && need_target "$v" "lightdm-gtk-greeter.conf ($k)"
done
for k in theme-name icon-theme-name; do
  v=$(sed -n "s/^$k=//p" "$GREETER" 2>/dev/null)
  [ "$v" = "$THEME" ] && ok "lightdm-gtk-greeter.conf : $k=$THEME" || fail "lightdm-gtk-greeter.conf : $k=$v (attendu $THEME)"
done
for desk in "$ROOT"/etc/xdg/autostart/*.desktop; do
  [ -f "$desk" ] || continue
  e=$(sed -n 's/^Exec=//p' "$desk" | awk '{print $1}')
  [ -n "$e" ] && need_target "$e" "$(basename "$desk")"
done
for mode in light dark; do
  cmd="$ROOT/usr/bin/toubkal-apply-$mode-theme"
  need_exec "$cmd"
  for v in $(grep -o '/usr/share/[^" ]*' "$cmd" 2>/dev/null | sort -u); do need_target "$v" "toubkal-apply-$mode-theme"; done
  app="$ROOT/usr/share/applications/toubkal-theme-$mode.desktop"
  need_file "$app" "entrée de menu"
  e=$(sed -n 's/^Exec=//p' "$app" 2>/dev/null | awk '{print $1}')
  [ "$e" = "toubkal-apply-$mode-theme" ] && ok "$(basename "$app") lance toubkal-apply-$mode-theme" || fail "$(basename "$app") : Exec=$e (attendu toubkal-apply-$mode-theme)"
done
need_png "$ROOT/usr/share/pixmaps/toubkal-logo-dark.png"

section "Paramètres : aperçu comparatif des thèmes"
CH="$ROOT/usr/bin/toubkal-theme-chooser"
need_exec "$CH"
head -1 "$CH" 2>/dev/null | grep -q python3 && ok "toubkal-theme-chooser : interpréteur python3" || fail "toubkal-theme-chooser : première ligne #!/usr/bin/env python3 attendue"
if command -v python3 >/dev/null 2>&1 && [ -f "$CH" ]; then
  python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$CH" 2>/dev/null && ok "toubkal-theme-chooser : syntaxe Python valide" || fail "toubkal-theme-chooser : erreur de syntaxe Python"
fi
for th in $THEMES; do
  slug=${th,,}
  need_png "$ROOT/usr/share/toubkal/theme-previews/$slug.png" 960x540 "aperçu affiché dans les Paramètres"
  grep -q "\"$th\"" "$CH" 2>/dev/null && ok "toubkal-theme-chooser propose $th" || fail "toubkal-theme-chooser ne propose pas $th"
  grep -q "toubkal-apply-" "$CH" 2>/dev/null || fail "toubkal-theme-chooser n'appelle pas toubkal-apply-*-theme"
done
APP="$ROOT/usr/share/applications/toubkal-theme-chooser.desktop"
need_file "$APP" "entrée des Paramètres"
[ "$(sed -n 's/^Exec=//p' "$APP" 2>/dev/null | awk '{print $1}')" = toubkal-theme-chooser ] && ok "toubkal-theme-chooser.desktop lance toubkal-theme-chooser" || fail "toubkal-theme-chooser.desktop : Exec doit être toubkal-theme-chooser"
grep -q '^Categories=.*X-XFCE-SettingsDialog' "$APP" 2>/dev/null && ok "toubkal-theme-chooser.desktop visible dans le Gestionnaire de paramètres Xfce" || fail "toubkal-theme-chooser.desktop : catégorie X-XFCE-SettingsDialog absente"
grep -q 'python3-gi' "$REPO/scripts/rebuild-iso.sh" && ok "rebuild-iso.sh installe python3-gi" || fail "rebuild-iso.sh n'installe pas python3-gi (requis par toubkal-theme-chooser)"
CB="$ROOT/usr/share/calamares/branding/toubkalos"
need_file "$CB/branding.desc"
for img in $(sed -n 's/^ *\(productIcon\|productLogo\|productWelcome\): *//p' "$CB/branding.desc" | sort -u); do
  need_png "$CB/$img" "" "branding.desc Calamares"
done
need_exec "$REPO/config/hooks/live/0100-set-plymouth-theme.chroot"
grep -q 'toubkal-dark' "$REPO/config/hooks/live/0100-set-plymouth-theme.chroot" && ok "hook Plymouth sélectionne toubkal-dark" || fail "le hook 0100 ne sélectionne pas toubkal-dark"
for v in $(grep -o '/usr/share/plymouth/themes/toubkal-dark/[^ "]*' "$REPO/scripts/rebuild-iso.sh" | sort -u); do need_target "$v" rebuild-iso.sh; done
need_file "$DEB" "paquet toubkal-artwork installé par rebuild-iso.sh"

section "Bureau multilingue, navigateur et installateur"
for f in \
  /usr/bin/toubkal-installer \
  /usr/bin/toubkal-auto-installer \
  /usr/share/applications/toubkal-installer.desktop \
  /etc/skel/Desktop/install-toubkalos.desktop \
  /etc/xdg/autostart/toubkal-installer.desktop \
  /etc/default/keyboard \
  /etc/default/locale \
  /etc/locale.gen \
  /etc/xdg/xfce4/helpers.rc \
  /etc/skel/.config/xfce4/helpers.rc \
  /etc/skel/.config/mimeapps.list \
  /etc/skel/.mozilla/firefox/profiles.ini \
  /etc/skel/.mozilla/firefox/toubkal.default/user.js; do
  need_file "$ROOT$f"
done
for script in toubkal-installer toubkal-auto-installer; do
  sh -n "$ROOT/usr/bin/$script" && ok "$script : syntaxe valide" || fail "$script : erreur de syntaxe shell"
done
grep -q '^Exec=/usr/bin/toubkal-installer$' "$ROOT/usr/share/applications/toubkal-installer.desktop" && ok "lanceur Calamares correct" || fail "toubkal-installer.desktop : Exec incorrect"
grep -q '^Name\[ar\]=' "$ROOT/usr/share/applications/toubkal-installer.desktop" && ok "lanceur d'installation traduit en arabe" || fail "nom arabe absent du lanceur d'installation"
grep -q '^XKBLAYOUT="fr,ara,us"$' "$ROOT/etc/default/keyboard" && ok "claviers français, arabe et anglais" || fail "configuration des claviers incorrecte"
grep -q '^ar_MA.UTF-8 UTF-8$' "$ROOT/etc/locale.gen" && ok "locale ar_MA.UTF-8" || fail "locale ar_MA.UTF-8 absente"
grep -q '^WebBrowser=firefox$' "$ROOT/etc/xdg/xfce4/helpers.rc" && ok "Firefox navigateur par défaut" || fail "Firefox n'est pas le navigateur Xfce par défaut"
grep -q 'firefox-locale-ar' "$REPO/scripts/rebuild-iso.sh" && ok "traduction arabe de Firefox installée au build" || fail "firefox-locale-ar absent du build"
grep -q 'calamares-settings-lubuntu' "$REPO/scripts/rebuild-iso.sh" && ok "séquence Calamares Ubuntu complète au build" || fail "configuration Calamares Ubuntu absente du build"
for entry in 'toubkal-install' 'locale=ar_MA.UTF-8' 'locale=fr_FR.UTF-8'; do
  grep -q "$entry" "$REPO/config/bootloaders/grub-pc/grub.cfg" && ok "menu GRUB : $entry" || fail "menu GRUB incomplet : $entry"
done

echo
if [ "$ERRORS" -eq 0 ]; then
  echo "${G}${B}Validation réussie${N} : $CHECKS vérifications, $WARNINGS avertissement(s). Les thèmes $THEMES sont prêts pour la construction de l'ISO."
  exit 0
fi
echo "${R}${B}Validation échouée${N} : $ERRORS erreur(s) sur $CHECKS vérifications, $WARNINGS avertissement(s)."
echo "Corrigez les fichiers ci-dessus avant de lancer « make »."
exit 1
