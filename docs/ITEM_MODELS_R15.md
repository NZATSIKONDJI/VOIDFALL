# Modèles d'objets tenus sur un Rig R15

Pour ce faire il faut importer le modele dans le workspace , apres l'importation il faut regler l'echelle ensuite positionner a la position exacte au niveau de la main 
Ensuite il faudra executer le prompt en veillant a ce que ITEM_ID est la valeur exacte correspondant a l'objet apres ca l'objet sera très bien place 

-- Change uniquement cette valeur pour chaque objet
local ITEM_ID = "Bandage"

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Selection = game:GetService("Selection")

local source = workspace:WaitForChild(ITEM_ID)
local rig = workspace:WaitForChild("Rig")
local rightHand = rig:WaitForChild("RightHand")
local rigGrip = rightHand:WaitForChild("RightGripAttachment")

assert(
	source:IsA("Model")
		or source:IsA("Accessory")
		or source:IsA("BasePart"),
	ITEM_ID .. " doit être un Model, Accessory ou MeshPart."
)

assert(
	not source:FindFirstChildWhichIsA("Humanoid", true),
	"Tu as sélectionné le Rig au lieu de l'objet."
)

source.Archivable = true

for _, object in ipairs(source:GetDescendants()) do
	object.Archivable = true
end

local visual = source:Clone()
visual.Name = "Visual"

-- Nettoyage de la copie
for _, object in ipairs(visual:GetDescendants()) do
	if object:IsA("LuaSourceContainer") then
		object:Destroy()
	elseif object:IsA("Attachment")
		and object.Name == "RightGripAttachment"
	then
		object:Destroy()
	elseif object:IsA("JointInstance")
		or object:IsA("WeldConstraint")
		or object:IsA("RigidConstraint")
	then
		object:Destroy()
	end
end

local visualParts = {}

if visual:IsA("BasePart") then
	table.insert(visualParts, visual)
end

for _, object in ipairs(visual:GetDescendants()) do
	if object:IsA("BasePart") then
		table.insert(visualParts, object)
	end
end

assert(#visualParts > 0, "Aucune pièce 3D trouvée dans " .. ITEM_ID)

local template = Instance.new("Model")
template.Name = ITEM_ID

-- Handle invisible placé exactement sur le grip du Rig
local handle = Instance.new("Part")
handle.Name = "Handle"
handle.Size = Vector3.new(0.2, 0.2, 0.2)
handle.Transparency = 1
handle.CFrame = rigGrip.WorldCFrame
handle.Anchored = false
handle.CanCollide = false
handle.CanTouch = false
handle.CanQuery = false
handle.Massless = true
handle.Parent = template

local grip = Instance.new("Attachment")
grip.Name = "RightGripAttachment"
grip.CFrame = CFrame.identity
grip.Parent = handle

visual.Parent = template

-- Soude toutes les pièces visuelles au Handle invisible
for _, part in ipairs(visualParts) do
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true

	local weld = Instance.new("WeldConstraint")
	weld.Name = part.Name .. "Weld"
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

template.PrimaryPart = handle
template:PivotTo(CFrame.identity)

local itemModels = ReplicatedStorage:WaitForChild("ItemModels")

local backupFolder = ServerStorage:FindFirstChild("ItemModelBackups")

if not backupFolder then
	backupFolder = Instance.new("Folder")
	backupFolder.Name = "ItemModelBackups"
	backupFolder.Parent = ServerStorage
end

local timestamp = tostring(DateTime.now().UnixTimestampMillis)

local existing = itemModels:FindFirstChild(ITEM_ID)

if existing then
	existing.Name = ITEM_ID .. "_Ancien_" .. timestamp
	existing.Parent = backupFolder
end

-- Conserve l’import original comme sauvegarde
source.Name = ITEM_ID .. "_Source_" .. timestamp
source.Parent = backupFolder

template.Parent = itemModels
Selection:Set({ template })

print(
	"OBJET PRÉPARÉ :",
	template:GetFullName(),
	"| pièces visuelles :",
	#visualParts
)