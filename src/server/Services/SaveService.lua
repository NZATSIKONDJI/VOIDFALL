local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SaveConfig = require(
	script.Parent.Parent:WaitForChild("Config"):WaitForChild("SaveConfig")
)

local SaveService = {}

local AUTO_SAVE_INTERVAL = 120
local MAX_RETRIES = 3
local STUDIO_MODE_SESSION = "Session"
local STUDIO_MODE_ISOLATED = "Isolated"

local isStudio = RunService:IsStudio()
local studioMode = SaveConfig.StudioPersistenceMode
local isSessionOnly = isStudio and studioMode == STUDIO_MODE_SESSION

if isStudio
	and studioMode ~= STUDIO_MODE_SESSION
	and studioMode ~= STUDIO_MODE_ISOLATED
then
	error(
		"SaveConfig.StudioPersistenceMode doit valoir 'Session' ou 'Isolated'."
	)
end

local liveStoreName = SaveConfig.LiveStoreName
local studioStoreName = SaveConfig.StudioStoreName
if type(liveStoreName) ~= "string" or liveStoreName == "" then
	error("SaveConfig.LiveStoreName est invalide.")
end
if type(studioStoreName) ~= "string" or studioStoreName == "" then
	error("SaveConfig.StudioStoreName est invalide.")
end
if studioStoreName == liveStoreName then
	error("Le DataStore Studio doit être différent du DataStore publié.")
end

local activeStoreName
if isStudio then
	activeStoreName = studioStoreName
else
	activeStoreName = liveStoreName
end

local dataStore
local sections = {}
local playerStates = {}
local started = false

local function callWithRetries(operationName, callback)
	local lastError

	for attempt = 1, MAX_RETRIES do
		local success, result = pcall(callback)
		if success then
			return true, result
		end

		lastError = result
		if attempt < MAX_RETRIES then
			task.wait(2 ^ (attempt - 1))
		end
	end

	warn(
		string.format(
			"[SaveService] %s impossible après %d tentatives : %s",
			operationName,
			MAX_RETRIES,
			tostring(lastError)
		)
	)
	return false, lastError
end

local function getPlayerKey(player)
	return "player_" .. tostring(player.UserId)
end

local function hasDirtySection(state)
	for _, isDirty in pairs(state.Dirty) do
		if isDirty then
			return true
		end
	end
	return false
end

local function mergeDirtySections(target, source)
	for sectionName, isDirty in pairs(source) do
		if isDirty then
			target[sectionName] = true
		end
	end
end

local function unloadSections(player)
	for sectionName, handlers in pairs(sections) do
		if type(handlers.Unload) == "function" then
			local success, unloadError = pcall(handlers.Unload, player)
			if not success then
				warn(
					"[SaveService] Nettoyage impossible pour",
					sectionName,
					player.Name,
					unloadError
				)
			end
		end
	end
end

function SaveService:RegisterSection(sectionName, handlers)
	assert(type(sectionName) == "string" and sectionName ~= "", "Nom de section invalide")
	assert(type(handlers) == "table", "Handlers de sauvegarde invalides")
	assert(type(handlers.Load) == "function", "Handler Load manquant")
	assert(type(handlers.Save) == "function", "Handler Save manquant")

	if sections[sectionName] then
		error("[SaveService] Section déjà enregistrée : " .. sectionName)
	end

	sections[sectionName] = handlers
end

function SaveService:IsPlayerLoaded(player)
	local state = playerStates[player]
	return state ~= nil and state.Loaded == true and state.Unloading ~= true
end

function SaveService:GetPlayerLoadState(player)
	local state = playerStates[player]
	if not state then
		return "Missing"
	elseif state.LoadFailed then
		return "Failed"
	elseif state.Loaded then
		return "Loaded"
	end
	return "Loading"
end

function SaveService:MarkDirty(player, sectionName)
	local state = playerStates[player]
	if not state or not state.Loaded or state.Unloading then
		return
	end

	if sectionName and not sections[sectionName] then
		return
	end

	state.Dirty[sectionName or "*"] = true
end

