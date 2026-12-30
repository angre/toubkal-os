# Toubkal OS (Atlas Edition)

**[Français]**  
Toubkal OS est un système d'exploitation GNU/Linux open source basé sur Ubuntu 24.04 LTS. Porté par des origines marocaines pour l'Afrique tout entière et le monde, Toubkal OS est spécialement conçu pour les développeurs, ingénieurs et professionnels. Il intègre l'environnement graphique **Xfce Atlas**, l'installeur intuitif **Calamares** et un support multilingue complet (Français, Anglais et Arabe).

**[English]**  
Toubkal OS is an open source GNU/Linux operating system based on Ubuntu 24.04 LTS. Rooted in Morocco for the whole of Africa and beyond, Toubkal OS is engineered for developers, engineers, and professionals. It features the **Xfce Atlas** desktop environment, the intuitive **Calamares** installer, and full multilingual support (French, English, and Arabic).

**[العربية]**  
نظام توبقال (Toubkal OS) هو نظام تشغيل مفتوح المصدر بناءً على توزيعة أوبونتو 24.04. ينبع من جذور مغربية ليخدم إفريقيا بأسرها والعالم، وهو مصمم خصيصاً للمطورين والمهندسين والمهنيين. يضم واجهة سطح المكتب Xfce Atlas، ومثبت Calamares السهل، مع دعم كامل للغات الفرنسية والإنجليزية والعربية.

## Téléchargement / Download / التنزيل

