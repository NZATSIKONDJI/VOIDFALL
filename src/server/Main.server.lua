local ServiceManager = require(script.Parent.Managers.ServiceManager)

ServiceManager:LoadServices(script.Parent.Services)

ServiceManager:InitServices()

ServiceManager:StartServices()

print("=== VOIDFALL SERVER READY ===")