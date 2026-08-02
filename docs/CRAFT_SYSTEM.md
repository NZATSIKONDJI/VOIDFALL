# Système de fabrication

Le menu s'ouvre avec `C` ou le bouton `CRAFT [C]`.

Les recettes sont définies dans `src/shared/Config/RecipesConfig.lua`. Chaque recette possède
une catégorie, une durée, un état verrouillé, des ingrédients et un résultat.

- `Duration = 0` produit un objet instantanément.
- Une durée positive place le travail dans la file du joueur.
- Cliquer sur un travail de la file l'annule et rembourse ses ingrédients.
- La file accepte cinq travaux au maximum.
- Les contrôles de ressources, de verrouillage et d'inventaire sont effectués par le serveur.

Une autre mécanique de progression peut débloquer une recette côté serveur avec :

```lua
CraftService:UnlockRecipe(player, "CopperHammer")
```