function SaveService:LoadPlayer(player)
	local existingState = playerStates[player]
	if existingState and (existingState.Loading or existingState.Loaded) then
		return
	end

	local state = {
		Loading = true,
		Loaded = false,
		LoadFailed = false,
		CanSave = false,
		SessionOnly = isSessionOnly,
		Saving = false,
		Unloading = false,
		Dirty = {},
	}
	playerStates[player] = state
	player:SetAttribute("SaveDataLoaded", false)
	player:SetAttribute("SaveDataLoadFailed", false)

	local success
	local storedData
	if state.SessionOnly then
		success = true
		storedData = {}
	else
		success, storedData = callWithRetries("chargement de " .. player.Name, function()
			return dataStore:GetAsync(getPlayerKey(player))
		end)
	end

	if playerStates[player] ~= state or state.Unloading or not player.Parent then
		if playerStates[player] == state then
			playerStates[player] = nil
		end
		return
	end

	if not success then
		state.Loading = false
		state.LoadFailed = true
		player:SetAttribute("SaveDataLoadFailed", true)
		return
	end
	if storedData ~= nil and type(storedData) ~= "table" then
		warn("[SaveService] Profil invalide pour", player.Name, "- sauvegarde bloquée.")
		state.Loading = false
		state.LoadFailed = true
		state.CanSave = false
		player:SetAttribute("SaveDataLoadFailed", true)
		return
	end
	storedData = storedData or {}

	local storedSections = type(storedData.Sections) == "table" and storedData.Sections or {}
	state.CanSave = success and not state.SessionOnly

	local allSectionsLoaded = true
	local loadCancelled = false
	for sectionName, handlers in pairs(sections) do
		local loaded, loadError = pcall(handlers.Load, player, storedSections[sectionName])
		if not loaded then
			allSectionsLoaded = false
			warn(
				string.format(
					"[SaveService] Chargement de la section %s impossible pour %s : %s",
					sectionName,
					player.Name,
					tostring(loadError)
				)
			)
			break
		end
		if playerStates[player] ~= state or state.Unloading or not player.Parent then
			allSectionsLoaded = false
			loadCancelled = true
			break
		end
	end

	if not allSectionsLoaded then
		if playerStates[player] ~= state or state.Unloading or not player.Parent then
			loadCancelled = true
		end
		unloadSections(player)
		if loadCancelled then
			if playerStates[player] == state then
				playerStates[player] = nil
			end
			return
		end
		state.Loading = false
		state.Loaded = false
		state.LoadFailed = true
		state.CanSave = false
		player:SetAttribute("SaveDataLoaded", false)
		player:SetAttribute("SaveDataLoadFailed", true)
		return
	end
	if playerStates[player] ~= state or state.Unloading or not player.Parent then
		unloadSections(player)
		if playerStates[player] == state then
			playerStates[player] = nil
		end
		return
	end

	state.Loading = false
	state.Loaded = true
	player:SetAttribute("SaveDataLoaded", true)
	if state.SessionOnly then
		print(
			"[SaveService] Session Studio neuve chargée pour",
			player.Name
		)
	else
		print("[SaveService] Données chargées pour", player.Name)
	end
end

function SaveService:SavePlayer(player, forceSave)
	local state = playerStates[player]
	if not state or not state.Loaded then
		return false
	end
	if state.SessionOnly then
		state.Dirty = {}
		return true
	end
	-- Ne jamais remplacer une sauvegarde existante par des données vides si
	-- son chargement a échoué (API Studio désactivée ou panne DataStore).
	if not state.CanSave then
		return false
	end

	if state.Saving and not forceSave then
		return false
	end
	while state.Saving do
		if playerStates[player] ~= state then
			return false
		end
		task.wait(0.1)
	end
	if playerStates[player] ~= state then
		return false
	end

	if not forceSave and not hasDirtySection(state) then
		return true
	end

	state.Saving = true
	local savingDirty = state.Dirty
	state.Dirty = {}
	local snapshot = {}
	for sectionName, handlers in pairs(sections) do
		local serialized, result = pcall(handlers.Save, player)
		if not serialized then
			warn(
				string.format(
					"[SaveService] Sérialisation de %s impossible pour %s : %s",
					sectionName,
					player.Name,
					tostring(result)
				)
			)
			mergeDirtySections(state.Dirty, savingDirty)
			state.Saving = false
			return false
		end
		snapshot[sectionName] = result
	end

	local success = callWithRetries("sauvegarde de " .. player.Name, function()
		return dataStore:UpdateAsync(getPlayerKey(player), function(currentData)
			currentData = type(currentData) == "table" and currentData or {}
			currentData.SchemaVersion = 1
			currentData.Sections = type(currentData.Sections) == "table" and currentData.Sections or {}

			for sectionName, sectionData in pairs(snapshot) do
				currentData.Sections[sectionName] = sectionData
			end

			currentData.UpdatedAt = os.time()
			return currentData
		end)
	end)
	state.Saving = false

	if success then
		print("[SaveService] Données sauvegardées pour", player.Name)
	else
		mergeDirtySections(state.Dirty, savingDirty)
	end

	return success
end

function SaveService:UnloadPlayer(player)
	local state = playerStates[player]
	if state and state.Unloading then
		while playerStates[player] == state do
			task.wait(0.1)
		end
		return
	end
	if state then
		state.Unloading = true
	end
	if state and state.Loaded then
		self:SavePlayer(player, true)
		if hasDirtySection(state) then
			self:SavePlayer(player, true)
		end
	end

	unloadSections(player)

	playerStates[player] = nil
end

function SaveService:Init()
	if not isSessionOnly then
		dataStore = DataStoreService:GetDataStore(activeStoreName)
	end
	if isSessionOnly then
		print("[SaveService] Initialisé — Studio Session, DataStore désactivé")
	else
		print("[SaveService] Initialisé — DataStore :", activeStoreName)
	end
end

function SaveService:Start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(function(player)
		task.spawn(function()
			self:LoadPlayer(player)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:UnloadPlayer(player)
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			self:LoadPlayer(player)
		end)
	end

	task.spawn(function()
		while task.wait(AUTO_SAVE_INTERVAL) do
			for _, player in ipairs(Players:GetPlayers()) do
				task.spawn(function()
					self:SavePlayer(player, false)
				end)
			end
		end
	end)

	game:BindToClose(function()
		local remaining = 0
		for _, player in ipairs(Players:GetPlayers()) do
			remaining += 1
			task.spawn(function()
				self:UnloadPlayer(player)
				remaining -= 1
			end)
		end

		local deadline = os.clock() + 25
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	print("[SaveService] Démarré")
end

return SaveService
