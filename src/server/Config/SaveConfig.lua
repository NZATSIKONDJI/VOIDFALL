return {
	-- Session : chaque lancement Studio repart des valeurs écrites dans
	-- PlayerService. Aucun DataStore n'est lu ou écrit.
	-- Isolated : teste la persistance dans un DataStore réservé à Studio.
	StudioPersistenceMode = "Session",

	LiveStoreName = "VOIDFALL_PlayerData_v1",
	StudioStoreName = "VOIDFALL_PlayerData_Studio_v1",
}
