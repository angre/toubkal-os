# Toubkal OS (Atlas Edition)

Toubkal OS est un système d'exploitation GNU/Linux open source basé sur Ubuntu 24.04 LTS, optimisé pour les développeurs et professionnels, doté de l'environnement graphique **Xfce Atlas** et de l'installeur graphique **Calamares**.

## Fonctionnalités incluses
- **Bureau Xfce Atlas** : Léger, moderne, rapide et personnalisé.
- **Installeur Calamares** : Installation simple, intuitive et rapide sur disque (partitionnement automatique ou manuel).
- **Outils de développement** : Make, live-build, debootstrap, outils graphiques et utilitaires essentiels.
- **Démarrage personnalisé** : Thème Plymouth et GRUB aux couleurs de Toubkal OS.

## Comment construire l'ISO
1. Cloner le dépôt :
   ```bash
   git clone https://github.com/angre/toubkal-os.git
   cd toubkal-os
   ```
2. Configurer et lancer le build live-build :
   ```bash
   make setup
   make build
   ```
3. L'ISO finale sera générée dans le répertoire courant. Vous pourrez la flasher sur une clé USB ou l'essayer en machine virtuelle !
