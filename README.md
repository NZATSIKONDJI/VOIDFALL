Sprint 0 — Fondation du projet

Objectif : obtenir une base professionnelle et stable avant de développer le gameplay.

Architecture complète client / server / shared
Configuration de Rojo
Configuration de VS Code
Initialisation de Git
Création du dépôt GitHub
Installation de Wally
Installation de Knit
Installation de ProfileStore
Configuration de StyLua
Configuration de Selene
Conventions de nommage
Organisation des services et contrôleurs
Système de démarrage du serveur et du client

Structure prévue :

src
├── client
│   ├── Controllers
│   ├── Components
│   ├── UI
│   └── Main.client.lua
│
├── server
│   ├── Services
│   ├── Systems
│   └── Main.server.lua
│
└── shared
    ├── Config
    ├── Constants
    ├── Network
    ├── Types
    └── Utils
Sprint 1 — Joueur

Objectif : mettre en place les mouvements et les statistiques principales du joueur.

Apparition du joueur
Position de départ
Déplacement
Caméra
Course
Endurance
Régénération de l’endurance
Santé
Faim
Soif
Mort du joueur
Réapparition
Interface des statistiques

Services concernés :

PlayerService
CharacterService
SurvivalService

Contrôleurs concernés :

MovementController
CameraController
SurvivalController
Sprint 2 — Inventaire

Objectif : permettre au joueur de stocker et gérer des objets.

Structure des objets
Identifiant unique des objets
Inventaire du joueur
Nombre maximal d’emplacements
Empilement des objets
Ajout d’un objet
Suppression d’un objet
Déplacement d’un objet
Barre d’accès rapide
Sélection d’un objet
Drag and drop
Affichage de la quantité
Description des objets
Sauvegarde de l’inventaire

Exemple de structure d’un objet :

return {
	Id = "Wood",
	Name = "Bois",
	Description = "Une ressource utilisée pour fabriquer des objets.",
	Category = "Resource",
	MaxStack = 50,
}
Sprint 3 — Récolte

Objectif : permettre au joueur de récolter les ressources du monde.

Arbres
Rochers
Minerais
Plantes
Ressources au sol
Points de vie des ressources
Outils nécessaires
Temps de récolte
Animation de récolte
Effets sonores
Effets visuels
Réapparition des ressources
Quantités aléatoires
Rareté des ressources

Outils disponibles :

Hache
Pioche
Couteau
Marteau

Services concernés :

ResourceService
ItemService
DropService
Sprint 4 — Craft

Objectif : permettre au joueur de fabriquer des équipements et des objets.

Liste des recettes
Vérification des ressources
Fabrication instantanée
Fabrication avec durée
File d’attente de fabrication
Annulation d’une fabrication
Catégories de recettes
Recettes verrouillées
Déblocage de recettes
Interface de craft
Aperçu de l’objet fabriqué

Exemple de recette :

return {
	Id = "StoneAxe",
	Duration = 3,

	Ingredients = {
		Wood = 3,
		Stone = 2,
	},

	Result = {
		ItemId = "StoneAxe",
		Quantity = 1,
	},
}
Sprint 5 — Construction

Objectif : permettre au joueur de construire sa base.

Mode construction
Prévisualisation transparente
Placement sur une grille
Rotation des structures
Vérification de la position
Vérification des collisions
Consommation des ressources
Construction des fondations
Construction des murs
Construction des portes
Construction des sols
Construction des toits
Construction des coffres
Destruction des structures
Réparation des structures
Points de vie des bâtiments
Sauvegarde de la base

Structures principales :

Fondation
Mur
Porte
Sol
Toit
Coffre
Feu de camp
Établi
Lit

Documentation technique : docs/BUILDING_SYSTEM.md

Sprint 6 — Combat

Objectif : développer le système de combat du joueur.

Attaque au corps à corps
Armes
Dégâts
Portée d’attaque
Vitesse d’attaque
Endurance consommée
Zone de frappe
Coups critiques
Recul
Défense
Armure
Durabilité des armes
Mort des ennemis
Butin
Animations de combat
Sons et effets
Retour visuel des dégâts

Armes possibles :

Lance
Hache
Machette
Arc
Arme énergétique artisanale
Sprint 7 — Créatures

Objectif : introduire les premières créatures originales de VOIDFALL.

Système de spawn
Statistiques des créatures
Détection du joueur
Déplacement
Patrouille
Poursuite
Attaque
Fuite
Retour à la zone d’origine
Mort
Butin
Animations
Sons
Différents comportements
Créatures passives
Créatures agressives
Créatures territoriales

Architecture possible :

CreatureService
├── CreatureSpawner
├── CreatureBrain
├── CreatureCombat
└── CreatureDefinitions
Sprint 8 — Monde

Objectif : rendre le monde vivant et évolutif.

Cycle jour et nuit
Gestion de la lumière
Brouillard
Météo
Pluie
Tempêtes
Température
Zones dangereuses
Biomes
Ressources propres aux biomes
Ambiances sonores
Événements aléatoires
Coffres abandonnés
Ruines
Zones contaminées ou instables

Biomes possibles :

Forêt sombre
Plaine cendrée
Marais lumineux
Désert minéral
Zone du Néant
Ruines industrielles
Sprint 9 — Sauvegarde

