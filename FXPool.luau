--!strict
local Workspace = game:GetService("Workspace")

-- Lightweight part pool to eliminate Instance.new / Debris spikes during automatic gunfights
local FXPool = {}
local pools: { [string]: { Part } } = {}
local folder: Folder? = nil

local function getFolder(): Folder
	if folder and folder.Parent then return folder end
	local ex = Workspace:FindFirstChild("StrikezoneFX")
	if ex and ex:IsA("Folder") then folder = ex; return ex end
	local f = Instance.new("Folder")
	f.Name = "StrikezoneFX"
	f.Parent = Workspace
	folder = f
	return f
end

local PARK_CF = CFrame.new(0, -10000, 0)

function FXPool.GetFolder(): Folder
	return getFolder()
end

function FXPool.Acquire(kind: string, maxCap: number, createFn: () -> Part): Part
	local list = pools[kind]
	if not list then
		list = {}
		pools[kind] = list
	end
	if #list > 0 then
		local p = table.remove(list) :: Part
		if p and p.Parent then
			p.Transparency = 0
			return p
		end
	end
	local p = createFn()
	p:SetAttribute("PoolKind", kind)
	p:SetAttribute("PoolCap", maxCap)
	p.Parent = getFolder()
	return p
end

function FXPool.Release(p: Part)
	if not p or not p.Parent then return end
	local kind = p:GetAttribute("PoolKind")
	local cap = p:GetAttribute("PoolCap")
	if typeof(kind) ~= "string" then
		p:Destroy()
		return
	end
	local list = pools[kind]
	if not list then
		list = {}
		pools[kind] = list
	end
	local maxCap = if typeof(cap) == "number" then cap else 32
	if #list >= maxCap then
		p:Destroy()
		return
	end
	p.Anchored = true
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.Transparency = 1
	p.CFrame = PARK_CF
	table.insert(list, p)
end

return FXPool
