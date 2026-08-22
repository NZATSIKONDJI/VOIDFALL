# Système de fabrication

Le menu s'ouvre avec `C` ou le bouton `CRAFT [C]`.

Dans le menu ouvert, la roulette vers le haut sélectionne la recette suivante
(vers la droite) et la roulette vers le bas sélectionne la précédente (vers la
gauche). La navigation revient au début ou à la fin de la catégorie courante.

Les recettes sont définies dans `src/shared/Config/RecipesConfig.lua`. Chaque recette possède
une catégorie, une durée, un état verrouillé, des ingrédients et un résultat.

- `Duration = 0` produit un objet instantanément.
- Une durée positive place le travail dans la file du joueur.
- Cliquer sur un travail de la file l'annule et rembourse ses ingrédients.
- Si le joueur quitte pendant un travail, les ingrédients retirés sont journalisés
  puis rendus automatiquement à sa prochaine connexion.
- La file accepte cinq travaux au maximum.
- Les contrôles de ressources, de verrouillage et d'inventaire sont effectués par le serveur.

## Sac à dos

La recette `Backpack` demande 8 fibres, 2 cordes et 2 bois. Sa fabrication dure
6 secondes. Le résultat est placé dans un slot de l'inventaire. Le joueur doit
ensuite équiper le sac dans l'emplacement `DOS` pour faire passer la capacité de
10 à 25 emplacements. Une seconde fabrication est refusée si le joueur possède
ou porte déjà un sac, ainsi que lorsqu'un sac est présent dans la file.

Une autre mécanique de progression peut débloquer une recette côté serveur avec :

```lua
CraftService:UnlockRecipe(player, "IronHammer")
```

## Fer

La recette déverrouillée `IronOreToScrapMetal` transforme un minerai de fer brut
en une unité de fer utilisable dans les coûts de construction. Le traitement
dure 2 secondes. Si l'inventaire est plein, le résultat est conservé en
récupération et rejoint automatiquement un slot dès qu'une place se libère.
Le marteau en fer demande ensuite 3 bois et 6 unités de fer traité (`ScrapMetal`).
