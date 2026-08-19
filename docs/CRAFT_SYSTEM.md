# Système de fabrication

Le menu s'ouvre avec `C` ou le bouton `CRAFT [C]`.

Les recettes sont définies dans `src/shared/Config/RecipesConfig.lua`. Chaque recette possède
une catégorie, une durée, un état verrouillé, des ingrédients et un résultat.

- `Duration = 0` produit un objet instantanément.
- Une durée positive place le travail dans la file du joueur.
- Cliquer sur un travail de la file l'annule et rembourse ses ingrédients.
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
CraftService:UnlockRecipe(player, "CopperHammer")
```
