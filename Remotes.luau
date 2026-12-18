--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"
local REMOTE_EVENTS = {
	"RequestEquip",
	"RequestFire",
	"RequestReload",
	"StateSync",
	"HitConfirm",
	"DamageTaken",
	"ReplicateShot",
	"KillFeed",
	"MatchStateSync",
	"ProfileSync",
	"PartySync",
	"MatchAction",
	"PartyAction",
	"LoadoutAction",
	"Notification",
	"SoundEvent",
}

local REMOTE_FUNCTIONS = {
	"GetLeaderboards",
}

local Remotes = {}

export type RemoteMap = {
	RequestEquip: RemoteEvent,
	RequestFire: RemoteEvent,
	RequestReload: RemoteEvent,
	StateSync: RemoteEvent,
	HitConfirm: RemoteEvent,
	DamageTaken: RemoteEvent,
	ReplicateShot: RemoteEvent,
	KillFeed: RemoteEvent,
	MatchStateSync: RemoteEvent,
	ProfileSync: RemoteEvent,
	PartySync: RemoteEvent,
	MatchAction: RemoteEvent,
	PartyAction: RemoteEvent,
	LoadoutAction: RemoteEvent,
	Notification: RemoteEvent,
	SoundEvent: RemoteEvent,
	GetLeaderboards: RemoteFunction,
}

local cached: RemoteMap? = nil

function Remotes.InitServer(): RemoteMap
	assert(RunService:IsServer(), "Remotes.InitServer can only run on the server")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end

	local map: { [string]: any } = {}
	for _, name in REMOTE_EVENTS do
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			map[name] = existing
		else
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
			map[name] = ev
		end
	end
	for _, name in REMOTE_FUNCTIONS do
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteFunction") then
			map[name] = existing
		else
			local fn = Instance.new("RemoteFunction")
			fn.Name = name
			fn.Parent = folder
			map[name] = fn
		end
	end

	cached = map :: RemoteMap
	return cached :: RemoteMap
end

function Remotes.Get(): RemoteMap
	if cached then return cached end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, 20)
	assert(folder ~= nil, "Remotes folder failed to replicate from server")

	local map: { [string]: any } = {}
	for _, name in REMOTE_EVENTS do
		local ev = folder:WaitForChild(name, 15)
		assert(ev and ev:IsA("RemoteEvent"), `Missing RemoteEvent: {name}`)
		map[name] = ev
	end
	for _, name in REMOTE_FUNCTIONS do
		local fn = folder:WaitForChild(name, 15)
		assert(fn and fn:IsA("RemoteFunction"), `Missing RemoteFunction: {name}`)
		map[name] = fn
	end

	cached = map :: RemoteMap
	return cached :: RemoteMap
end

return Remotes
