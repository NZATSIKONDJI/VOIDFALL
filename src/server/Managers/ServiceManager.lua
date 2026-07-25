local ServiceManager = {}

ServiceManager.Services = {}

function ServiceManager:LoadServices(servicesFolder)
	for _, moduleScript in ipairs(servicesFolder:GetChildren()) do
		if moduleScript:IsA("ModuleScript") then
			local success, result = pcall(require, moduleScript)

			if not success then
				warn(
					string.format(
						"[ServiceManager] Impossible de charger %s : %s",
						moduleScript.Name,
						tostring(result)
					)
				)
				continue
			end

			if type(result) ~= "table" then
				warn(
					string.format(
						"[ServiceManager] %s doit retourner une table.",
						moduleScript.Name
					)
				)
				continue
			end

			self.Services[moduleScript.Name] = result
			print("[ServiceManager] Loaded:", moduleScript.Name)
		end
	end
end

function ServiceManager:InitServices()
	for name, service in pairs(self.Services) do
		if type(service.Init) == "function" then
			print("[ServiceManager] Init:", name)
			service:Init()
		end
	end
end

function ServiceManager:StartServices()
	for name, service in pairs(self.Services) do
		if type(service.Start) == "function" then
			print("[ServiceManager] Start:", name)
			service:Start()
		end
	end
end

function ServiceManager:GetService(serviceName)
	local service = self.Services[serviceName]

	if not service then
		error("[ServiceManager] Service introuvable : " .. serviceName)
	end

	return service
end

return ServiceManager