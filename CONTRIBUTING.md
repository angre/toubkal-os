# Contribuer

Chaque changement doit répondre à une issue, rester dans son périmètre, ajouter
ou mettre à jour un test pertinent et arriver par pull request. Ne pas fusionner
directement dans `main`.

Avant d'ouvrir une PR, exécuter :

```sh
make lint
make test-packages
git diff --check
```

Ne jamais ajouter d'ISO, de chroot, de cache APT, de clé, de jeton, de fichier
`.env` ni de journal contenant des identifiants. Les actions GitHub doivent être
épinglées sur un SHA complet. Toute modification de construction d'image doit
indiquer le runner utilisé et joindre les journaux pertinents.