Objectif : sauvegarder correctement toute la progression.

Données enregistrées :

Inventaire
Barre rapide
Équipement
Statistiques
Niveau
Expérience
Recettes débloquées
Position
Structures construites
Coffres
Quêtes
Paramètres du joueur

Le serveur doit gérer :

Chargement à la connexion
Sauvegarde automatique
Sauvegarde à la déconnexion
Protection contre la duplication
Gestion des erreurs DataStore
Réessais automatiques
Verrouillage de session
Sprint 10 — Progression

Objectif : donner au joueur des objectifs sur le long terme.

Expérience
Niveaux
Points de compétence
Arbre de compétences
Déblocage de recettes
Nouvelles zones
Amélioration des outils
Amélioration de la base
Équipement plus rare
Réputation
Succès

Branches de compétences possibles :

Survie
Combat
Récolte
Construction
Exploration
Technologie
Sprint 11 — Quêtes et événements

Objectif : guider le joueur et enrichir l’exploration.

Tutoriel
Quêtes principales
Quêtes secondaires
Objectifs quotidiens
Événements mondiaux
Récompenses
Dialogue avec des personnages
Indicateurs de quête
Journal des quêtes
Progression sauvegardée

Exemples :

Construire un feu de camp
Récolter 20 morceaux de bois
Explorer les ruines
Fabriquer une première arme
Éliminer une créature
Survivre à une tempête
Sprint 12 — Multijoueur

Objectif : rendre les interactions entre joueurs fonctionnelles.

Affichage des autres joueurs
Échange d’objets
Groupes
Invitations
Construction partagée
Coffres partagés
Permissions de base
Réanimation d’un allié
Chat de groupe
Synchronisation des actions
Protection contre les duplications
Gestion des départs pendant un échange

Le PvP peut rester désactivé au lancement et être ajouté plus tard.

Sprint 13 — Interface utilisateur

Objectif : rendre le jeu compréhensible et agréable.

Menu principal
Inventaire
Craft
Construction
Barre rapide
Statistiques
Carte
Quêtes
Compétences
Paramètres
Notifications
Messages d’erreur
Tutoriel
Compatibilité ordinateur
Compatibilité mobile
Compatibilité manette
Sprint 14 — Sons, animations et effets

Objectif : améliorer les sensations du jeu.

Animations du joueur
Animations des armes
Animations des outils
Animations des créatures
Bruits de pas
Sons des biomes
Sons de récolte
Sons de combat
Musiques
Particules
Impacts
Effets météorologiques
Effets de caméra
Retour visuel lors des dégâts
Sprint 15 — Sécurité et optimisation

Objectif : protéger le jeu et assurer de bonnes performances.

Validation des RemoteEvents
Validation des RemoteFunctions
Vérification des distances
Vérification des objets
Limitation des appels réseau
Protection contre le spam
Protection contre les faux dégâts
Protection contre les faux objets
Autorité du serveur
Object pooling
StreamingEnabled
Réduction du nombre de pièces
Optimisation de l’IA
Optimisation des interfaces
Tests avec plusieurs joueurs

Règle importante :

Le client demande.
Le serveur vérifie.
Le serveur décide.
Sprint 16 — Alpha

Objectif : obtenir une première version entièrement jouable.

Contenu minimum :

Une zone jouable
Trois types de ressources
Trois outils
Un inventaire
Un système de craft
Un système de construction
Deux créatures
Un système de combat
Une sauvegarde
Une interface fonctionnelle
Un cycle jour et nuit

Version :

VOIDFALL Alpha 0.1
Sprint 17 — Bêta

Objectif : améliorer le contenu et tester le jeu avec plusieurs joueurs.

Plusieurs biomes
Plus de ressources
Plus de recettes
Plus de créatures
Quêtes
Progression
Multijoueur
Équilibrage
Correction des bugs
Tests de charge
Amélioration mobile
Tutoriel complet

Version :

VOIDFALL Beta 0.5
Sprint 18 — Pré-lancement

Objectif : préparer la publication publique.

Icône du jeu
Miniatures
Bande-annonce
Description Roblox
Page du jeu
Paramètres de confidentialité
Tests de sauvegarde
Tests d’achat
Tests mobile
Tests console
Analytics
Système de signalement des bugs
Politique de mises à jour
Serveur communautaire

Version :

VOIDFALL 0.9
Sprint 19 — Version 1.0

La version 1.0 doit contenir au minimum :

Système de survie complet
Inventaire fonctionnel
Récolte
Craft
Construction
Combat
Créatures originales
Plusieurs biomes
Sauvegarde fiable
Progression
Quêtes
Multijoueur
Interface ordinateur et mobile
Tutoriel
Sons et animations
Optimisation
Sécurité serveur
Contenu jouable sur plusieurs heures

Version finale :

VOIDFALL 1.0
Ordre de travail immédiat

Pour l’instant, ne crée pas tous les systèmes en même temps. On avance dans cet ordre :

1. Terminer le Sprint 0
2. Créer PlayerService
3. Créer le système de sprint
4. Créer l’endurance
5. Créer l’interface d’endurance
6. Tester
7. Faire un commit Git
8. Passer à l’inventaire
