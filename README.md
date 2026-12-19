# Toubkal OS Atlas

Projet de distribution basée sur Ubuntu 24.04 LTS, amd64 et Xfce. Ce dépôt
contient les recettes de construction, les tests et la documentation ; aucune
ISO, clé ou donnée générée ne doit être versionnée.

## Objectif des trois jours

Le jalon réaliste en trois jours est un **prototype technique** : dépôt prêt,
contrôles automatiques verts, recette live-build testée et, sur un runner
adapté, une première ISO Live amorçable. Une installation Calamares hors ligne,
les packs, les traductions complètes et une Alpha publiable sont hors de ce
jalon. Le plan de travail et les critères de sortie sont dans
[`docs/PLAN-3-JOURS.md`](docs/PLAN-3-JOURS.md).

## Démarrer

Sur Ubuntu 24.04 amd64 :

```sh
sudo apt update
sudo apt install git make live-build debootstrap xorriso squashfs-tools \
  grub-pc-bin grub-efi-amd64-bin isolinux syslinux-common shellcheck python3
make help
make lint
make test-packages
```

La construction d'une ISO nécessite les privilèges root, un accès réseau aux
archives Ubuntu et plusieurs Go d'espace disque :

```sh
sudo make iso VERSION=0.1.0-dev
make manifest ISO=dist/toubkal-os-0.1.0-dev-amd64.iso
```

La configuration live-build est un point de départ à valider sur un runner
Ubuntu 24.04 dédié. Elle ne constitue pas encore une image installable et
n'inclut pas Calamares.

## Environnement de construction

Le runner de référence doit être Ubuntu 24.04 amd64, avec au moins 8 vCPU,
16 Go de RAM, 120 Go de stockage et KVM pour les tests QEMU. Ne pas utiliser
un runner auto-hébergé pour des branches ou PR non fiables. Les releases et
les modifications protégées restent soumises à une approbation humaine.
