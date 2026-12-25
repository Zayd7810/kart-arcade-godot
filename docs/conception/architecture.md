# Conception du prototype : architecture technique (§4)

## 4. Architecture technique

### 4.1 Les quatre règles « prêt pour le réseau »

> **29/11/2026** : l'essai sur deux PC a montré que deux processeurs différents ne calculent pas exactement la même course. Le réseau ne recalcule donc pas toute la course sur chaque machine : il suit la méthode des jeux de course (chaque PC conduit son kart et l'envoie, l'hôte décide du reste). Ces règles restent valables : elles servent au replay, aux tests et à l'hôte.

1. **Simulation à pas fixe, séparée de l'affichage.** Toute la logique de course tourne dans `_physics_process` à **60 ticks/s**. L'affichage interpole entre deux ticks, ce qui reste fluide même à 120 Hz ou avec un téléphone qui descend à 30 i/s.
2. **Les commandes sont des données.** Un kart ne lit jamais le clavier directement. À chaque tick, il reçoit une structure `KartInput` :

   | Champ | Type |
   |---|---|
   | `throttle` (accélérer) | 0 à 1 |
   | `brake` (freiner / reculer) | 0 à 1 |
   | `steer` (direction) | -1 à 1 |
   | `drift` (dérapage) | booléen |
   | `use_item` (objet) | booléen |
   | `use_ability` (ulti) | booléen |

   Elle est fournie par une **source de commandes** interchangeable : clavier, manette, tactile, bot, replay, et plus tard le réseau.
3. **Un seul arbitre.** Un `RaceManager` décide de tout ce qui n'est pas de la conduite pure : tirage des objets (générateur aléatoire **à graine**), touches, classement, tours, déclenchement des capacités. Les karts demandent, l'arbitre tranche.
4. **Pas de « joueur » global.** On a une liste de `PlayerSlot` (humain local n°1 à 4, bot, et plus tard distant). Le code ne suppose jamais qu'il y a un seul joueur.

### 4.2 Tout le contenu est en données

Chaque élément de jeu est une ressource Godot (`.tres`), éditable sans code :

| Ressource | Contient |
|---|---|
| `KartStats` | vitesse max, accélération, maniabilité, poids, réglages de dérapage |
| `ItemDef` | type d'effet, paramètres (durée, force, portée), temps de charge, rareté |
| `AbilityDef` (ulti) | effet, temps de recharge, conditions d'activation |
| `TrackDef` | scène du circuit, nombre de tours, points de départ, ligne de course des bots |
| `ItemRules` | **comment les objets sont distribués** (voir §5.3) |

C'est ce qui permettra de trancher plus tard entre deck, boîtes et gadgets sans rien réécrire.

### 4.3 Le replay comme preuve de l'architecture

On enregistre les `KartInput` de chaque kart à chaque tick, plus la graine aléatoire. Puis on rejoue la course à partir de ces seules données. **Si la course rejouée est identique, l'architecture est prête pour le réseau** : cela prouve que l'état de la course ne dépend que des commandes et de la graine, ce que le réseau transportera.

Précision : en ligne, l'hôte fera autorité et corrigera les petits écarts entre appareils (un PC et un téléphone ne calculent pas les nombres à virgule exactement pareil). Le replay doit être identique **sur une même machine**, pas forcément d'un appareil à l'autre.

Bonus : le replay donne gratuitement les **fantômes** du contre-la-montre et un outil de débogage (« rejoue-moi la course où le bug est arrivé »).

### 4.4 La conduite

- Le kart est un corps **cinématique** (`CharacterBody3D`) dont le code calcule lui-même la vitesse. On n'utilise pas les roues physiques de Godot.
- **4 rayons vers le sol** donnent la hauteur, la pente et le type de surface (route, herbe, booster…). Un ressort amorti maintient le kart au-dessus de la piste.
- **Grip latéral** réglable : c'est lui qui donne la sensation de conduite.
- **Dérapage** avec charge de turbo en 2 ou 3 niveaux (mini-turbo), réglages exposés.
- **En l'air** : contrôle limité et réception propre. Le kart ne doit jamais se retourner.
- **Collisions** : formes simples, avec une réaction de choc codée à la main entre karts (pousser, pas rebondir de façon absurde).
- Le moteur physique de Godot sert aux collisions et aux rayons. **Toute la physique visuelle** (suspensions, particules, débris) est cosmétique et désactivable selon la qualité graphique.

### 4.5 Écran partagé (PC)

- 1 à 4 `SubViewport` qui partagent le même monde 3D, chacun avec sa caméra et son HUD.
- Dispositions : 1 plein écran, 2 côte à côte ou haut/bas (réglable), 3 ou 4 en grille.
- Attribution des manettes au lancement (« appuie sur A pour rejoindre »), et clavier pour le joueur 1.
- La qualité baisse automatiquement avec le nombre de vues (ombres, distance d'affichage).

### 4.6 Mobile

- Moteur de rendu **Mobile** de Godot sur téléphone, **Forward+** sur PC.
- **Niveaux de qualité** : bas, moyen, haut, ultra (PC). Ils jouent sur la résolution, les ombres, les effets, le niveau de détail et la distance d'affichage. Le gameplay est identique à tous les niveaux.
- **Commandes tactiles**, à tester en plusieurs variantes :
  - A : boutons gauche/droite + bouton dérapage + bouton objet, accélération automatique ;
  - B : glisser le pouce pour diriger ;
  - C : inclinaison du téléphone.
  - Plus une option d'aide à la conduite (correction de trajectoire légère).
- Objectif : **60 i/s stables sur un Android milieu de gamme récent** avec 8 karts, puis mesure à 12. Le vieux clone bas de gamme de l'utilisateur n'est pas une référence (décision du 27/10/2026 : quasiment personne n'a un téléphone aussi faible) ; il sert seulement à vérifier que l'application s'installe et fonctionne.

### 4.7 Structure du projet (indicative)

```
projet-kart/
  docs/                  documents de conception
  game/                  projet Godot
    core/                tick, KartInput, RaceManager, PlayerSlot, replay
    kart/                contrôleur de conduite, caméra, effets
    input/               sources : clavier, manette, tactile, bot, replay
    items/  abilities/   logique générique + ressources .tres
    tracks/              circuits et lignes de course
    ui/                  HUD, menus, écran partagé, menu de réglages
    tests/               tests automatiques
```

---

