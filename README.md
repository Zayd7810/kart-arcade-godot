# Projet Kart

Prototype de jeu de kart arcade en 3D pour PC, avec un export Android, fait avec Godot 4.7.2 et GDScript typé.

![Course sur le circuit de l’île](docs/images/course-ile.jpg)

## Dans le jeu

- Courses complètes contre des bots de trois niveaux, sur plusieurs circuits (relief, pont, looping, mur, bifurcations).
- Écran partagé de 2 à 4 joueurs et parties en réseau local entre PC.
- Une cinquantaine de fiches d'objets, et des personnages ayant chacun une capacité spéciale.
- Contre-la-montre, grand prix, élimination, et relecture des courses.

![Écran partagé à deux joueurs](docs/images/ecran-partage.jpg)

## Choix techniques

- **Simulation reproductible :** la course tourne à 60 pas par seconde et tout le hasard vient d'un générateur à graine. Une course rejouée depuis ses commandes redonne la même course sur la même machine, et les tests le vérifient.
- **Réseau :** deux processeurs différents ne calculent pas exactement la même course. Chaque PC simule donc son propre kart et l'envoie ; l'hôte arbitre le départ, le classement et les objets.
- **Contenu en données :** un objet, un deck ou un type de kart s'ajoute par un fichier `.tres`, sans toucher au code.
- **Tests automatiques :** plus de 1 200 tests GUT, dont des courses entières jouées sans affichage.

Détails : [architecture](docs/conception/architecture.md), [objectifs du prototype](docs/conception/objectifs.md), [choix du moteur physique](docs/decision-moteur-physique.md), [notes techniques](docs/technique.md).

## Comment il a été fait

Le code est écrit par des agents d'IA (Claude, Codex, Gemini) que je pilote. Mon rôle : la conception du jeu, les règles et les arbitrages techniques, le découpage du travail, les essais en jeu et la validation. La qualité est contrôlée par les tests automatiques et par la comparaison de courses de référence avant et après chaque changement.

## Lancer le jeu

1. Installer [Godot 4.7.2](https://godotengine.org/download).
2. Ouvrir `game/project.godot`, puis appuyer sur F5.

Pour lancer les tests sous Windows, indiquer le chemin de Godot dans la variable `GODOT`, puis exécuter `scripts\tests.cmd`.

## Limite connue

Sur un téléphone de milieu de gamme, le jeu tourne à 16–19 images par seconde avec 8 karts. Le calcul de trajectoire des bots est le premier poste à optimiser.

## Ressources tierces

- Sons : licence CC0, liste et auteurs dans [game/audio/sons/LICENCE.md](game/audio/sons/LICENCE.md).
- Décor pirate : Kenney, licence CC0.
- Tests : [GUT](https://github.com/bitwes/Gut), licence MIT.
- Pilotes en 3D : générés avec TRELLIS à partir d'images créées par IA, puis allégés dans Blender.
