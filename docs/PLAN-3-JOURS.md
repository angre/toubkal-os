# Plan de préparation sur trois jours

## Cible réaliste

En trois jours, livrer un dépôt prêt au développement et une preuve technique
initiale, pas une distribution complète ni une Alpha publique. Le document
opératoire prévoit une ISO en 48 heures, une installation hors ligne à J5 et
une Alpha à J12 ; ces jalons ne peuvent pas tous être ramenés à trois jours sans
réduire fortement le périmètre et conserver des risques importants.

## Jour 1 — Socle

- Valider Ubuntu 24.04 amd64, Xfce, live-build et le périmètre du prototype.
- Garder les sources, les tests et les recettes dans GitHub ; ne pas versionner
  d'ISO ni de secret.
- Utiliser `make lint` et `make test-packages` comme contrôles communs.
- Vérifier l'accès au runner de construction avant de lancer un build complet.

**Sortie :** CI source verte et exigences du prototype approuvées.

## Jour 2 — Première image

- Construire sur un runner isolé Ubuntu 24.04 disposant d'au moins 8 vCPU,
  16 Go de RAM, 120 Go de stockage et KVM pour les tests.
- Confirmer que les paquets existent dans noble ; joindre le manifeste et le
  SHA256 à l'artefact de CI.
- Vérifier l'amorçage BIOS et UEFI dans QEMU ; conserver les logs et limites.

**Sortie :** ISO de développement amorçable ou blocage précisément documenté.

## Jour 3 — Validation et lancement

- Corriger uniquement les problèmes bloquant la construction ou l'amorçage.
- Reproduire le build depuis le commit fusionné et vérifier sommes et manifeste.
- Créer les premières issues courtes pour l'installation Calamares, les packs
  hors ligne et les langues ; attribuer chacune à un responsable.

**Sortie :** prototype accepté pour poursuivre, ou plan de réduction explicite.

## Hors périmètre de ces trois jours

Installation fiable et hors ligne sur disque vierge, packs Education/Étudiant,
traductions FR/AR/EN complètes, signature de release, SBOM, tests matériels et
publication publique. Ces éléments exigent des builds et validations séparés.

## Bloqueurs actuels de l'environnement

La session de préparation dispose d'1 vCPU, de 3 Go de RAM et d'environ 9,5 Go
libres ; `/dev/kvm` n'est pas disponible. Elle ne répond donc pas au runner de
référence du guide. Utiliser un runner dédié avant d'évaluer une ISO ou ses
performances. Le smoke QEMU n'est pas encore automatisé et ne doit pas être
présenté comme réussi.
