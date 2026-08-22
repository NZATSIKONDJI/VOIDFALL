# Système d'inventaire

## Contrôles

- inventaire fermé : roulette vers le haut pour aller au slot de barre rapide
  suivant (à droite), roulette vers le bas pour revenir au précédent (à gauche) ;
- inventaire ouvert : la roulette parcourt de la même façon tous les slots actifs
  et met à jour la description de l'objet sélectionné.

L'inventaire possède 10 emplacements de base. Les emplacements 1 à 6 forment
également la barre rapide.

Le sac à dos débloque 15 emplacements supplémentaires, pour un total de 25 :

- slots 1 à 10 : inventaire de base ;
- slots 11 à 25 : stockage du sac à dos ;
- sans sac équipé, les slots 11 à 25 sont verrouillés côté client et serveur ;
- le craft crée d'abord un objet `Backpack` dans un slot de base ;
- équiper cet objet le déplace dans l'emplacement d'équipement `DOS` et active
  les 15 slots supplémentaires ;
- lors du retrait, le contenu des slots 11 à 25 reste conservé mais devient
  inaccessible jusqu'au prochain équipement du sac ;
- un sac contenant encore des ressources ne peut pas être supprimé ;
- lorsque le sac est retiré, il retourne dans un slot libre parmi les slots 1 à 10.

Le serveur reste autoritaire pour les ajouts, retraits, déplacements, fusions et
séparations de piles. Le client reçoit `BaseSlots`, `BackpackSlots`,
`HasBackpack`, `BackpackEquipped` et `MaxSlots` dans les données synchronisées.

Le modèle visuel attendu est un `Accessory` à cet emplacement :

```text
ReplicatedStorage
└─ BackpackModels
   └─ Backpack
      └─ Handle
         └─ BodyBackAttachment
```

Les autres objets peuvent être préparés sur un Rig R15 puis stockés comme
`Accessory` dans `ReplicatedStorage/ItemModels`. Voir
`docs/ITEM_MODELS_R15.md` pour la structure et la commande de configuration.

## Persistance

`SaveService` sauvegarde les slots 1 à 25, `BackpackEquipped` et les objets en
récupération dans le DataStore du serveur publié, y compris quand le sac est
retiré et que `MaxSlots` vaut 10.

Le mode Studio se règle dans `src/server/Config/SaveConfig.lua` :

- `Session` (par défaut) ignore les sauvegardes et reprend les `Slots` écrits
  dans `PlayerService` à chaque nouveau test ; aucun DataStore n'est lu ou écrit ;
- `Isolated` teste la persistance avec `VOIDFALL_PlayerData_Studio_v1`, totalement
  séparé des données du jeu publié. Ce mode demande une expérience publiée et
  l'accès Studio aux services API.

Après une modification des slots en mode `Session`, il faut arrêter puis relancer
le test : les données du joueur déjà créé ne sont pas remplacées en pleine partie.

Le schéma d'inventaire 5 migre uniquement l'ancien kit de test exact
(`Rope x2`, `Wood x12`, `Fiber x8`) vers le kit actuel (`Stone x20`, `Wood x20`,
`Fiber x20`). Il reconnaît aussi le kit intermédiaire exact en schéma 4 avec
`Stone x2`. Tout inventaire joué ou différent est conservé tel quel. Une
sauvegarde corrompue ou provenant d'un schéma futur est refusée au chargement
afin de ne jamais être remplacée silencieusement.

Lorsqu'une conversion de minerai se termine sans slot disponible, son résultat
est conservé dans `RecoveryItems`, sauvegardé, puis replacé automatiquement dans
la première pile ou case disponible.

## Vérifications manuelles

1. Un nouveau joueur voit 10 slots actifs et 15 slots marqués « SAC REQUIS ».
2. Un déplacement vers un slot 11 à 25 est refusé sans sac.
3. La recette du sac coûte 8 fibres, 2 cordes et 2 bois.
4. À la fin du craft, l'objet apparaît dans un slot mais les 15 slots restent
   verrouillés.
5. Équiper l'objet dans l'emplacement `DOS` déverrouille immédiatement les slots
   11 à 25 et affiche le modèle sur le personnage.
6. Un second sac ne peut pas être fabriqué ni ajouté à la file.
7. Les ressources placées dans les slots 11 à 25 sont comptées pour le craft.
8. Après déséquipement, le contenu des slots 11 à 25 est masqué puis réapparaît
   sans perte lorsque le sac est rééquipé.
9. Le déséquipement est refusé si aucun slot de base ne peut recevoir le sac.
10. Après une réapparition, le sac équipé est de nouveau affiché sur le dos.
