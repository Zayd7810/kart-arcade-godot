# Décision : le moteur physique 3D est Jolt

*27/10/2026, début de l'étape 1. Réglage `physics/3d/physics_engine="Jolt Physics"` dans `game/project.godot`, vérifié par `game/tests/unit/test_project_settings.gd`.*

## Ce qu'on attend du moteur physique

La conduite est codée à la main (conception §4.4) : le moteur physique ne simule pas le kart. À chaque tick, il sert à :

- lancer les **rayons** vers le sol (hauteur, pente, type de surface) ;
- faire **glisser** le kart contre le sol et les murs (`move_and_collide`, la même requête que le `move_and_slide` du banc d'essai) ;
- rendre **toujours le même résultat** pour la même situation, sans quoi le replay (§4.3) est impossible.

## Mesures

PC fixe, Godot 4.7.2, sans fenêtre, en accéléré. Kart : boîte de 1,2 × 0,5 × 1,8 m à 30 m/s. Pour refaire les mesures : `tools\bench-physique\comparer.cmd`.

Calcul d'un kart par tick (rayons + glissement), sauf mention « tick complet » :

| Cas | GodotPhysics3D | Jolt |
|---|---|---|
| Un kart longe un mur en maillage fin | 318 µs | 83 µs |
| Un kart posé glisse sur un sol en maillage | 143 µs | 29 µs |
| Un kart longe un mur en blocs | 60 µs | 49 µs |
| Un kart posé glisse sur un sol en blocs | 27 µs | 33 µs |
| Un kart suspendu par ses 4 rayons, sans contact | 30 µs | 27 µs |
| 12 karts suspendus, tick complet | 269 µs | 320 µs |
| 24 karts suspendus, tick complet | 524 µs | 582 µs |
| Un rayon | 2,2 µs | 1,8 µs |

- **Replay** : avec les deux moteurs, une même suite de commandes redonne la même trajectoire au bit près, dans le même lancement (monde reconstruit entre-temps) comme d'un lancement à l'autre.
- **Accrocs** : aucun, avec les deux moteurs, dans tous les cas essayés : jointures entre blocs, arêtes internes d'un maillage, atterrissage d'un saut de 2,5 m, mur longé à 30 m/s.
- **Coût fixe** : dès qu'un corps bouge, Jolt ajoute environ 50 µs par tick, parce qu'il répartit son travail sur plusieurs cœurs. Sans contact, GodotPhysics3D est donc un peu moins cher.
- **Fiabilité des chiffres** : d'un passage à l'autre, les temps varient d'environ 10 %. Les écarts de 4 à 5 fois sont stables ; ceux de quelques dizaines de µs ne le sont pas (à 24 karts, le classement s'est inversé entre deux passages).

## Pourquoi Jolt

1. **Le pire cas coûte bien moins cher.** Jolt a un plancher un peu plus haut (environ 50 µs de plus par tick), mais dès qu'un kart touche un maillage, il est 4 à 5 fois moins cher. Or les vrais circuits sont des maillages, et en course les karts frottent les murs sans arrêt. Sur le PC, 12 karts contre un mur coûteraient environ 3,8 ms par tick avec GodotPhysics3D, contre 1 ms avec Jolt. Ce sont ces pics qui font chuter les images par seconde, et le téléphone « pire cas » est plusieurs fois plus lent que le PC : seul Jolt y laisse de la marge dans les 16,7 ms d'un tick (estimation, à confirmer sur le téléphone).
2. **C'est la direction prise par Godot** : depuis Godot 4.6, Jolt n'est plus expérimental et c'est le moteur des nouveaux projets. GodotPhysics3D reste pour la compatibilité des anciens.
3. **Il est bien présent sur Android** : vérifié dans les modèles d'export 4.7.2 (arm64 et armv7).
4. **Le choix reste réversible** : la conduite n'utilise que l'interface commune de Godot (rayons, `move_and_collide`). Changer de moteur revient à changer une ligne, puis à relancer les tests et le banc d'essai.

Piège évité : notre `project.godot` a été écrit à la main, et dans ce cas « DEFAULT » vaut GodotPhysics3D (vérifié). Le réglage doit donc rester explicite.

## Conséquences pour le code

- **Type de surface** (route, herbe, booster) : lu sur le corps touché, avec un corps de collision par type de surface. Jamais via `face_index`, que Jolt laisse à -1 (l'activer alourdit les maillages d'environ 25 % en mémoire).
- **Collisions du circuit** : de grands maillages, un par type de surface, plutôt que beaucoup de blocs collés. Jolt efface les arêtes parasites à l'intérieur d'un même corps, pas entre deux corps différents.
- **Chute hors du circuit** : un seuil de hauteur dans le code, pas de `WorldBoundaryShape3D` (sous Jolt, ce plan a une taille limitée).
- **Mémoire** : Jolt réserve 32 Mo d'avance (`physics/jolt_physics_3d/limits/temporary_memory_buffer_size`). À réduire à l'étape 5 si le téléphone en manque.

## Reste à vérifier sur le téléphone

Le coût fixe de Jolt n'a pas été mesuré sur Android. L'APK de l'étape 1 affichera le temps de physique par tick ; s'il pèse trop sur le téléphone pire cas, on relance la comparaison.

## Sources

- [Notes de version de Godot 4.6](https://godotengine.org/releases/4.6/) : Jolt devient le moteur par défaut des nouveaux projets.
- [Documentation « Using Jolt Physics »](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html) : différences de comportement avec GodotPhysics3D.
