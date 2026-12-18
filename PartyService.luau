--!strict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local AntiExploitService = require(script.Parent.AntiExploitService)

type Party = { Id: string, LeaderUserId: number, Members: { Player } }

local PartyService = {}
local remoteMap: Remotes.RemoteMap
local partiesById: { [string]: Party } = {}
local playerPartyId: { [Player]: string } = {}
local pendingInvites: { [Player]: { FromUserId: number, FromName: string, PartyId: string, ExpiresAt: number } } = {}

local function broadcastAll()
	if not remoteMap then return end
	local lobbyList = {}
	for _, p in Players:GetPlayers() do
		local prof = DataService.GetProfile(p)
		table.insert(lobbyList, { UserId = p.UserId, Name = p.Name, RankId = prof.RankId, InParty = playerPartyId[p] ~= nil })
	end
	for _, p in Players:GetPlayers() do
		local pid = playerPartyId[p]
		local party = pid and partiesById[pid]
		local members: { Types.PartyMember } = {}
		if party then
			for _, m in party.Members do
				if m.Parent then
					table.insert(members, { UserId = m.UserId, Name = m.Name, IsLeader = m.UserId == party.LeaderUserId })
				end
			end
		end
		local inv = pendingInvites[p]
		if inv and os.clock() > inv.ExpiresAt then pendingInvites[p] = nil; inv = nil end
		local payload: Types.PartySyncPayload = {
			PartyId = pid,
			LeaderUserId = party and party.LeaderUserId or nil,
			Members = members,
			PendingInviteFromUserId = inv and inv.FromUserId or nil,
			PendingInviteFromName = inv and inv.FromName or nil,
			LobbyPlayers = lobbyList,
		}
		remoteMap.PartySync:FireClient(p, payload)
	end
end

function PartyService.GetPartyMembers(player: Player): { Player }
	local pid = playerPartyId[player]
	local party = pid and partiesById[pid]
	if party then
		local copy = {}
		for _, m in party.Members do
			if m.Parent then table.insert(copy, m) end
		end
		return copy
	end
	return { player }
end

function PartyService.GetPartyId(player: Player): string? return playerPartyId[player] end

local function leaveParty(player: Player)
	local pid = playerPartyId[player]
	if not pid then return end
	playerPartyId[player] = nil
	local party = partiesById[pid]
	if not party then return end
	local idx = table.find(party.Members, player)
	if idx then table.remove(party.Members, idx) end
	if #party.Members <= 1 then
		for _, remaining in party.Members do playerPartyId[remaining] = nil end
		partiesById[pid] = nil
	elseif party.LeaderUserId == player.UserId then
		party.LeaderUserId = party.Members[1].UserId
	end
end

local function handleAction(player: Player, action: any, targetUserId: any)
	if not AntiExploitService.CheckRateLimit(player, "Party", 6, 4) then return end
	if typeof(action) ~= "string" then return end

	if action == "Invite" then
		if not AntiExploitService.IsFiniteNumber(targetUserId) or targetUserId == player.UserId then return end
		local target = Players:GetPlayerByUserId(targetUserId)
		if not target then return end
		local pid = playerPartyId[player]
		local party = pid and partiesById[pid]
		if not party then
			local newId = HttpService:GenerateGUID(false)
			party = { Id = newId, LeaderUserId = player.UserId, Members = { player } }
			partiesById[newId] = party
			playerPartyId[player] = newId
			pid = newId
		end
		if party and #party.Members >= 4 then
			remoteMap.Notification:FireClient(player, "PARTY FULL", "Maximum party size is 4 players.", "warn")
			return
		end
		pendingInvites[target] = { FromUserId = player.UserId, FromName = player.Name, PartyId = pid :: string, ExpiresAt = os.clock() + 45 }
		remoteMap.Notification:FireClient(target, "PARTY INVITE", `{player.Name} invited you to their party!`, "info")
		remoteMap.Notification:FireClient(player, "INVITE SENT", `Invited {target.Name}`, "info")

	elseif action == "Accept" then
		local inv = pendingInvites[player]
		if not inv or os.clock() > inv.ExpiresAt then pendingInvites[player] = nil; broadcastAll(); return end
		pendingInvites[player] = nil
		local party = partiesById[inv.PartyId]
		if not party or #party.Members >= 4 then
			remoteMap.Notification:FireClient(player, "PARTY", "Party is no longer available.", "warn")
			broadcastAll()
			return
		end
		leaveParty(player)
		table.insert(party.Members, player)
		playerPartyId[player] = party.Id
		remoteMap.Notification:FireClient(player, "PARTY JOINED", `Joined {inv.FromName}'s party!`, "success")
	elseif action == "Decline" then
		pendingInvites[player] = nil
	elseif action == "Leave" then
		leaveParty(player)
	end
	broadcastAll()
end

function PartyService.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	remoteMap.PartyAction.OnServerEvent:Connect(handleAction)
	Players.PlayerAdded:Connect(function() task.defer(broadcastAll) end)
	Players.PlayerRemoving:Connect(function(player)
		leaveParty(player)
		pendingInvites[player] = nil
		broadcastAll()
	end)
	broadcastAll()
end

return PartyService