**ISO officielle ToubkalOS 1.1 (Atlas Dark — image hybride BIOS/UEFI) :**
[`ToubkalOS-1.0-Atlas.iso`](https://github.com/angre/toubkal-os/releases/download/v1.0/ToubkalOS-1.0-Atlas.iso) — [page de la release](https://github.com/angre/toubkal-os/releases/tag/v1.0)

Le nom du fichier est conservé pour compatibilité avec le workflow de publication existant ; l’image contient bien ToubkalOS 1.1 Atlas Dark.

[Vérifier le fichier SHA-256](https://github.com/angre/toubkal-os/releases/download/v1.0/ToubkalOS-1.0-Atlas.iso.sha256) avant de graver la clé USB.

Clé USB : l'image est hybride, une simple copie bit-à-bit suffit — `dd`, Ventoy, ou le « Créateur de disque de démarrage » d'Ubuntu.
**[English]** Download the corrected hybrid image above; write it to a USB stick with `dd`, Ventoy, or any USB writer.
**[العربية]** حمّل ملف ISO أعلاه وانسخه مباشرة على قرص USB.

## Fonctionnalités / Features / الميزات
- **Bureau Xfce Atlas / Xfce Atlas Desktop / واجهة سطح المكتب** : Léger, moderne, rapide et élégant.
- **Installeur Calamares / Calamares Installer / مثبت النظام** : Installation simple et rapide sur disque.
- **Multilingue / Multilingual / تعدد اللغات** : Prise en charge native du Français, de l'Anglais et de l'Arabe.
- **Outils de développement / Developer Tools / أدوات التطوير** : Make, live-build, debootstrap et outils essentiels.

## Nouveautés de ToubkalOS 1.1

- **Toubkal-Dark par défaut** sur le bureau, l’écran de connexion, le démarrage, Firefox et Calamares.
- **Français, Arabe et Anglais** : locales générées, traductions du bureau et de Firefox, polices arabes et clavier configurable. La session live démarre en français ; le menu de démarrage propose aussi l’arabe et l’anglais.
- **Clavier multilingue** : Français / Arabe / Anglais, bascule par **Alt+Maj**.
- **Firefox natif** avec ses traductions française et arabe, sans dépendance au lanceur Snap d’Ubuntu.
- **Installer ToubkalOS** est visible sur le bureau. Le menu de démarrage propose aussi une entrée d’installation directe avec Calamares.
- **Contrôles de publication** : le build s’arrête si Firefox, les locales arabes, le thème sombre ou les étapes d’installation sont absents.

## Thème Toubkal-Light / Toubkal-Light theme / سمة توبقال الفاتحة

Toubkal-Light est le thème clair optionnel : fond blanc, accents rouge Toubkal (#C1272D) et vert Atlas (#006233), logo officiel partout (écran de démarrage Plymouth, écran de connexion, fond d'écran, menu, installeur Calamares).

| Élément | Emplacement |
| --- | --- |
| GTK 3/4 + Xfwm4 + panneau | `/usr/share/themes/Toubkal-Light` |
| Icônes avec le logo | `/usr/share/icons/Toubkal-Light` |
| Fond d'écran | `/usr/share/backgrounds/toubkal/toubkal-light-4k.png` |
| Démarrage Plymouth | `/usr/share/plymouth/themes/toubkal-light` |
| Dock Plank | `/usr/share/plank/themes/Toubkal-Light` |

Appliquer le thème dans une session : `toubkal-apply-light-theme`.

**Validation avant construction.** `make validate` (ou `./scripts/validate-theme.sh`) vérifie que les fichiers du thème, les décorations Xfwm4, les icônes (toutes tailles), les fonds d'écran, le thème Plymouth et chaque fichier référencé par la configuration (LightDM, Xfce, Calamares, autostart) sont présents et valides. `make` lance cette validation automatiquement et s'arrête en cas d'erreur, avant tout téléchargement. Options : `VERBOSE=1` affiche chaque vérification ; `SKIP_THEME_VALIDATION=1 make` la désactive. L'ancien thème Toubkal-Atlas-Light reste installé.

## Thème Toubkal-Dark / Toubkal-Dark theme / سمة توبقال الداكنة

Toubkal-Dark est le thème sombre « nuit de l'Atlas » et le thème par défaut de ToubkalOS 1.1, installé à côté de Toubkal-Light. Fond bleu nuit (#0E1218), accent principal vert Atlas (#1FA35C), rouge Toubkal (#E0464C) pour la fermeture et les actions destructives, or (#E0B341) pour les liens. Le logo est adapté au fond sombre (vert éclairci) et le fond d'écran montre un ciel étoilé au-dessus des crêtes de l'Atlas.

| Élément | Emplacement |
|---|---|
| GTK 2/3/4 + Xfwm4 + panneau | `/usr/share/themes/Toubkal-Dark` |
| Icônes avec le logo pour fond sombre | `/usr/share/icons/Toubkal-Dark` |
| Fond d'écran | `/usr/share/backgrounds/toubkal/toubkal-dark-4k.png` (et `-1080p`) |
| Démarrage Plymouth | `/usr/share/plymouth/themes/toubkal-dark` |
| Dock Plank | `/usr/share/plank/themes/Toubkal-Dark` |

Basculer entre les thèmes : **Paramètres → Thèmes Toubkal** (aperçu comparatif, voir ci-dessous), menu **Paramètres → Thème Toubkal sombre / Thème Toubkal clair**, ou en terminal `toubkal-apply-dark-theme` et `toubkal-apply-light-theme`. Écran de démarrage sombre (administrateur) : `sudo plymouth-set-default-theme -R toubkal-dark`. La validation (`make validate`) contrôle les deux thèmes.

### Aperçu comparatif dans les Paramètres / Theme comparison in Settings

**Paramètres → Thèmes Toubkal** (Gestionnaire de paramètres Xfce, section Personnel, ou commande `toubkal-theme-chooser`) affiche Toubkal-Light et Toubkal-Dark côte à côte avant toute modification : aperçu du bureau (cliquable pour l'agrandir), palette de couleurs avec codes hexadécimaux, tableau comparatif (fond d'écran, accent, panneau, démarrage) et badge « Thème actuel ». On choisit un thème, puis « Appliquer » demande une confirmation avant de lancer `toubkal-apply-light-theme` ou `toubkal-apply-dark-theme` ; le bouton est désactivé pour le thème déjà actif. `toubkal-theme-chooser --list` affiche les thèmes en terminal.

| Élément | Emplacement |
|---|---|
| Application (Python 3 + GTK 3) | `/usr/bin/toubkal-theme-chooser` |
| Entrée des Paramètres | `/usr/share/applications/toubkal-theme-chooser.desktop` |
| Aperçus 960×540 | `/usr/share/toubkal/theme-previews/toubkal-light.png`, `toubkal-dark.png` |

`rebuild-iso.sh` installe `python3-gi` et `gir1.2-gtk-3.0`, et `make validate` contrôle l'application, l'entrée des Paramètres et les aperçus.

**Correctif GTK 3.** Les fichiers `gtk-3.0/settings.ini` des thèmes faisaient se figer les applications GTK 3 au chargement du thème ; ils sont supprimés (la validation échoue s'ils réapparaissent). Les fonds de fenêtres, boutons principaux, cases et interrupteurs utilisent désormais bien les couleurs Toubkal au lieu de celles d'Adwaita.

## Construction de l'ISO / Building the ISO / بناء النظام

La construction répare et personnalise une ISO de base, synchronise le noyau avec les modules et génère une image hybride BIOS/UEFI.

```bash
git clone https://github.com/angre/toubkal-os.git
cd toubkal-os
sudo apt-get install curl xorriso squashfs-tools zstd grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed syslinux-common syslinux-utils isolinux mtools dosfstools
make
```

L'ISO et sa somme SHA-256 sont produites à la racine du projet. Pour utiliser une autre ISO de base :

```bash
make BASE_ISO=/chemin/vers/base.iso OUTPUT=/chemin/vers/ToubkalOS.iso
```
