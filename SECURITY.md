# Sécurité

Ne publiez pas de vulnérabilité ou de secret dans une issue publique. Contactez
le propriétaire du dépôt via les fonctions de signalement privé de GitHub.

Ne placez jamais de clés, jetons, données personnelles ou fichiers `.env` dans
le dépôt, les prompts ou les journaux CI. Les tests de partitionnement et
d'installation doivent utiliser une VM jetable, jamais un disque réel.

Les changements qui touchent aux privilèges, au réseau, aux paquets système,
aux partitions ou aux releases nécessitent une revue humaine avant fusion.
