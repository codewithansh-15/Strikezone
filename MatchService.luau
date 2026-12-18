--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local AntiExploitService = require(script.Parent.AntiExploitService)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local MatchmakingService = require(script.Parent.MatchmakingService)
local PartyService = require(script.Parent.PartyService)
local ProgressionService = require(script.Parent.ProgressionService)
local RankedService = require(script.Parent.RankedService)
local WeaponService = require(script.Parent.WeaponService)

type ParticipantStats = {
	Player: Player, Team: number, Kills: number, Deaths: number,
	Headshots: number, Score: number, Alive: boolean,
}

local MatchService = {}
local remoteMap: Remotes.RemoteMap

local phase: Types.MatchPhase = "LOBBY"
local modeId: Types.GameModeId = "Duel1v1"
local mapId: Types.MapId = "CyberArena"
local isRanked = false
local isPrivate = false
local roomCode = ""
local hostUserId = 0
local timer = 0
local roundNum = 0
local matchSessionId = 0
local matchInitialCount = 0
local teamScores: { [number]: number } = { [1] = 0, [2] = 0 }
local objectiveOwner = 0 -- 0 Neutral, 1 Alpha, 2 Bravo
local objectiveProgress = 0 -- -100 Bravo .. +100 Alpha
local objectiveTickAcc = 0
local objectiveRingPart: Part? = nil
local bannerText = ""
local lastResult: Types.MatchResultSummary? = nil

local participants: { [Player]: ParticipantStats } = {}
local practicePlayers: { [Player]: boolean } = {}
local queuePlayers: { Player } = {}
local queueMode: Types.GameModeId = "Duel1v1"
local queueMap: Types.MapId = "CyberArena"
local queueRanked = true
local respawnPending: { [Player]: boolean } = {}
local pendingSpawnYaw: { [Player]: number? } = {}

local CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local function generateRoomCode(): string
	local chars = {}
	for i = 1, 4 do
		local idx = math.random(1, #CODE_CHARS)
		table.insert(chars, string.sub(CODE_CHARS, idx, idx))
	end
	return table.concat(chars)
end

local function yawFromCFrame(cf: CFrame): number
	local lv = cf.LookVector
	return math.deg(math.atan2(-lv.X, -lv.Z))
end

local function updateObjectiveBeaconVisual()
	if not MatchDefinitions.Modes[modeId].HasObjective or phase ~= "IN_PROGRESS" then
		if objectiveRingPart then objectiveRingPart:Destroy(); objectiveRingPart = nil end
		return
	end
	if not objectiveRingPart or not objectiveRingPart.Parent then
		local p = Instance.new("Part")
		p.Name = "ObjectiveZone"
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = Enum.Material.Neon
		p.Transparency = 0.72
		p.Size = Vector3.new(0.4, MatchDefinitions.ObjectiveRadius * 2, MatchDefinitions.ObjectiveRadius * 2)
		p.CFrame = CFrame.new(MatchDefinitions.ObjectiveCenter) * CFrame.Angles(0, 0, math.pi / 2)
		p.Parent = Workspace
		objectiveRingPart = p
	end
	objectiveRingPart.Color = if objectiveOwner == 1 then Color3.fromRGB(0, 215, 255)
		elseif objectiveOwner == 2 then Color3.fromRGB(255, 82, 92)
		else Color3.fromRGB(220, 228, 240)
end

local function ensureCharacterReady(player: Player): (Model?, BasePart?, Humanoid?)
	if not player.Parent then return nil, nil, nil end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (char and hum and hum.Health > 0 and root and root:IsA("BasePart")) then
		local ok = pcall(function() player:LoadCharacter() end)
		if not ok or not player.Parent then return nil, nil, nil end
		char = player.Character or player.CharacterAdded:Wait()
		if not char then return nil, nil, nil end
		root = char:WaitForChild("HumanoidRootPart", 4)
		hum = char:WaitForChild("Humanoid", 4) :: Humanoid?
	end
	if char and root and root:IsA("BasePart") and hum then return char, root, hum end
	return nil, nil, nil
end

local function teleportPlayer(player: Player, cf: CFrame, setYaw: boolean)
	local char, root, hum = ensureCharacterReady(player)
	if not (char and root and hum) then return end
	AntiExploitService.MarkTeleport(player)
	pcall(function() player:RequestStreamAroundAsync(cf.Position, 2) end)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = cf
	hum.Health = hum.MaxHealth
	if setYaw then pendingSpawnYaw[player] = yawFromCFrame(cf) end
	WeaponService.RefillAllSlots(player)
end

local function setPlayerMovementFrozen(player: Player, frozen: boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = frozen
		if frozen then root.AssemblyLinearVelocity = Vector3.zero end
	end
end

local function getParticipantList(): { Player }
	local list = {}
	for p in participants do if p.Parent then table.insert(list, p) end end
	return list
end

local function removeFromQueue(player: Player)
	local idx = table.find(queuePlayers, player)
	if idx then table.remove(queuePlayers, idx) end
end

local function pickBalancedTeam(): number
	local cA, cB = 0, 0
	for p, st in participants do
		if p.Parent then if st.Team == 1 then cA += 1 elseif st.Team == 2 then cB += 1 end end
	end
	return if cA <= cB then 1 else 2
end

local function buildScoreboardRows(): { Types.ScoreboardRow }
	local rows: { Types.ScoreboardRow } = {}
	for p, st in participants do
		if p.Parent then
			local prof = DataService.GetProfile(p)
			table.insert(rows, {
				UserId = p.UserId, Name = p.Name, Team = st.Team,
				Kills = st.Kills, Deaths = st.Deaths, Headshots = st.Headshots,
				Score = st.Score, Alive = st.Alive, RankId = prof.RankId, Rating = prof.Rating,
			})
		end
	end
	table.sort(rows, function(a, b)
		if a.Score ~= b.Score then return a.Score > b.Score end
		if a.Kills ~= b.Kills then return a.Kills > b.Kills end
		return a.Deaths < b.Deaths
	end)
	return rows
end

local function syncAll()
	if not remoteMap then return end
	local rows = buildScoreboardRows()
	local modeDef = MatchDefinitions.Modes[modeId]
	local count = #rows
	local maxPlayers = if modeDef.Id == "FreeForAll" then 12 else modeDef.TeamSize * modeDef.TeamCount
	local roomActive = phase ~= "LOBBY" and phase ~= "QUEUE"
	local lockTag = if isPrivate then ` [PRIVATE]` else ""
	local roomSummary = if roomActive
		then `{modeDef.DisplayName}{lockTag} • {mapId} • {count}/{maxPlayers} • {phase}`
		elseif #queuePlayers > 0 then `Queue active ({#queuePlayers} waiting for {MatchDefinitions.Modes[queueMode].DisplayName})`
		else "No active room — host, queue, or Practice Range!"

	for _, p in Players:GetPlayers() do
		local st = participants[p]
		local inQ = table.find(queuePlayers, p) ~= nil
		local yaw = pendingSpawnYaw[p]
		pendingSpawnYaw[p] = nil
		local payload: Types.MatchStatePayload = {
			Phase = if st then phase elseif inQ then "QUEUE" else "LOBBY",
			InMatch = st ~= nil and (phase == "ROUND_START" or phase == "IN_PROGRESS" or phase == "ROUND_END" or phase == "MATCH_END" or phase == "COUNTDOWN"),
			InPractice = practicePlayers[p] == true,
			InQueue = inQ, QueueCount = #queuePlayers,
			MyTeam = if st then st.Team else 0,
			ModeId = modeId, MapId = mapId, Ranked = isRanked, Private = isPrivate,
			RoomCode = if st or not isPrivate then roomCode else "",
			HostUserId = hostUserId, Timer = math.max(0, math.ceil(timer)), Round = roundNum,
			TeamScores = { [1] = teamScores[1] or 0, [2] = teamScores[2] or 0 },
			ObjectiveOwner = objectiveOwner, ObjectiveProgress = objectiveProgress,
			ParticipantCount = count, MaxPlayers = maxPlayers,
			BannerText = if st then bannerText else "",
			SpawnYaw = yaw, MatchSessionId = matchSessionId, Rows = rows,
			Result = if st and phase == "MATCH_END" then lastResult else nil,
			RoomActive = roomActive, RoomSummary = roomSummary,
		}
		remoteMap.MatchStateSync:FireClient(p, payload)
	end
end

local function returnToLobby(player: Player)
	participants[player] = nil; practicePlayers[player] = nil; respawnPending[player] = nil
	removeFromQueue(player)
	setPlayerMovementFrozen(player, false)
	local idx = table.find(Players:GetPlayers(), player) or 1
	teleportPlayer(player, MapService.GetLobbySpawn(idx), false)
	if #getParticipantList() == 0 then MapService.ApplyLobbyLighting(); updateObjectiveBeaconVisual() end
end

local function resetRoomToLobby()
	phase = "LOBBY"; timer = 0; roundNum = 0; hostUserId = 0; matchInitialCount = 0
	isPrivate = false; roomCode = ""; objectiveOwner = 0; objectiveProgress = 0
	teamScores = { [1] = 0, [2] = 0 }; bannerText = ""; lastResult = nil
	local copy = getParticipantList()
	participants = {}; respawnPending = {}
	updateObjectiveBeaconVisual()
	MapService.ApplyLobbyLighting()
	for i, p in copy do
		setPlayerMovementFrozen(p, false)
		task.spawn(teleportPlayer, p, MapService.GetLobbySpawn(i), false)
	end
	syncAll()
end

local function spawnMatchParticipants(freeze: boolean)
	local slotA, slotB, slotFfa = 1, 1, 1
	for _, p in getParticipantList() do
		local st = participants[p]
		if st then
			st.Alive = true
			local cf: CFrame
			if st.Team == 1 then cf = MapService.GetMatchSpawn(1, slotA); slotA += 1
			elseif st.Team == 2 then cf = MapService.GetMatchSpawn(2, slotB); slotB += 1
			else cf = MapService.GetMatchSpawn(0, slotFfa); slotFfa += 1 end
			teleportPlayer(p, cf, true)
			setPlayerMovementFrozen(p, freeze)
		end
	end
end

local function startNewRound()
	roundNum += 1
	local modeDef = MatchDefinitions.Modes[modeId]
	phase = "ROUND_START"; timer = 2.8
	bannerText = if modeDef.RoundBased then `ROUND {roundNum} — LOCK IN` else "MATCH STARTING"
	MapService.LoadMap(mapId)
	spawnMatchParticipants(true)
	updateObjectiveBeaconVisual()
	remoteMap.SoundEvent:FireAllClients("Countdown", Vector3.zero, 0.5)
	syncAll()
end

local function finishMatch(winnerTeam: number, winnerName: string)
	if phase == "MATCH_END" then return end
	phase = "MATCH_END"; timer = 8.5; bannerText = `{winnerName} WINS`
	updateObjectiveBeaconVisual()

	local modeDef = MatchDefinitions.Modes[modeId]
	local rewardsMap: { [number]: { XP: number, Coins: number, RatingDelta: number, BPXP: number, Outcome: string } } = {}
	local allowRankedDelta = isRanked and modeDef.RankedEligible and matchInitialCount >= 2

	local sumA, cntA, sumB, cntB = 0, 0, 0, 0
	for p, st in participants do
		local r = DataService.GetProfile(p).Rating
		if st.Team == 1 then sumA += r; cntA += 1
		elseif st.Team == 2 then sumB += r; cntB += 1 end
	end
	local avgA = if cntA > 0 then sumA / cntA else 1000
	local avgB = if cntB > 0 then sumB / cntB else 1000
	local topKills = 0
	for _, st in participants do if st.Kills > topKills then topKills = st.Kills end end

	for p, st in participants do
		if p.Parent then
			setPlayerMovementFrozen(p, false)
			local outcome: "WIN" | "LOSS" | "DRAW" = if winnerTeam == -1 then "DRAW"
				elseif modeDef.Id == "FreeForAll" then (if p.Name == winnerName then "WIN" else "LOSS")
				else (if st.Team == winnerTeam then "WIN" else "LOSS")
			local xp, coins, bpXP = ProgressionService.RecordMatchOutcome(p, modeId, outcome, st.Kills, st.Deaths, st.Headshots)
			local myAvg = if st.Team == 1 then avgA else avgB
			local enAvg = if st.Team == 1 then avgB else avgA
			local delta = RankedService.ApplyMatchResult(p, modeId, mapId, allowRankedDelta, outcome, st.Kills, st.Deaths, st.Headshots, myAvg, enAvg)
			rewardsMap[p.UserId] = { XP = xp, Coins = coins, RatingDelta = delta, BPXP = bpXP, Outcome = outcome }
			remoteMap.SoundEvent:FireClient(p, if outcome == "LOSS" then "Defeat" else "Victory", Vector3.zero, 0.65)
		end
	end

	lastResult = {
		WinnerTeam = winnerTeam, WinnerName = winnerName,
		Scores = { [1] = teamScores[1] or 0, [2] = teamScores[2] or 0 },
		IsFFA = modeDef.Id == "FreeForAll", TopKills = topKills, RewardsByUserId = rewardsMap,
	}
	syncAll()
end

local function beginMatchExecution()
	local plist = getParticipantList()
	if #plist < 1 then resetRoomToLobby(); return end
	local modeDef = MatchDefinitions.Modes[modeId]
	matchSessionId += 1; matchInitialCount = #plist
	objectiveOwner = 0; objectiveProgress = 0; objectiveTickAcc = 0
	MapService.LoadMap(mapId)
	teamScores = { [1] = 0, [2] = 0 }; roundNum = 0; lastResult = nil; respawnPending = {}

	local teams = MatchmakingService.AssignTeams(plist, modeDef, PartyService.GetPartyId)
	for p, teamNum in teams do
		local st = participants[p]
		if st then st.Team = teamNum; st.Kills = 0; st.Deaths = 0; st.Headshots = 0; st.Score = 0; st.Alive = true end
	end
	startNewRound()
end

local function checkRoundOrMatchEnd()
	if phase ~= "IN_PROGRESS" then return end
	local modeDef = MatchDefinitions.Modes[modeId]

	if modeDef.Id == "FreeForAll" then
		for p, st in participants do if st.Kills >= modeDef.TargetScore then finishMatch(0, p.Name); return end end
		if matchInitialCount >= 2 and #getParticipantList() == 1 then finishMatch(0, getParticipantList()[1].Name) end
		return
	end

	local totalA, totalB, aliveA, aliveB = 0, 0, 0, 0
	for p, st in participants do
		if p.Parent then
			if st.Team == 1 then totalA += 1; if st.Alive then aliveA += 1 end
			elseif st.Team == 2 then totalB += 1; if st.Alive then aliveB += 1 end end
		end
	end
	if matchInitialCount >= 2 then
		if totalA == 0 and totalB > 0 then finishMatch(2, "TEAM BRAVO (FORFEIT)"); return
		elseif totalB == 0 and totalA > 0 then finishMatch(1, "TEAM ALPHA (FORFEIT)"); return end
	end

	if not modeDef.RoundBased then
		if (teamScores[1] or 0) >= modeDef.TargetScore then finishMatch(1, "TEAM ALPHA")
		elseif (teamScores[2] or 0) >= modeDef.TargetScore then finishMatch(2, "TEAM BRAVO") end
		return
	end

	local winner: number? = nil
	if aliveA == 0 and aliveB > 0 then winner = 2
	elseif aliveB == 0 and aliveA > 0 then winner = 1
	elseif aliveA == 0 and aliveB == 0 then winner = -1 end
	if winner then
		if winner == 1 or winner == 2 then
			teamScores[winner] = (teamScores[winner] or 0) + 1
			bannerText = if winner == 1 then "TEAM ALPHA SCORES" else "TEAM BRAVO SCORES"
		else bannerText = "ROUND DRAW" end
		if (teamScores[1] or 0) >= modeDef.RoundsToWin then finishMatch(1, "TEAM ALPHA")
		elseif (teamScores[2] or 0) >= modeDef.RoundsToWin then finishMatch(2, "TEAM BRAVO")
		else phase = "ROUND_END"; timer = 2.6; syncAll() end
	end
end

local function stepObjective(dt: number)
	if phase ~= "IN_PROGRESS" or not MatchDefinitions.Modes[modeId].HasObjective then return end
	local onA, onB = 0, 0
	local center = MatchDefinitions.ObjectiveCenter
	local rad = MatchDefinitions.ObjectiveRadius
	for p, st in participants do
		if p.Parent and st.Alive and p.Character then
			local root = p.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local distXZ = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z).Magnitude
				if distXZ <= rad then
					if st.Team == 1 then onA += 1 elseif st.Team == 2 then onB += 1 end
				end
			end
		end
	end
	if onA > onB then objectiveProgress = math.min(100, objectiveProgress + (onA - onB) * dt * 28)
	elseif onB > onA then objectiveProgress = math.max(-100, objectiveProgress - (onB - onA) * dt * 28) end
	if objectiveProgress >= 100 then objectiveOwner = 1
	elseif objectiveProgress <= -100 then objectiveOwner = 2 end

	if objectiveOwner == 1 or objectiveOwner == 2 then
		objectiveTickAcc += dt
		if objectiveTickAcc >= 3.0 then
			objectiveTickAcc -= 3.0
			teamScores[objectiveOwner] = (teamScores[objectiveOwner] or 0) + 1
			checkRoundOrMatchEnd()
		end
	end
	updateObjectiveBeaconVisual()
end

local function canDamage(attacker: Player, victim: Player?, targetModel: Model): boolean
	if not victim then
		return practicePlayers[attacker] == true and targetModel.Parent ~= nil and targetModel.Parent.Name == "PracticeRange"
	end
	if attacker == victim or phase ~= "IN_PROGRESS" then return false end
	local stA = participants[attacker]; local stB = participants[victim]
	if not (stA and stB and stA.Alive and stB.Alive) then return false end
	if modeId ~= "FreeForAll" and stA.Team == stB.Team then return false end
	return true
end

local function onKill(killer: Player, victim: Player?, weaponId: string, isHeadshot: boolean)
	if not victim then return end
	local stK = participants[killer]; local stV = participants[victim]
	if stK then
		stK.Kills += 1; stK.Score += if isHeadshot then 125 else 100
		if isHeadshot then stK.Headshots += 1 end
		if modeId == "Team4v4" and (stK.Team == 1 or stK.Team == 2) then
			teamScores[stK.Team] = (teamScores[stK.Team] or 0) + 1
		end
	end
	if stV then stV.Deaths += 1; stV.Alive = false end
	ProgressionService.RecordKill(killer, victim, weaponId, isHeadshot)
	ProgressionService.RecordDeath(victim)

	local modeDef = MatchDefinitions.Modes[modeId]
	if not modeDef.RoundBased and phase == "IN_PROGRESS" and stV then
		respawnPending[victim] = true
		task.delay(2.5, function()
			if phase == "IN_PROGRESS" and participants[victim] and respawnPending[victim] and victim.Parent then
				respawnPending[victim] = nil
				local ok = pcall(function() victim:LoadCharacter() end)
				if ok then
					local char = victim.Character or victim.CharacterAdded:Wait()
					if char then char:WaitForChild("HumanoidRootPart", 4) end
				end
				if participants[victim] then
					participants[victim].Alive = true
					teleportPlayer(victim, MapService.GetMatchSpawn(participants[victim].Team, math.random(1, 4)), true)
					syncAll()
				end
			end
		end)
	end
	checkRoundOrMatchEnd()
	syncAll()
end

local function joinParticipant(player: Player)
	practicePlayers[player] = nil
	removeFromQueue(player)
	setPlayerMovementFrozen(player, false)
	if not participants[player] then
		participants[player] = { Player = player, Team = 1, Kills = 0, Deaths = 0, Headshots = 0, Score = 0, Alive = true }
	end
end

local function tryLaunchFromQueue()
	if phase ~= "LOBBY" then return end
	local mDef = MatchDefinitions.Modes[queueMode]
	if #queuePlayers >= mDef.MinPlayersToStart then
		modeId = queueMode; mapId = queueMap; isRanked = queueRanked and mDef.RankedEligible; isPrivate = false; roomCode = ""
		participants = {}
		local batch = table.clone(queuePlayers)
		queuePlayers = {}
		hostUserId = batch[1].UserId
		for _, p in batch do if p.Parent then joinParticipant(p) end end
		phase = "COUNTDOWN"; timer = 8; bannerText = "MATCH FOUND — LAUNCHING"
		syncAll()
	end
end

local function handleMatchAction(player: Player, action: any, payload: any)
	if not AntiExploitService.CheckRateLimit(player, "MatchAction", 8, 5) then return end
	if typeof(action) ~= "string" then return end
	local data = if typeof(payload) == "table" then payload else {}

	if action == "EnterPractice" then
		removeFromQueue(player)
		if participants[player] then
			participants[player] = nil; setPlayerMovementFrozen(player, false)
			if #getParticipantList() == 0 then resetRoomToLobby() end
		end
		practicePlayers[player] = true
		MapService.ApplyPracticeLighting()
		teleportPlayer(player, MapService.GetPracticeSpawn(math.random(1, 4)), true)
		syncAll()

	elseif action == "LeaveMatch" then
		local wasInMatch = participants[player] ~= nil
		returnToLobby(player)
		if wasInMatch then
			local rem = getParticipantList()
			if #rem == 0 and phase ~= "LOBBY" then resetRoomToLobby(); return
			elseif hostUserId == player.UserId and #rem > 0 then hostUserId = rem[1].UserId end
			if phase == "IN_PROGRESS" or phase == "ROUND_START" then checkRoundOrMatchEnd() end
		end
		syncAll()

	elseif action == "EnterQueue" then
		if phase ~= "LOBBY" and not isPrivate then
			handleMatchAction(player, "JoinMatch", {})
			return
		end
		local reqMode: Types.GameModeId = if typeof(data.ModeId) == "string" and MatchDefinitions.Modes[data.ModeId] then data.ModeId else "Duel1v1"
		local reqMap: Types.MapId = if typeof(data.MapId) == "string" and MatchDefinitions.GetMap(data.MapId) then data.MapId else "CyberArena"
		if reqMode == "PracticeRange" then handleMatchAction(player, "EnterPractice", {}); return end
		queueMode = reqMode; queueMap = reqMap; queueRanked = data.Ranked == true
		for _, member in PartyService.GetPartyMembers(player) do
			if not table.find(queuePlayers, member) then table.insert(queuePlayers, member) end
		end
		remoteMap.Notification:FireClient(player, "QUEUE", `Queued for {MatchDefinitions.Modes[reqMode].DisplayName}`, "info")
		tryLaunchFromQueue()
		syncAll()

	elseif action == "LeaveQueue" then
		removeFromQueue(player)
		syncAll()

	elseif action == "CreateMatch" or action == "QuickPlay" then
		local reqMode: Types.GameModeId = if typeof(data.ModeId) == "string" and MatchDefinitions.Modes[data.ModeId] then data.ModeId else "Duel1v1"
		local reqMap: Types.MapId = if typeof(data.MapId) == "string" and MatchDefinitions.GetMap(data.MapId) then data.MapId else "CyberArena"
		if reqMode == "PracticeRange" then handleMatchAction(player, "EnterPractice", {}); return end

		if phase ~= "LOBBY" and action == "QuickPlay" then
			if isPrivate then
				remoteMap.Notification:FireClient(player, "PRIVATE ROOM", "Enter the room code to join this match.", "warn")
				return
			end
			joinParticipant(player)
			if phase == "IN_PROGRESS" then
				local modeDef = MatchDefinitions.Modes[modeId]
				local t = if modeDef.Id == "FreeForAll" then 0 else pickBalancedTeam()
				participants[player].Team = t
				teleportPlayer(player, MapService.GetMatchSpawn(t, math.random(1, 4)), true)
			end
			syncAll()
			return
		end
		if phase ~= "LOBBY" and hostUserId ~= player.UserId then
			remoteMap.Notification:FireClient(player, "ROOM BUSY", "A match is active. Click JOIN ROOM or enter code!", "warn")
			return
		end
		for oldP in participants do setPlayerMovementFrozen(oldP, false) end
		modeId = reqMode; mapId = reqMap
		isRanked = (data.Ranked == true) and MatchDefinitions.Modes[reqMode].RankedEligible
		isPrivate = (data.Private == true)
		roomCode = if isPrivate then generateRoomCode() else ""
		hostUserId = player.UserId; participants = {}; matchInitialCount = 0
		for _, member in PartyService.GetPartyMembers(player) do joinParticipant(member) end
		phase = "COUNTDOWN"; timer = 15
		bannerText = if isPrivate then `PRIVATE ROOM [{roomCode}] — HOST: START NOW` else "WAITING FOR PLAYERS (HOST: START NOW)"
		if isPrivate then
			remoteMap.Notification:FireClient(player, "PRIVATE ROOM CREATED", `Share code: {roomCode}`, "gold")
		end
		syncAll()

	elseif action == "JoinByCode" then
		local code = if typeof(data.Code) == "string" then string.upper(string.gsub(data.Code, "%s+", "")) else ""
		if phase == "LOBBY" or roomCode == "" or code ~= roomCode then
			remoteMap.Notification:FireClient(player, "INVALID CODE", "No active private room matches that code.", "warn")
			return
		end
		for _, member in PartyService.GetPartyMembers(player) do
			joinParticipant(member)
			if phase == "IN_PROGRESS" then
				local t = if MatchDefinitions.Modes[modeId].Id == "FreeForAll" then 0 else pickBalancedTeam()
				participants[member].Team = t
				teleportPlayer(member, MapService.GetMatchSpawn(t, math.random(1, 4)), true)
			end
		end
		syncAll()

	elseif action == "JoinMatch" then
		if phase == "LOBBY" then remoteMap.Notification:FireClient(player, "NO ROOM", "Create a match first.", "warn"); return end
		if isPrivate then remoteMap.Notification:FireClient(player, "PRIVATE ROOM", "Use the 4-letter Room Code to join.", "warn"); return end
		for _, member in PartyService.GetPartyMembers(player) do
			joinParticipant(member)
			if phase == "IN_PROGRESS" then
				local t = if MatchDefinitions.Modes[modeId].Id == "FreeForAll" then 0 else pickBalancedTeam()
				participants[member].Team = t
				teleportPlayer(member, MapService.GetMatchSpawn(t, math.random(1, 4)), true)
			end
		end
		syncAll()

	elseif action == "StartNow" then
		if phase ~= "COUNTDOWN" then return end
		if hostUserId ~= player.UserId then remoteMap.Notification:FireClient(player, "HOST ONLY", "Only the room host can start early.", "warn"); return end
		if #getParticipantList() < 1 then return end
		beginMatchExecution()
	end
end

function MatchService.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	Players.CharacterAutoLoads = false
	CombatService.SetCanDamageHook(canDamage)
	CombatService.SetOnKillHook(onKill)
	remoteMap.MatchAction.OnServerEvent:Connect(handleMatchAction)

	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(char)
			local hum = char:WaitForChild("Humanoid", 4) :: Humanoid?
			if hum then
				hum.Died:Connect(function()
					if practicePlayers[player] then
						task.delay(1.8, function()
							if practicePlayers[player] and player.Parent then
								pcall(function() player:LoadCharacter() end)
								local c = player.Character or player.CharacterAdded:Wait()
								if c then c:WaitForChild("HumanoidRootPart", 4) end
								teleportPlayer(player, MapService.GetPracticeSpawn(math.random(1, 4)), true)
								syncAll()
							end
						end)
					elseif not participants[player] then
						task.delay(1.5, function()
							if not participants[player] and player.Parent then teleportPlayer(player, MapService.GetLobbySpawn(math.random(1, 4)), false) end
						end)
					end
				end)
			end
		end)
		task.spawn(function() teleportPlayer(player, MapService.GetLobbySpawn(math.random(1, 4)), false); syncAll() end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do onPlayerAdded(p) end

	Players.PlayerRemoving:Connect(function(player)
		removeFromQueue(player)
		local wasInMatch = participants[player] ~= nil
		participants[player] = nil; practicePlayers[player] = nil; respawnPending[player] = nil; pendingSpawnYaw[player] = nil
		if wasInMatch then
			local remaining = getParticipantList()
			if #remaining == 0 then resetRoomToLobby()
			else
				if hostUserId == player.UserId then hostUserId = remaining[1].UserId end
				if phase == "IN_PROGRESS" or phase == "ROUND_START" then checkRoundOrMatchEnd() end
				syncAll()
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			if phase == "IN_PROGRESS" then stepObjective(0.5) end
			if phase ~= "LOBBY" then
				local prevSec = math.ceil(timer)
				timer -= 0.5
				local dirtySync = (math.ceil(timer) ~= prevSec) or (MatchDefinitions.Modes[modeId].HasObjective and phase == "IN_PROGRESS")

				if phase == "COUNTDOWN" and timer <= 0 then
					local modeDef = MatchDefinitions.Modes[modeId]
					if #getParticipantList() >= modeDef.MinPlayersToStart then beginMatchExecution(); dirtySync = false
					else timer = 12; bannerText = if isPrivate then `PRIVATE [{roomCode}] — WAITING` else "NEED MORE PLAYERS (HOST: START NOW)"; dirtySync = true end
				elseif phase == "ROUND_START" and timer <= 0 then
					phase = "IN_PROGRESS"
					local modeDef = MatchDefinitions.Modes[modeId]
					timer = if modeDef.RoundBased then modeDef.RoundDurationSec else modeDef.MatchDurationSec
					bannerText = if modeDef.HasObjective then "CAPTURE THE CENTER ZONE!" else ""
					for p in participants do setPlayerMovementFrozen(p, false) end
					updateObjectiveBeaconVisual()
					remoteMap.SoundEvent:FireAllClients("RoundGo", Vector3.zero, 0.6)
					dirtySync = true
				elseif phase == "IN_PROGRESS" and timer <= 0 then
					if modeId == "FreeForAll" then
						local bestP: Player? = nil; local bestK = -1
						for p, st in participants do if st.Kills > bestK then bestK = st.Kills; bestP = p end end
						finishMatch(0, bestP and bestP.Name or "NOBODY")
					else
						local a, b = teamScores[1] or 0, teamScores[2] or 0
						if a > b then finishMatch(1, "TEAM ALPHA")
						elseif b > a then finishMatch(2, "TEAM BRAVO")
						else finishMatch(-1, "DRAW") end
					end
					dirtySync = false
				elseif phase == "ROUND_END" and timer <= 0 then startNewRound(); dirtySync = false
				elseif phase == "MATCH_END" and timer <= 0 then resetRoomToLobby(); dirtySync = false end
				if dirtySync then syncAll() end
			end
		end
	end)
end

return MatchService
