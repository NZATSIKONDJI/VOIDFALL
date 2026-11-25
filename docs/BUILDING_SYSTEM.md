# Système de construction

Le Sprint 5 fournit un mode construction contrôlé par le serveur :

- prévisualisation transparente verte ou rouge ;
- placement sur une grille de 2 studs ;
- rotations par pas de 90 degrés ;
- validation de la surface, de la pente, de la distance et des collisions ;
- consommation des ressources après toutes les validations ;
- propriété individuelle des structures ;
- points de vie, réparation et destruction ;
- sauvegarde automatique, à la déconnexion et à la fermeture du serveur.

## Contrôles

- B : ouvrir ou fermer le mode construction ;
- clic gauche : placer la structure sélectionnée ;
- roulette vers le haut : structure suivante (vers la droite) ;
- roulette vers le bas : structure précédente (vers la gauche) ;
- R : tourner la prévisualisation ;
- T : passer en mode réparation, puis cliquer la structure visée ;
- X : passer en mode destruction, puis cliquer la structure visée ;
- Échap : fermer le mode.

Les boutons affichés dans le panneau permettent les mêmes actions sur mobile.
Le marteau ou le marteau en fer doit être sélectionné dans la barre rapide.
À la manette : Y ouvre le mode, R1 tourne, L2 choisit la réparation, L1 choisit
la destruction, R2 confirme et B ferme le mode.

Le mode construction ne peut pas rester ouvert en même temps que l'inventaire
ou l'atelier de fabrication.

Les morceaux ramassés au sol donnent directement du fer (`ScrapMetal`). Le
minerai extrait d'un gisement (`IronOre`) peut être transformé dans le menu de
fabrication avec la recette « Traiter le minerai de fer » (1 minerai = 1 fer).

## Structures disponibles

| Identifiant | Structure | Coût | PV |
| --- | --- | --- | ---: |
| Floor | Sol de base | 6 bois | 300 |
| Wall | Mur | 8 bois, 2 pierres | 450 |
| Door | Porte | 10 bois, 2 fibres, 1 fer | 400 |
| Roof | Toit | 10 bois, 2 fibres | 350 |
| Chest | Coffre | 12 bois, 2 fers | 300 |
| Campfire | Feu de camp | 4 bois, 8 pierres | 250 |
| Workbench | Établi | 16 bois, 6 pierres, 2 fers | 500 |
| Bed | Lit | 10 bois, 8 fibres, 1 corde | 250 |

Les coûts, dimensions et PV se règlent dans
ReplicatedStorage/Shared/Config/BuildingsConfig.

Le premier sol se pose directement sur le terrain. Les sols adjacents se
placent sur le terrain et s'alignent sur la grille. Les murs et les portes se
fixent aux bords d'un sol ; le toit doit être centré au-dessus d'un sol. Il est
automatiquement placé 6 studs au-dessus du sol, au niveau du sommet des murs.

## Ajouter les modèles définitifs dans Studio

Le jeu crée automatiquement des modèles simples si aucun modèle personnalisé
n'est installé. Cela permet de tester toutes les constructions immédiatement.

Pour remplacer un modèle temporaire :

1. ouvre ReplicatedStorage > BuildingModels ;
2. ajoute un Model dont le nom correspond exactement à l'identifiant du
   tableau ci-dessus ;
3. place dans ce Model une Part invisible appelée exactement Root ;
4. positionne Root au centre du modèle, au niveau de sa base ;
5. définis Root comme PrimaryPart du Model ;
6. vérifie que l'avant du modèle regarde vers -Z ;
7. supprime tous les Scripts du modèle ;
8. adapte Size et, lorsqu'il existe, CollisionSize dans BuildingsConfig aux
   dimensions de collision réelles.

Le modèle doit contenir au moins une pièce visible en plus de Root. Un modèle
vide ou entièrement invisible est ignoré et remplacé automatiquement par le
modèle temporaire. Les pièces visibles importées deviennent solides et
détectables. Pour garder une pièce purement décorative traversable, ajoute-lui
l'attribut booléen BuildingCanCollide avec la valeur false.

Paramètres recommandés pour Root :

    Anchored = true
    Transparency = 1
    CanCollide = false
    CanTouch = false
    CanQuery = false

Le service ancre automatiquement les autres pièces et retire tout Script lors
du clonage. Les modèles personnalisés ne sont jamais acceptés directement
depuis le client.

## Autorité du serveur

Le client transmet uniquement l'identifiant, le point de base et l'index de
rotation. Le serveur décide du résultat et vérifie à nouveau :

- le type et les valeurs numériques ;
- le marteau réellement sélectionné ;
- la limite de 150 structures ;
- la distance maximale ;
- la grille et la rotation ;
- la surface et sa pente ;
- l'absence d'eau sous la structure ;
- l'attribut NoBuild éventuel sur la zone ;
- les collisions ;
- toutes les ressources demandées.

Une erreur avant la création ne retire aucune ressource. Une erreur pendant la
création déclenche un remboursement.

## Sauvegarde

Les bases et l'inventaire utilisent le même profil, dans les sections Buildings
et Inventory.
Seules les données nécessaires sont enregistrées : identifiant, type, position,
rotation et vie restante. Les Instances Roblox ne sont jamais sérialisées.

Dans Studio, `SaveConfig.StudioPersistenceMode = "Session"` crée par défaut une
partie neuve sans lire ni écrire de DataStore. Pour tester la persistance, passe
la valeur à `"Isolated"`, publie l'expérience et active Paramètres du jeu >
Sécurité > Accès Studio aux services API. Ce mode utilise exclusivement
`VOIDFALL_PlayerData_Studio_v1`, jamais le DataStore du jeu publié. Si le
chargement isolé échoue, le serveur bloque la construction et toute mutation
d'inventaire afin de ne jamais écraser un profil avec des données vides.

Le coffre, le feu de camp, l'établi et le lit sont déjà plaçables, destructibles,
réparables et sauvegardés. Leur interaction spécialisée (stockage partagé,
cuisson, recettes d'établi et point de réapparition) constitue la couche de
jeu suivante et n'est pas simulée par le service de placement.

## Checklist de test

1. sélectionner le marteau puis ouvrir le mode avec B ;
2. poser un sol sur le terrain et vérifier le fantôme vert sur une surface
   valide ;
3. poser un mur sur un bord du sol, puis un deuxième sol adjacent ;
4. vérifier qu'un placement refusé ne consomme rien ;
5. vérifier qu'un placement accepté retire le coût exact ;
6. endommager une structure avec BuildingService:DamageStructure, puis la
   réparer avec T ;
7. vérifier qu'un autre joueur ne peut ni réparer ni détruire la structure ;
8. quitter puis rejoindre et contrôler le rechargement de la base ;
9. placer un toit centré au-dessus d'un sol après avoir posé les murs ;
10. vérifier que le toit reste à la bonne hauteur ;
11. tester la limite de distance et une zone portant NoBuild = true.
