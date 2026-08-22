# Ressources récoltables

Place chaque `Part` ou `Model` récoltable directement dans `Workspace > Resources`.
Ajoute-lui un attribut texte `ResourceId` parmi :

- `Tree`
- `Rock`
- `IronOre`
- `GroundIron`
- `Plant`
- `GroundWood`

Pour un `Model`, renseigne de préférence sa `PrimaryPart`. Le service ajoute automatiquement
le `ProximityPrompt`, les points de vie et les attributs de rareté.

Les valeurs de gameplay se trouvent dans `src/shared/Config/ResourcesConfig.lua` : points de
vie, outil requis, durée d'interaction, délai de réapparition, rareté, drops et quantités.

## Assets

Renseigne les champs suivants avec un nombre ou une chaîne `rbxassetid://...` :

- `AnimationId` : animation jouée pendant le maintien du prompt ;
- `HitSoundId` : son joué à chaque impact ;
- `BreakSoundId` : son joué à la destruction.

Sans ID, la récolte reste fonctionnelle et utilise uniquement les effets visuels procéduraux.

`GroundIron` donne directement du fer utilisable (`ScrapMetal`). Un gisement
`IronOre` donne du minerai brut, transformable avec la recette de fabrication
`IronOreToScrapMetal` selon un ratio de 1 pour 1.
