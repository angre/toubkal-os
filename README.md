# Toubkal OS (Atlas Edition)

**[Français]**  
Toubkal OS est un système d'exploitation GNU/Linux open source basé sur Ubuntu 24.04 LTS. Porté par des origines marocaines pour l'Afrique tout entière et le monde, Toubkal OS est spécialement conçu pour les développeurs, ingénieurs et professionnels. Il intègre l'environnement graphique **Xfce Atlas**, l'installeur intuitif **Calamares** et un support multilingue complet (Français, Anglais et Arabe).

**[English]**  
Toubkal OS is an open source GNU/Linux operating system based on Ubuntu 24.04 LTS. Rooted in Morocco for the whole of Africa and beyond, Toubkal OS is engineered for developers, engineers, and professionals. It features the **Xfce Atlas** desktop environment, the intuitive **Calamares** installer, and full multilingual support (French, English, and Arabic).

**[العربية]**  
نظام توبقال (Toubkal OS) هو نظام تشغيل مفتوح المصدر بناءً على توزيعة أوبونتو 24.04. ينبع من جذور مغربية ليخدم إفريقيا بأسرها والعالم، وهو مصمم خصيصاً للمطورين والمهندسين والمهنيين. يضم واجهة سطح المكتب Xfce Atlas، ومثبت Calamares السهل، مع دعم كامل للغات الفرنسية والإنجليزية والعربية.

## Fonctionnalités / Features / الميزات
- **Bureau Xfce Atlas / Xfce Atlas Desktop / واجهة سطح المكتب** : Léger, moderne, rapide et élégant.
- **Installeur Calamares / Calamares Installer / مثبت النظام** : Installation simple et rapide sur disque.
- **Multilingue / Multilingual / تعدد اللغات** : Prise en charge native du Français, de l'Anglais et de l'Arabe.
- **Outils de développement / Developer Tools / أدوات التطوير** : Make, live-build, debootstrap et outils essentiels.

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
