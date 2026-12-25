# Conception du prototype : objectifs, décisions, hors prototype (§1 à §3)

## 1. Ce que le prototype doit prouver

1. **La conduite est agréable** à la manette, au clavier et au tactile.
2. **Une course complète fonctionne** : départ, tours, classement, arrivée, avec des bots crédibles.
3. **L'écran partagé à 2, 3 et 4 joueurs** tourne correctement sur PC.
4. **Le mobile tient** : la course tourne de façon fluide sur un téléphone Android courant (milieu de gamme récent), avec des commandes tactiles jouables.
5. **Les systèmes génériques marchent** : on peut ajouter un objet, une capacité ou un kart en créant un fichier de données, sans toucher au code.
6. **L'architecture est prête pour le réseau** : prouvé par un système de replay (voir §4.3).

Si ces six points sont validés, on garde la base et on construit le jeu dessus.

---

## 2. Décisions actées

| Sujet | Décision |
|---|---|
| Moteur | **Godot 4** (dernière version stable au démarrage, puis figée) |
| Langage | **GDScript typé** : le mieux supporté pour l'export mobile |
| Conduite | **Arcade codée à la main** (rayons vers le sol), une seule pour PC et mobile |
| Moteur physique | **Jolt**, intégré à Godot. Tranché au début de l'étape 1 : voir [decision-moteur-physique.md](../decision-moteur-physique.md) |
| Réseau | **Préparé dans l'architecture dès le début**, codé après le prototype |
| Plateformes | **PC + Android dès le prototype** (iOS plus tard, il faut un Mac pour le compiler) |
| Joueurs | Nombre de karts **paramétrable**. Cible 8, test à 12 sur téléphone |
| Écran partagé | **PC seulement**, jusqu'à 4 joueurs |
| Jeu ensemble sur mobile | Wi-Fi local et parties en ligne, **après le prototype** |
| Code | Écrit par l'IA. La qualité passe par les **tests automatiques** et **des sessions de jeu**, pas par la relecture |

## 3. Hors du prototype

Rien de ceci n'est abandonné, c'est seulement repoussé :

- jeu en ligne, Wi-Fi local, matchmaking, serveurs ;
- personnages définitifs, style graphique, personnages avec visages ou non ;
- modes de jeu autres que la course simple ;
- progression, déblocages, modèle économique ;
- musique (bruitages seulement dans le prototype) ;
- iOS, consoles.

---

