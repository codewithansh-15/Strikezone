--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local BattlePassConfig = require(ReplicatedStorage.Shared.Config.BattlePassConfig)
local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local MissionConfig = require(ReplicatedStorage.Shared.Config.MissionConfig)
local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CameraController = require(script.Parent.CameraController)
local HUDController = require(script.Parent.HUDController)
local MobileController = require(script.Parent.MobileController)
local SoundController = require(script.Parent.SoundController)

local MenuController = {}

local localPlayer = Players.LocalPlayer
local remoteMap: Remotes.RemoteMap

local screenGui: ScreenGui
local uiScale: UIScale
local mainPanel: Frame
local resultsPanel: Frame
local resultsCountdownLbl: TextLabel? = nil
local playStatusLbl: TextLabel? = nil
local toastFrame: Frame
local headerStatsLbl: TextLabel
local resumeBtn: TextButton
local tabButtons: { [string]: TextButton } = {}
local tabPages: { [string]: ScrollingFrame } = {}

local activeTab = "PLAY"
local menuOpen = true
local selectedMode: Types.GameModeId = "Duel1v1"
local selectedMap: Types.MapId = "CyberArena"
local selectedRanked = false
local selectedPrivate = false
local selectedWeaponId = "AssaultRifle"
local selectedSkinPreview = "Default"
local editMobileOn = false
local joinCodeText = ""
local lastPlayStructuralKey = ""
local lastResultsSessionId = -1
local lastMatchSessionSeen = -1
local previewSpinModels: { { Model: Model, BaseCF: CFrame, Speed: number } } = {}
local friendsCache: { { UserName: string, VisitorId: number, IsOnline: boolean } }? = nil

local profile: Types.PlayerProfile? = nil
local matchState: Types.MatchStatePayload? = nil
local partyState: Types.PartySyncPayload? = nil

local COLORS = {
	BG = Color3.fromRGB(10, 14, 22),
	Sidebar = Color3.fromRGB(14, 19, 30),
	Card = Color3.fromRGB(20, 26, 40),
	CardAlt = Color3.fromRGB(30, 39, 58),
	Cyan = Color3.fromRGB(0, 214, 255),
	Coral = Color3.fromRGB(255, 82, 92),
	Mint = Color3.fromRGB(68, 232, 154),
	Gold = Color3.fromRGB(246, 200, 68),
	Purple = Color3.fromRGB(190, 108, 255),
	Text = Color3.fromRGB(242, 248, 255),
	Muted = Color3.fromRGB(148, 168, 198),
}

local function corner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, radius); c.Parent = inst
end
local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, textSize: number, color: Color3, bold: boolean?, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size; l.Position = pos; l.BackgroundTransparency = 1
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.Text = text; l.TextSize = textSize; l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Left; l.TextWrapped = true; l.Parent = parent
	return l
end
local function button(parent: Instance, text: string, size: UDim2, pos: UDim2, bg: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = size; b.Position = pos; b.BackgroundColor3 = bg; b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBold; b.Text = text; b.TextSize = 11; b.TextColor3 = COLORS.Text
	b.AutoButtonColor = true; b.Parent = parent; corner(b, 8)
	b.Activated:Connect(function() SoundController.Play("UIClick", nil, 0.25); onClick() end)
	return b
end
local function clearPage(page: Instance)
	for _, c in page:GetChildren() do if c:IsA("GuiObject") then c:Destroy() end end
	for i = #previewSpinModels, 1, -1 do
		if not previewSpinModels[i].Model.Parent then table.remove(previewSpinModels, i) end
	end
end

-- Live spinning 3D weapon preview widget
local function makeWeaponViewport(parent: Instance, size: UDim2, pos: UDim2, weaponId: string, skinId: string, charmId: string?): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Size = size; vp.Position = pos; vp.BackgroundColor3 = Color3.fromRGB(12, 16, 26)
	vp.BorderSizePixel = 0; vp.Ambient = Color3.fromRGB(175, 192, 220); vp.LightColor = Color3.fromRGB(255, 250, 240)
	vp.LightDirection = Vector3.new(-1, -1, -1); vp.Parent = parent; corner(vp, 10)
	Instance.new("UIStroke", vp).Color = COLORS.CardAlt

	local model = WeaponModelBuilder.Build(weaponId, skinId, false, charmId)
	local originCF = CFrame.new(0, 0, 0)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			local off = d:GetAttribute("LocalOffset")
			d.CFrame = originCF * (if typeof(off) == "CFrame" then off else CFrame.new())
		end
	end
	model.Parent = vp
	table.insert(previewSpinModels, { Model = model, BaseCF = originCF, Speed = 0.65 })

	local cam = Instance.new("Camera")
	cam.CFrame = CFrame.lookAt(Vector3.new(3.2, 1.1, 2.8), Vector3.new(0, 0.05, -0.5))
	cam.FieldOfView = 42; cam.Parent = vp; vp.CurrentCamera = cam
	return vp
end

local function showToast(title: string, message: string, kind: string)
	if not toastFrame then return end
	local tint = if kind == "success" then COLORS.Mint elseif kind == "warn" then COLORS.Coral elseif kind == "gold" then COLORS.Gold else COLORS.Cyan
	local box = Instance.new("Frame"); box.Size = UDim2.fromOffset(296, 56); box.BackgroundColor3 = COLORS.BG; box.BackgroundTransparency = 0.06; box.BorderSizePixel = 0; box.Parent = toastFrame; corner(box, 9)
	local s = Instance.new("UIStroke", box); s.Color = tint; s.Transparency = 0.55
	local bar = Instance.new("Frame"); bar.Size = UDim2.new(0, 4, 1, 0); bar.BackgroundColor3 = tint; bar.BorderSizePixel = 0; bar.Parent = box
	label(box, title, UDim2.new(1, -18, 0, 18), UDim2.fromOffset(14, 7), 12, tint, true)
	label(box, message, UDim2.new(1, -18, 0, 26), UDim2.fromOffset(14, 24), 11, COLORS.Text, false)
	task.delay(3.5, function() if box.Parent then box:Destroy() end end)
end

local function syncCombatMode()
	local inCombat = (matchState ~= nil) and (matchState.InPractice or (matchState.InMatch and matchState.Phase ~= "COUNTDOWN" and matchState.Phase ~= "MATCH_END"))
	local showMenu = menuOpen or not inCombat
	local isResults = (matchState ~= nil) and (matchState.Phase == "MATCH_END") and (matchState.Result ~= nil)
	mainPanel.Visible = showMenu and not isResults
	resultsPanel.Visible = isResults
	resumeBtn.Visible = inCombat
	CameraController.SetVictoryOrbit(isResults)
	CameraController.SetCombatActive(inCombat)
	CameraController.SetMenuOpen(showMenu or isResults)
	HUDController.SetVisible(inCombat and not showMenu and not isResults)
	MobileController.SetCombatVisible(inCombat and not showMenu and not isResults)
end

local function updateResponsiveScale()
	local cam = Workspace.CurrentCamera
	if not cam or not uiScale then return end
	local v = cam.ViewportSize
	uiScale.Scale = math.clamp(math.min(v.X / 1060, v.Y / 650), 0.50, 1.06)
end

local rebuildActiveTab: () -> ()

local function setTab(tabName: string)
	activeTab = tabName
	for name, btn in tabButtons do
		btn.BackgroundColor3 = if name == tabName then COLORS.Cyan else COLORS.Sidebar
		btn.TextColor3 = if name == tabName then COLORS.BG else COLORS.Text
	end
	for name, page in tabPages do page.Visible = (name == tabName) end
	rebuildActiveTab()
end

local function makeStatBar(parent: Instance, title: string, value: number, maxVal: number, posY: number, color: Color3)
	label(parent, title, UDim2.fromOffset(80, 16), UDim2.fromOffset(12, posY), 10, COLORS.Muted, true)
	local bg = Instance.new("Frame"); bg.Size = UDim2.new(1, -104, 0, 8); bg.Position = UDim2.fromOffset(92, posY + 4); bg.BackgroundColor3 = Color3.fromRGB(30, 38, 54); bg.BorderSizePixel = 0; bg.Parent = parent; corner(bg, 4)
	local fill = Instance.new("Frame"); fill.Size = UDim2.fromScale(math.clamp(value / maxVal, 0.05, 1), 1); fill.BackgroundColor3 = color; fill.BorderSizePixel = 0; fill.Parent = bg; corner(fill, 4)
end

local function computePlayStructuralKey(): string
	local pKey = if partyState then `{#partyState.Members}_{#partyState.LobbyPlayers}_{partyState.PendingInviteFromName or ""}` else "none"
	local mKey = if matchState then `{matchState.Phase}_{matchState.InMatch}_{matchState.InPractice}_{matchState.InQueue}_{matchState.RoomActive}_{matchState.Private}_{matchState.RoomCode}_{matchState.HostUserId}` else "none"
	return `{selectedMode}|{selectedMap}|{tostring(selectedRanked)}|{tostring(selectedPrivate)}|{pKey}|{mKey}`
end

local function renderPlayTab(page: ScrollingFrame)
	clearPage(page)
	lastPlayStructuralKey = computePlayStructuralKey()
	local y = 0

	local statusCard = Instance.new("Frame"); statusCard.Size = UDim2.new(1, -12, 0, 56); statusCard.Position = UDim2.fromOffset(0, y); statusCard.BackgroundColor3 = COLORS.Card; statusCard.Parent = page; corner(statusCard, 10)
	Instance.new("UIStroke", statusCard).Color = COLORS.Cyan
	local codeSuffix = if matchState and matchState.RoomCode ~= "" then `  [CODE: {matchState.RoomCode}]` else ""
	playStatusLbl = label(statusCard, (if matchState then matchState.RoomSummary else "Ready to deploy.") .. codeSuffix, UDim2.new(0.56, 0, 1, 0), UDim2.fromOffset(14, 0), 12, COLORS.Text, true)

	if matchState and matchState.InQueue then
		button(statusCard, "LEAVE QUEUE", UDim2.fromOffset(120, 32), UDim2.new(1, -132, 0.5, -16), COLORS.Coral, function() remoteMap.MatchAction:FireServer("LeaveQueue", {}) end)
	elseif matchState and matchState.RoomActive and not matchState.InMatch and not matchState.Private then
		button(statusCard, "JOIN ROOM", UDim2.fromOffset(118, 32), UDim2.new(1, -130, 0.5, -16), COLORS.Mint, function() remoteMap.MatchAction:FireServer("JoinMatch", {}) end).TextColor3 = COLORS.BG
	elseif matchState and matchState.Phase == "COUNTDOWN" and matchState.HostUserId == localPlayer.UserId then
		button(statusCard, "START NOW", UDim2.fromOffset(112, 32), UDim2.new(1, -242, 0.5, -16), COLORS.Mint, function()
			remoteMap.MatchAction:FireServer("StartNow", {}); menuOpen = false; syncCombatMode()
		end).TextColor3 = COLORS.BG
		button(statusCard, "LEAVE", UDim2.fromOffset(102, 32), UDim2.new(1, -120, 0.5, -16), COLORS.Coral, function() remoteMap.MatchAction:FireServer("LeaveMatch", {}) end)
	elseif matchState and (matchState.InMatch or matchState.InPractice) then
		button(statusCard, "LEAVE MATCH", UDim2.fromOffset(124, 32), UDim2.new(1, -136, 0.5, -16), COLORS.Coral, function() remoteMap.MatchAction:FireServer("LeaveMatch", {}) end)
	end
	y += 66

	label(page, "GAME MODES", UDim2.fromOffset(240, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	for i, mId in MatchDefinitions.ModeOrder do
		local m = MatchDefinitions.Modes[mId]
		local btn = button(page, `{m.DisplayName}\n{m.ShortDesc}`, UDim2.new(0.32, 0, 0, 50), UDim2.new(((i - 1) % 3) * 0.333, 0, 0, y + math.floor((i - 1) / 3) * 56), if selectedMode == mId then COLORS.Cyan else COLORS.Card, function()
			selectedMode = mId; renderPlayTab(page)
		end)
		btn.TextColor3 = if selectedMode == mId then COLORS.BG else COLORS.Text
	end
	y += 120

	label(page, "ARENA MAPS", UDim2.fromOffset(240, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	for i, mapDef in MatchDefinitions.Maps do
		local btn = button(page, `{mapDef.DisplayName}\n{mapDef.Theme}`, UDim2.new(0.19, 0, 0, 44), UDim2.new(((i - 1) % 5) * 0.198, 0, 0, y), if selectedMap == mapDef.Id then mapDef.AccentColor else COLORS.Card, function()
			selectedMap = mapDef.Id; renderPlayTab(page)
		end)
		btn.TextSize = 10; btn.TextColor3 = if selectedMap == mapDef.Id then COLORS.BG else COLORS.Text
	end
	y += 54

	-- Toggles & Launch Buttons
	button(page, if selectedRanked then "RANKED: ON" else "RANKED: OFF", UDim2.fromOffset(102, 38), UDim2.fromOffset(0, y), if selectedRanked then COLORS.Gold else COLORS.CardAlt, function()
		selectedRanked = not selectedRanked; renderPlayTab(page)
	end).TextColor3 = if selectedRanked then COLORS.BG else COLORS.Text
	button(page, if selectedPrivate then "PRIVATE: ON" else "PUBLIC", UDim2.fromOffset(96, 38), UDim2.fromOffset(108, y), if selectedPrivate then COLORS.Purple else COLORS.CardAlt, function()
		selectedPrivate = not selectedPrivate; renderPlayTab(page)
	end).TextColor3 = if selectedPrivate then COLORS.BG else COLORS.Text
	button(page, "HOST MATCH", UDim2.fromOffset(118, 38), UDim2.fromOffset(212, y), COLORS.Cyan, function()
		remoteMap.MatchAction:FireServer("CreateMatch", { ModeId = selectedMode, MapId = selectedMap, Ranked = selectedRanked, Private = selectedPrivate })
	end).TextColor3 = COLORS.BG
	button(page, "FIND MATCH", UDim2.fromOffset(110, 38), UDim2.fromOffset(338, y), COLORS.Mint, function()
		remoteMap.MatchAction:FireServer("EnterQueue", { ModeId = selectedMode, MapId = selectedMap, Ranked = selectedRanked })
	end).TextColor3 = COLORS.BG
	button(page, "QUICK PLAY", UDim2.fromOffset(106, 38), UDim2.fromOffset(456, y), COLORS.Mint, function()
		remoteMap.MatchAction:FireServer("QuickPlay", { ModeId = selectedMode, MapId = selectedMap, Ranked = selectedRanked })
		menuOpen = false; syncCombatMode()
	end).TextColor3 = COLORS.BG
	button(page, "RANGE", UDim2.fromOffset(88, 38), UDim2.fromOffset(570, y), COLORS.CardAlt, function()
		remoteMap.MatchAction:FireServer("EnterPractice", {})
		menuOpen = false; syncCombatMode()
	end)
	y += 48

	-- Private Room Code Joiner
	local codeBox = Instance.new("TextBox")
	codeBox.Size = UDim2.fromOffset(140, 32); codeBox.Position = UDim2.fromOffset(0, y)
	codeBox.BackgroundColor3 = COLORS.Card; codeBox.BorderSizePixel = 0; codeBox.Font = Enum.Font.GothamBold
	codeBox.PlaceholderText = "ENTER CODE (e.g. A7K2)"; codeBox.Text = joinCodeText; codeBox.TextSize = 11
	codeBox.TextColor3 = COLORS.Gold; codeBox.Parent = page; corner(codeBox, 7)
	codeBox.Changed:Connect(function() joinCodeText = string.upper(string.sub(codeBox.Text, 1, 6)) end)
	button(page, "JOIN PRIVATE CODE", UDim2.fromOffset(146, 32), UDim2.fromOffset(148, y), COLORS.Purple, function()
		remoteMap.MatchAction:FireServer("JoinByCode", { Code = codeBox.Text })
	end).TextColor3 = COLORS.BG
	y += 44

	-- Party & Friends Section
	label(page, "PARTY & SQUAD", UDim2.fromOffset(220, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	if partyState and partyState.PendingInviteFromName then
		local invCard = Instance.new("Frame"); invCard.Size = UDim2.new(1, -12, 0, 40); invCard.Position = UDim2.fromOffset(0, y); invCard.BackgroundColor3 = Color3.fromRGB(26, 40, 62); invCard.Parent = page; corner(invCard, 8)
		label(invCard, `{partyState.PendingInviteFromName} invited you!`, UDim2.new(0.55, 0, 1, 0), UDim2.fromOffset(12, 0), 12, COLORS.Cyan, true)
		button(invCard, "ACCEPT", UDim2.fromOffset(82, 26), UDim2.new(1, -176, 0.5, -13), COLORS.Mint, function() remoteMap.PartyAction:FireServer("Accept") end).TextColor3 = COLORS.BG
		button(invCard, "DECLINE", UDim2.fromOffset(82, 26), UDim2.new(1, -88, 0.5, -13), COLORS.Coral, function() remoteMap.PartyAction:FireServer("Decline") end)
		y += 46
	end
	if partyState and #partyState.Members > 0 then
		local names = {}
		for _, m in partyState.Members do table.insert(names, if m.IsLeader then `{m.Name} (Leader)` else m.Name) end
		local pCard = Instance.new("Frame"); pCard.Size = UDim2.new(1, -12, 0, 34); pCard.Position = UDim2.fromOffset(0, y); pCard.BackgroundColor3 = COLORS.Card; pCard.Parent = page; corner(pCard, 8)
		label(pCard, `SQUAD: {table.concat(names, " • ")}`, UDim2.new(0.75, 0, 1, 0), UDim2.fromOffset(12, 0), 12, COLORS.Mint, true)
		button(pCard, "LEAVE", UDim2.fromOffset(72, 24), UDim2.new(1, -80, 0.5, -12), COLORS.Coral, function() remoteMap.PartyAction:FireServer("Leave") end)
		y += 40
	end
	if partyState then
		for _, lp in partyState.LobbyPlayers do
			if lp.UserId ~= localPlayer.UserId then
				local row = Instance.new("Frame"); row.Size = UDim2.new(1, -12, 0, 34); row.Position = UDim2.fromOffset(0, y); row.BackgroundColor3 = COLORS.Card; row.Parent = page; corner(row, 8)
				label(row, `{lp.Name}  •  {lp.RankId}`, UDim2.new(0.65, 0, 1, 0), UDim2.fromOffset(12, 0), 12, COLORS.Text, true)
				button(row, "INVITE", UDim2.fromOffset(82, 24), UDim2.new(1, -90, 0.5, -12), COLORS.Cyan, function() remoteMap.PartyAction:FireServer("Invite", lp.UserId) end).TextColor3 = COLORS.BG
				y += 38
			end
		end
	end

	-- Online Friends List (fetched once via Players:GetFriendsOnline)
	label(page, "ROBLOX FRIENDS", UDim2.fromOffset(220, 18), UDim2.fromOffset(2, y + 4), 11, COLORS.Muted, true); y += 24
	if not friendsCache then
		label(page, "Checking friends...", UDim2.fromOffset(200, 20), UDim2.fromOffset(4, y), 11, COLORS.Muted, false); y += 24
		task.spawn(function()
			local ok, list = pcall(function() return localPlayer:GetFriendsOnline(12) end)
			friendsCache = if ok and typeof(list) == "table" then list else {}
			if activeTab == "PLAY" and mainPanel.Visible then renderPlayTab(page) end
		end)
	elseif #friendsCache == 0 then
		label(page, "No online Roblox friends detected right now — share your game URL to squad up!", UDim2.new(1, -12, 0, 24), UDim2.fromOffset(4, y), 11, COLORS.Muted, false); y += 28
	else
		for _, fr in friendsCache do
			local fName = fr.UserName or "Friend"
			local fCard = Instance.new("Frame"); fCard.Size = UDim2.new(0.48, 0, 0, 30); fCard.Position = UDim2.fromOffset(0, y); fCard.BackgroundColor3 = COLORS.Card; fCard.Parent = page; corner(fCard, 6)
			label(fCard, `● {fName}`, UDim2.new(1, -12, 1, 0), UDim2.fromOffset(10, 0), 11, COLORS.Mint, true)
			y += 34
		end
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 20)
end

local function renderLoadoutTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local y = 0
	local eqSkin = profile.EquippedSkins[selectedWeaponId] or "Default"
	makeWeaponViewport(page, UDim2.fromOffset(310, 148), UDim2.fromOffset(0, y), selectedWeaponId, eqSkin, profile.EquippedCharm)

	local selDef = WeaponDefinitions.GetWeapon(selectedWeaponId)
	if selDef then
		local sb = Instance.new("Frame"); sb.Size = UDim2.new(1, -334, 0, 148); sb.Position = UDim2.fromOffset(322, y); sb.BackgroundColor3 = COLORS.Card; sb.Parent = page; corner(sb, 10)
		label(sb, selDef.DisplayName, UDim2.new(1, -24, 0, 24), UDim2.fromOffset(12, 8), 18, selDef.AccentColor, true)
		label(sb, `{selDef.Category} • {selDef.FireMode} • Finish: {WeaponDefinitions.GetSkin(eqSkin).DisplayName}`, UDim2.new(1, -24, 0, 18), UDim2.fromOffset(12, 32), 11, COLORS.Muted, false)
		makeStatBar(sb, "DAMAGE", selDef.Damage * math.max(1, selDef.PelletCount * 0.55), 90, 58, COLORS.Coral)
		makeStatBar(sb, "FIRE RATE", selDef.FireRateRPM, 950, 82, COLORS.Gold)
		makeStatBar(sb, "RANGE", selDef.Range, 980, 106, COLORS.Cyan)
		label(sb, `Inspect weapon in-match with [F]  •  Style: {selDef.CrosshairStyle}`, UDim2.new(1, -24, 0, 16), UDim2.fromOffset(12, 126), 10, COLORS.Mint, false)
	end
	y += 160

	label(page, "ACTIVE 3-SLOT LOADOUT", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	for slot = 1, 3 do
		local wId = profile.Loadout[slot] or WeaponDefinitions.DefaultLoadout[slot]
		local d = WeaponDefinitions.GetWeapon(wId)
		local slotName = if slot == 1 then "PRIMARY" elseif slot == 2 then "SECONDARY" else "MELEE"
		local btn = button(page, `{slotName}\n{if d then d.DisplayName else wId}`, UDim2.new(0.32, 0, 0, 48), UDim2.new((slot - 1) * 0.333, 0, 0, y), if selectedWeaponId == wId then COLORS.Cyan else COLORS.Card, function()
			selectedWeaponId = wId; renderLoadoutTab(page)
		end)
		btn.TextColor3 = if selectedWeaponId == wId then COLORS.BG else COLORS.Text
	end
	y += 58

	-- Weapon Charms & Kill Effects selectors
	label(page, "WEAPON CHARM (COSMETIC)", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	for i, cId in CosmeticsConfig.CharmOrder do
		local ch = CosmeticsConfig.GetCharm(cId)
		local owned = profile.OwnedCharms[cId] == true
		local eq = profile.EquippedCharm == cId
		local btn = button(page, `{ch.DisplayName}\n{if eq then "EQUIPPED" elseif owned then "OWNED" else `{ch.CoinCost} C`}`, UDim2.new(0.19, 0, 0, 42), UDim2.new((i - 1) * 0.198, 0, 0, y), if eq then COLORS.Mint elseif owned then COLORS.CardAlt else COLORS.Card, function()
			if owned then remoteMap.LoadoutAction:FireServer("EquipCharm", { CharmId = cId })
			else remoteMap.LoadoutAction:FireServer("BuyCharm", { CharmId = cId }) end
		end)
		btn.TextSize = 10; btn.TextColor3 = if eq then COLORS.BG else COLORS.Text
	end
	y += 52

	label(page, "KILL EFFECT (COSMETIC)", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	for i, kId in CosmeticsConfig.KillEffectOrder do
		local fx = CosmeticsConfig.GetKillEffect(kId)
		local owned = profile.OwnedKillEffects[kId] == true
		local eq = profile.EquippedKillEffect == kId
		local btn = button(page, `{fx.DisplayName}\n{if eq then "EQUIPPED" elseif owned then "OWNED" else `{fx.CoinCost} C`}`, UDim2.new(0.19, 0, 0, 42), UDim2.new((i - 1) * 0.198, 0, 0, y), if eq then COLORS.Gold elseif owned then COLORS.CardAlt else COLORS.Card, function()
			if owned then remoteMap.LoadoutAction:FireServer("EquipKillEffect", { KillEffectId = kId })
			else remoteMap.LoadoutAction:FireServer("BuyKillEffect", { KillEffectId = kId }) end
		end)
		btn.TextSize = 10; btn.TextColor3 = if eq then COLORS.BG else COLORS.Text
	end
	y += 54

	-- Crosshair Customizer
	label(page, "CROSSHAIR CUSTOMIZER", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	local ch = profile.Crosshair
	local preview = Instance.new("Frame"); preview.Size = UDim2.fromOffset(88, 66); preview.Position = UDim2.fromOffset(0, y); preview.BackgroundColor3 = Color3.fromRGB(12, 16, 24); preview.Parent = page; corner(preview, 8)
	local pCol = WeaponDefinitions.CrosshairColors[ch.ColorIndex] or COLORS.Cyan
	local pOff = math.min(20, ch.Gap + ch.Length * 0.5)
	for _, spec in {
		{ UDim2.fromOffset(ch.Thickness, ch.Length), UDim2.new(0.5, 0, 0.5, -pOff) },
		{ UDim2.fromOffset(ch.Thickness, ch.Length), UDim2.new(0.5, 0, 0.5, pOff) },
		{ UDim2.fromOffset(ch.Length, ch.Thickness), UDim2.new(0.5, -pOff, 0.5, 0) },
		{ UDim2.fromOffset(ch.Length, ch.Thickness), UDim2.new(0.5, pOff, 0.5, 0) },
	} do
		local b = Instance.new("Frame"); b.Size = spec[1]; b.Position = spec[2]; b.AnchorPoint = Vector2.new(0.5, 0.5); b.BackgroundColor3 = pCol; b.BorderSizePixel = 0; b.Parent = preview
	end
	if ch.ShowDot then
		local dot = Instance.new("Frame"); dot.Size = UDim2.fromOffset(math.max(2, ch.Thickness), math.max(2, ch.Thickness)); dot.Position = UDim2.fromScale(0.5, 0.5); dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.BackgroundColor3 = pCol; dot.BorderSizePixel = 0; dot.Parent = preview
	end
	for idx, col in WeaponDefinitions.CrosshairColors do
		local cb = button(page, "", UDim2.fromOffset(32, 28), UDim2.fromOffset(102 + (idx - 1) * 38, y), col, function()
			remoteMap.LoadoutAction:FireServer("SaveCrosshair", { ColorIndex = idx })
		end)
		if ch.ColorIndex == idx then local s = Instance.new("UIStroke", cb); s.Thickness = 2; s.Color = Color3.new(1, 1, 1) end
	end
	button(page, `DOT: {if ch.ShowDot then "ON" else "OFF"}`, UDim2.fromOffset(82, 28), UDim2.fromOffset(340, y), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveCrosshair", { ShowDot = not ch.ShowDot }) end)
	button(page, `DYN: {if ch.Dynamic then "ON" else "OFF"}`, UDim2.fromOffset(82, 28), UDim2.fromOffset(428, y), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveCrosshair", { Dynamic = not ch.Dynamic }) end)
	button(page, `GAP - ({ch.Gap})`, UDim2.fromOffset(84, 28), UDim2.fromOffset(102, y + 36), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveCrosshair", { Gap = ch.Gap - 1 }) end)
	button(page, "GAP +", UDim2.fromOffset(62, 28), UDim2.fromOffset(192, y + 36), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveCrosshair", { Gap = ch.Gap + 1 }) end)
	button(page, `LEN - ({ch.Length})`, UDim2.fromOffset(84, 28), UDim2.fromOffset(266, y + 36), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveCrosshair", { Length = ch.Length - 1 }) end)
	button(page, "LEN +", UDim2.fromOffset(62, 28), UDim2.fromOffset(356, y + 36), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveCrosshair", { Length = ch.Length + 1 }) end)
	page.CanvasSize = UDim2.fromOffset(0, y + 86)
end

local function renderWeaponsTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local y = 0
	label(page, "ARMORY — ALL 8 WEAPONS", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 22
	for i, wId in WeaponDefinitions.WeaponOrder do
		local def = WeaponDefinitions.GetWeapon(wId)
		if def then
			local eq = profile.Loadout[def.Slot] == wId
			local dps = math.round(def.Damage * math.max(1, def.PelletCount) * (def.FireRateRPM / 60))
			local card = Instance.new("Frame"); card.Size = UDim2.new(0.485, 0, 0, 96); card.Position = UDim2.new(((i - 1) % 2) * 0.50, 0, 0, y + math.floor((i - 1) / 2) * 104); card.BackgroundColor3 = COLORS.Card; card.Parent = page; corner(card, 10)
			local stripe = Instance.new("Frame"); stripe.Size = UDim2.new(0, 4, 1, 0); stripe.BackgroundColor3 = def.AccentColor; stripe.BorderSizePixel = 0; stripe.Parent = card
			label(card, def.DisplayName, UDim2.fromOffset(200, 22), UDim2.fromOffset(12, 8), 15, COLORS.Text, true)
			label(card, `{def.Category} • {def.FireMode} • {def.CrosshairStyle}`, UDim2.fromOffset(200, 16), UDim2.fromOffset(12, 30), 10, COLORS.Muted, false)
			label(card, `DMG {def.Damage}{if def.PelletCount > 1 then `x{def.PelletCount}` else ""}  |  HS {def.HeadshotMultiplier}x  |  {def.FireRateRPM} RPM\nMAG {if def.MagazineSize > 0 then `{def.MagazineSize}/{def.MaxReserve}` else "∞"}  |  EST. DPS {dps}`, UDim2.new(1, -24, 0, 32), UDim2.fromOffset(12, 50), 10, COLORS.Cyan, false)
			button(card, if eq then "EQUIPPED" else "EQUIP", UDim2.fromOffset(82, 26), UDim2.new(1, -92, 0, 10), if eq then COLORS.Mint else COLORS.Cyan, function()
				selectedWeaponId = wId
				remoteMap.LoadoutAction:FireServer("EquipWeapon", { Slot = def.Slot, WeaponId = wId })
			end).TextColor3 = COLORS.BG
		end
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 430)
end

local function renderSkinsTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local y = 0
	makeWeaponViewport(page, UDim2.new(1, -12, 0, 168), UDim2.fromOffset(0, y), selectedWeaponId, selectedSkinPreview, profile.EquippedCharm)
	y += 178
	label(page, `PREVIEWING: {(if WeaponDefinitions.GetWeapon(selectedWeaponId) then (WeaponDefinitions.GetWeapon(selectedWeaponId) :: any).DisplayName else selectedWeaponId)}  ×  {WeaponDefinitions.GetSkin(selectedSkinPreview).DisplayName}`, UDim2.new(1, -12, 0, 20), UDim2.fromOffset(2, y), 12, COLORS.Gold, true); y += 24
	for i, sId in WeaponDefinitions.SkinOrder do
		local skin = WeaponDefinitions.GetSkin(sId)
		local owned = profile.OwnedSkins[sId] == true
		local eq = (profile.EquippedSkins[selectedWeaponId] or "Default") == sId
		local card = Instance.new("Frame"); card.Size = UDim2.new(0.485, 0, 0, 56); card.Position = UDim2.new(((i - 1) % 2) * 0.50, 0, 0, y + math.floor((i - 1) / 2) * 64); card.BackgroundColor3 = COLORS.Card; card.Parent = page; corner(card, 8)
		local sw = Instance.new("Frame"); sw.Size = UDim2.fromOffset(10, 38); sw.Position = UDim2.fromOffset(10, 9); sw.BackgroundColor3 = skin.AccentColor; sw.Parent = card; corner(sw, 4)
		button(card, `{skin.DisplayName}\n[{skin.Rarity}]{if skin.Animated then " • ANIM" else ""}`, UDim2.new(0.55, 0, 1, -8), UDim2.fromOffset(26, 4), Color3.fromRGB(24, 31, 46), function()
			selectedSkinPreview = sId; renderSkinsTab(page)
		end).TextSize = 11
		button(card, if eq then "ON" elseif owned then "EQUIP" else `{skin.CoinCost} C`, UDim2.fromOffset(82, 30), UDim2.new(1, -92, 0.5, -15), if eq then COLORS.Mint elseif owned then COLORS.Cyan else COLORS.Gold, function()
			selectedSkinPreview = sId
			if owned then remoteMap.LoadoutAction:FireServer("EquipSkin", { WeaponId = selectedWeaponId, SkinId = sId })
			else remoteMap.LoadoutAction:FireServer("BuySkin", { SkinId = sId }) end
		end).TextColor3 = COLORS.BG
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 280)
end

local function renderBattlePassTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local y = 0
	local top = Instance.new("Frame"); top.Size = UDim2.new(1, -12, 0, 68); top.BackgroundColor3 = COLORS.Card; top.Parent = page; corner(top, 10)
	label(top, BattlePassConfig.SeasonName, UDim2.fromOffset(300, 24), UDim2.fromOffset(14, 8), 18, COLORS.Gold, true)
	label(top, `BP XP: {profile.BattlePassXP} / 3300  •  Premium: {if profile.BattlePassOwned then "ACTIVE" else "LOCKED"}`, UDim2.fromOffset(360, 20), UDim2.fromOffset(14, 36), 12, COLORS.Cyan, true)
	if not profile.BattlePassOwned then
		button(top, `UNLOCK ({BattlePassConfig.UnlockCoinsCost} C)`, UDim2.fromOffset(152, 36), UDim2.new(1, -166, 0.5, -18), COLORS.Gold, function()
			remoteMap.LoadoutAction:FireServer("BuyBattlePassCoins", {})
		end).TextColor3 = COLORS.BG
	end
	y += 78

	for _, t in BattlePassConfig.Tiers do
		local unlocked = profile.BattlePassXP >= t.XPRequired
		local freeClaimed = profile.BattlePassClaimedFree[t.Tier] == true
		local premClaimed = profile.BattlePassClaimedPrem[t.Tier] == true
		local row = Instance.new("Frame"); row.Size = UDim2.new(1, -12, 0, 50); row.Position = UDim2.fromOffset(0, y); row.BackgroundColor3 = COLORS.Card; row.Parent = page; corner(row, 8)
		label(row, `TIER {t.Tier}\n{t.XPRequired} XP`, UDim2.fromOffset(78, 40), UDim2.fromOffset(10, 5), 11, if unlocked then COLORS.Cyan else COLORS.Muted, true, Enum.TextXAlignment.Center)
		button(row, `FREE: {t.FreeLabel}\n{if freeClaimed then "CLAIMED" elseif unlocked then "CLICK TO CLAIM" else "LOCKED"}`, UDim2.new(0.41, 0, 0, 38), UDim2.fromOffset(96, 6), if freeClaimed then COLORS.CardAlt elseif unlocked then COLORS.Mint else COLORS.Sidebar, function()
			if unlocked and not freeClaimed then remoteMap.LoadoutAction:FireServer("ClaimBattlePassTier", { Tier = t.Tier, Premium = false }) end
		end).TextColor3 = if unlocked and not freeClaimed then COLORS.BG else COLORS.Text
		button(row, `PREM: {t.PremLabel}\n{if premClaimed then "CLAIMED" elseif unlocked and profile.BattlePassOwned then "CLAIM" elseif unlocked then "NEED PASS" else "LOCKED"}`, UDim2.new(0.41, 0, 0, 38), UDim2.new(0.57, 0, 0, 6), if premClaimed then COLORS.CardAlt elseif unlocked and profile.BattlePassOwned then COLORS.Gold else COLORS.Sidebar, function()
			if unlocked and profile.BattlePassOwned and not premClaimed then remoteMap.LoadoutAction:FireServer("ClaimBattlePassTier", { Tier = t.Tier, Premium = true }) end
		end).TextColor3 = if unlocked and profile.BattlePassOwned and not premClaimed then COLORS.BG else COLORS.Text
		y += 56
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 16)
end

local function renderShopTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local y = 0
	label(page, `STRIKE COINS: {profile.Coins}  •  COSMETICS ONLY (ZERO PAY-TO-WIN)`, UDim2.fromOffset(520, 22), UDim2.fromOffset(2, y), 13, COLORS.Gold, true); y += 28
	for i, sId in WeaponDefinitions.SkinOrder do
		if sId ~= "Default" then
			local skin = WeaponDefinitions.GetSkin(sId)
			local owned = profile.OwnedSkins[sId] == true
			local card = Instance.new("Frame"); card.Size = UDim2.new(0.485, 0, 0, 56); card.Position = UDim2.new(((i - 2) % 2) * 0.50, 0, 0, y + math.floor((i - 2) / 2) * 64); card.BackgroundColor3 = COLORS.Card; card.Parent = page; corner(card, 9)
			local sw = Instance.new("Frame"); sw.Size = UDim2.fromOffset(8, 38); sw.Position = UDim2.fromOffset(10, 9); sw.BackgroundColor3 = skin.AccentColor; sw.Parent = card; corner(sw, 4)
			label(card, `{skin.DisplayName}\n{skin.Rarity} Finish`, UDim2.fromOffset(160, 38), UDim2.fromOffset(26, 9), 11, COLORS.Text, true)
			button(card, if owned then "OWNED" else `{skin.CoinCost} C`, UDim2.fromOffset(86, 30), UDim2.new(1, -96, 0.5, -15), if owned then COLORS.CardAlt else COLORS.Gold, function()
				if not owned then remoteMap.LoadoutAction:FireServer("BuySkin", { SkinId = sId }) end
			end).TextColor3 = if owned then COLORS.Muted else COLORS.BG
		end
	end
	y += 206
	label(page, "ROBUX BUNDLES & COIN PACKS (PASTE IDS IN ShopConfig.luau)", UDim2.fromOffset(520, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 22
	for _, pass in ShopConfig.GamePasses do
		local card = Instance.new("Frame"); card.Size = UDim2.new(1, -12, 0, 52); card.Position = UDim2.fromOffset(0, y); card.BackgroundColor3 = COLORS.Card; card.Parent = page; corner(card, 9)
		label(card, `{pass.DisplayName}\n{pass.Description}`, UDim2.new(0.7, 0, 1, -8), UDim2.fromOffset(12, 4), 11, COLORS.Cyan, true)
		local configured = pass.GamePassId > 0
		button(card, if configured then pass.RobuxDisplay else "NEEDS ID", UDim2.fromOffset(100, 30), UDim2.new(1, -112, 0.5, -15), if configured then COLORS.Cyan else COLORS.CardAlt, function()
			if configured then MarketplaceService:PromptGamePassPurchase(localPlayer, pass.GamePassId)
			else showToast("SETUP REQUIRED", "Paste GamePass ID into ShopConfig.luau.", "info") end
		end).TextColor3 = if configured then COLORS.BG else COLORS.Muted
		y += 58
	end
	for i, pack in ShopConfig.CoinPacks do
		local configured = pack.DevProductId > 0
		button(page, `{pack.DisplayName}\n{if configured then pack.RobuxDisplay else "NEEDS ID"}`, UDim2.new(0.32, 0, 0, 44), UDim2.new((i - 1) * 0.333, 0, 0, y), if configured then COLORS.Gold else COLORS.Card, function()
			if configured then MarketplaceService:PromptProductPurchase(localPlayer, pack.DevProductId)
			else showToast("SETUP REQUIRED", "Paste DevProduct ID into ShopConfig.luau.", "info") end
		end).TextColor3 = if configured then COLORS.BG else COLORS.Muted
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 66)
end

local function renderMissionsTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local y = 0
	label(page, "DAILY & WEEKLY MISSIONS", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 22
	for _, m in profile.Missions do
		local card = Instance.new("Frame"); card.Size = UDim2.new(1, -12, 0, 52); card.Position = UDim2.fromOffset(0, y); card.BackgroundColor3 = COLORS.Card; card.Parent = page; corner(card, 8)
		label(card, `[{string.upper(m.Period)}]  {m.Title}`, UDim2.new(0.66, 0, 0, 20), UDim2.fromOffset(14, 7), 12, if m.Claimed then COLORS.Mint else COLORS.Text, true)
		label(card, `+{m.RewardCoins} C • +{m.RewardXP} XP • +150 BP XP`, UDim2.new(0.64, 0, 0, 16), UDim2.fromOffset(14, 28), 10, COLORS.Muted, false)
		label(card, if m.Claimed then "DONE" else `{m.Progress}/{m.Target}`, UDim2.fromOffset(92, 24), UDim2.new(1, -104, 0.5, -12), 14, if m.Claimed then COLORS.Mint else COLORS.Cyan, true, Enum.TextXAlignment.Right)
		y += 58
	end
	y += 10
	label(page, "ACHIEVEMENTS", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 22
	for _, ach in MissionConfig.Achievements do
		local done = profile.Achievements[ach.Id] == true
		local card = Instance.new("Frame"); card.Size = UDim2.new(1, -12, 0, 42); card.Position = UDim2.fromOffset(0, y); card.BackgroundColor3 = COLORS.Card; card.Parent = page; corner(card, 8)
		label(card, `{ach.Title} — {ach.Desc}`, UDim2.new(0.75, 0, 1, 0), UDim2.fromOffset(14, 0), 12, if done then COLORS.Gold else COLORS.Text, true)
		label(card, if done then "UNLOCKED" else `+{ach.RewardCoins} C`, UDim2.fromOffset(100, 20), UDim2.new(1, -114, 0.5, -10), 11, if done then COLORS.Gold else COLORS.Muted, true, Enum.TextXAlignment.Right)
		y += 48
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 16)
end

local function renderLeaderboardTab(page: ScrollingFrame)
	clearPage(page)
	label(page, `Loading {MatchDefinitions.SeasonName} leaderboards...`, UDim2.fromOffset(340, 24), UDim2.fromOffset(6, 10), 12, COLORS.Muted, false)
	task.spawn(function()
		local ok, data = pcall(function() return remoteMap.GetLeaderboards:InvokeServer() end)
		if not ok or not data or activeTab ~= "LEADERBOARD" then return end
		clearPage(page)
		local y = 0
		for _, section in {
			{ Title = "SEASONAL RANKED RATING", Rows = data.Rating },
			{ Title = "TOP ELIMINATIONS", Rows = data.Kills },
			{ Title = "TOP WINS", Rows = data.Wins },
		} do
			label(page, section.Title, UDim2.fromOffset(300, 20), UDim2.fromOffset(2, y), 12, COLORS.Cyan, true); y += 22
			for idx, r in section.Rows do
				if idx <= 10 then
					local row = Instance.new("Frame"); row.Size = UDim2.new(1, -12, 0, 30); row.Position = UDim2.fromOffset(0, y); row.BackgroundColor3 = COLORS.Card; row.Parent = page; corner(row, 6)
					label(row, `#{idx}  {r.Name} ({r.RankId})`, UDim2.new(0.7, 0, 1, 0), UDim2.fromOffset(12, 0), 12, COLORS.Text, true)
					label(row, tostring(r.Value), UDim2.fromOffset(90, 20), UDim2.new(1, -102, 0.5, -10), 13, COLORS.Gold, true, Enum.TextXAlignment.Right)
					y += 34
				end
			end
			y += 10
		end
		page.CanvasSize = UDim2.fromOffset(0, y + 10)
	end)
end

local function renderProfileTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local st = profile.Stats
	local kd = string.format("%.2f", st.Kills / math.max(1, st.Deaths))
	local _, rankColor = MatchDefinitions.GetRankForRating(profile.Rating)
	local y = 0

	local top = Instance.new("Frame"); top.Size = UDim2.new(1, -12, 0, 96); top.BackgroundColor3 = COLORS.Card; top.Parent = page; corner(top, 10)
	-- Avatar headshot badge
	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.fromOffset(72, 72); thumb.Position = UDim2.fromOffset(12, 12); thumb.BackgroundColor3 = COLORS.Sidebar; thumb.Parent = top; corner(thumb, 10)
	task.spawn(function()
		local ok, url = pcall(function() return Players:GetUserThumbnailAsync(localPlayer.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size150x150) end)
		if ok and thumb.Parent then thumb.Image = url end
	end)
	label(top, `{localPlayer.Name}  •  LVL {profile.Level}`, UDim2.fromOffset(360, 28), UDim2.fromOffset(98, 12), 20, COLORS.Text, true)
	label(top, `RANK: {profile.RankId} ({profile.Rating} ELO)  •  {MatchDefinitions.SeasonId}`, UDim2.fromOffset(340, 20), UDim2.fromOffset(98, 42), 13, rankColor, true)
	label(top, `XP: {profile.XP}/{200 + (profile.Level - 1) * 120}  •  BP XP: {profile.BattlePassXP}`, UDim2.fromOffset(320, 18), UDim2.fromOffset(98, 66), 11, COLORS.Cyan, true)
	y += 108

	for i, item in {
		{ "KILLS", tostring(st.Kills) }, { "DEATHS", tostring(st.Deaths) }, { "K/D", kd }, { "HEADSHOTS", tostring(st.Headshots) },
		{ "WINS", tostring(st.Wins) }, { "LOSSES", tostring(st.Losses) }, { "1V1 WINS", tostring(st.DuelWins) }, { "PLAYTIME", `{math.floor(st.PlaytimeSec / 60)}m` },
	} do
		local c = (i - 1) % 4; local r = math.floor((i - 1) / 4)
		local box = Instance.new("Frame"); box.Size = UDim2.new(0.238, 0, 0, 52); box.Position = UDim2.new(c * 0.248, 0, 0, y + r * 58); box.BackgroundColor3 = COLORS.Card; box.Parent = page; corner(box, 8)
		label(box, item[1], UDim2.new(1, 0, 0, 16), UDim2.fromOffset(10, 6), 10, COLORS.Muted, true)
		label(box, item[2], UDim2.new(1, 0, 0, 24), UDim2.fromOffset(10, 22), 18, COLORS.Text, true)
	end
	y += 126

	label(page, "WEAPON STATS", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	for i, wId in WeaponDefinitions.WeaponOrder do
		local def = WeaponDefinitions.GetWeapon(wId)
		if def then
			local c = (i - 1) % 4; local r = math.floor((i - 1) / 4)
			local wb = Instance.new("Frame"); wb.Size = UDim2.new(0.238, 0, 0, 34); wb.Position = UDim2.new(c * 0.248, 0, 0, y + r * 40); wb.BackgroundColor3 = COLORS.Card; wb.Parent = page; corner(wb, 6)
			label(wb, def.DisplayName, UDim2.new(0.7, 0, 1, 0), UDim2.fromOffset(8, 0), 10, COLORS.Text, true)
			label(wb, tostring(st.WeaponKills[wId] or 0), UDim2.new(0.26, 0, 1, 0), UDim2.fromScale(0.7, 0), 12, COLORS.Cyan, true, Enum.TextXAlignment.Right)
		end
	end
	y += 90

	label(page, "MATCH HISTORY", UDim2.fromOffset(300, 18), UDim2.fromOffset(2, y), 11, COLORS.Muted, true); y += 20
	if #profile.MatchHistory == 0 then
		label(page, "No completed matches yet. Jump into a 1v1 or 2v2!", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(4, y), 11, COLORS.Muted, false)
	else
		for _, h in profile.MatchHistory do
			local row = Instance.new("Frame"); row.Size = UDim2.new(1, -12, 0, 32); row.Position = UDim2.fromOffset(0, y); row.BackgroundColor3 = COLORS.Card; row.Parent = page; corner(row, 6)
			local col = if h.Result == "WIN" then COLORS.Mint elseif h.Result == "LOSS" then COLORS.Coral else COLORS.Gold
			local dStr = if h.Ranked then (if h.RatingDelta >= 0 then `+{h.RatingDelta}` else tostring(h.RatingDelta)) else "CASUAL"
			label(row, `{h.Result} • {h.ModeId} ({h.MapId})`, UDim2.new(0.55, 0, 1, 0), UDim2.fromOffset(12, 0), 11, col, true)
			label(row, `{h.Kills}/{h.Deaths} HS:{h.Headshots} [{dStr}]`, UDim2.new(0.42, 0, 1, 0), UDim2.fromScale(0.56, 0), 11, COLORS.Text, true, Enum.TextXAlignment.Right)
			y += 36
		end
	end
	page.CanvasSize = UDim2.fromOffset(0, y + 20)
end

local function renderSettingsTab(page: ScrollingFrame)
	clearPage(page)
	if not profile then return end
	local s = profile.Settings
	local y = 0
	local function stepRow(title: string, valueText: string, onDec: () -> (), onInc: () -> ())
		local row = Instance.new("Frame"); row.Size = UDim2.new(1, -12, 0, 44); row.Position = UDim2.fromOffset(0, y); row.BackgroundColor3 = COLORS.Card; row.Parent = page; corner(row, 8)
		label(row, title, UDim2.new(0.5, 0, 1, 0), UDim2.fromOffset(14, 0), 12, COLORS.Text, true)
		button(row, "-", UDim2.fromOffset(40, 28), UDim2.new(1, -168, 0.5, -14), COLORS.CardAlt, onDec)
		label(row, valueText, UDim2.fromOffset(70, 28), UDim2.new(1, -124, 0.5, -14), 12, COLORS.Cyan, true, Enum.TextXAlignment.Center)
		button(row, "+", UDim2.fromOffset(40, 28), UDim2.new(1, -52, 0.5, -14), COLORS.CardAlt, onInc)
		y += 50
	end
	stepRow("Mouse / Touch Sensitivity", string.format("%.2f", s.Sensitivity),
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { Sensitivity = s.Sensitivity - 0.03 }) end,
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { Sensitivity = s.Sensitivity + 0.03 }) end)
	stepRow("ADS Sensitivity Multiplier", string.format("%.2f", s.ADSSensitivityMult),
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { ADSSensitivityMult = s.ADSSensitivityMult - 0.05 }) end,
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { ADSSensitivityMult = s.ADSSensitivityMult + 0.05 }) end)
	stepRow("Base FOV", tostring(s.BaseFOV),
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { BaseFOV = s.BaseFOV - 5 }) end,
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { BaseFOV = s.BaseFOV + 5 }) end)
	stepRow("Mobile Button Scale", string.format("%.0f%%", s.MobileScale * 100),
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { MobileScale = s.MobileScale - 0.05 }) end,
		function() remoteMap.LoadoutAction:FireServer("SaveSettings", { MobileScale = s.MobileScale + 0.05 }) end)

	button(page, `MOBILE HUD: {if s.ForceMobileControls then "ON" else "AUTO"}`, UDim2.fromOffset(205, 38), UDim2.fromOffset(0, y), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveSettings", { ForceMobileControls = not s.ForceMobileControls }) end)
	button(page, `DRAG BUTTONS: {if editMobileOn then "ON" else "OFF"}`, UDim2.fromOffset(185, 38), UDim2.fromOffset(215, y), if editMobileOn then COLORS.Gold else COLORS.CardAlt, function()
		editMobileOn = not editMobileOn; MobileController.SetEditMode(editMobileOn); renderSettingsTab(page)
	end).TextColor3 = if editMobileOn then COLORS.BG else COLORS.Text
	button(page, "RESET LAYOUT", UDim2.fromOffset(150, 38), UDim2.fromOffset(410, y), COLORS.CardAlt, function()
		MobileController.ResetLayout(); showToast("MOBILE HUD", "Touch layout reset & saved.", "info")
	end)
	y += 48
	button(page, `GRAPHICS: {if s.GraphicsBoost then "HIGH (REALISTIC)" else "PERF"}`, UDim2.fromOffset(205, 38), UDim2.fromOffset(0, y), if s.GraphicsBoost then COLORS.Cyan else COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveSettings", { GraphicsBoost = not s.GraphicsBoost }) end).TextColor3 = if s.GraphicsBoost then COLORS.BG else COLORS.Text
	button(page, `HITMARKERS: {if s.HitmarkersEnabled then "ON" else "OFF"}`, UDim2.fromOffset(185, 38), UDim2.fromOffset(215, y), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveSettings", { HitmarkersEnabled = not s.HitmarkersEnabled }) end)
	button(page, `SFX: {if s.MuteSounds then "MUTED" else "ON"}`, UDim2.fromOffset(150, 38), UDim2.fromOffset(410, y), COLORS.CardAlt, function() remoteMap.LoadoutAction:FireServer("SaveSettings", { MuteSounds = not s.MuteSounds }) end)
	page.CanvasSize = UDim2.fromOffset(0, y + 60)
end

rebuildActiveTab = function()
	local page = tabPages[activeTab]
	if not page then return end
	if activeTab == "PLAY" then renderPlayTab(page)
	elseif activeTab == "LOADOUT" then renderLoadoutTab(page)
	elseif activeTab == "WEAPONS" then renderWeaponsTab(page)
	elseif activeTab == "SKINS" then renderSkinsTab(page)
	elseif activeTab == "BATTLE PASS" then renderBattlePassTab(page)
	elseif activeTab == "SHOP" then renderShopTab(page)
	elseif activeTab == "MISSIONS" then renderMissionsTab(page)
	elseif activeTab == "LEADERBOARD" then renderLeaderboardTab(page)
	elseif activeTab == "PROFILE" then renderProfileTab(page)
	elseif activeTab == "SETTINGS" then renderSettingsTab(page) end
end

local function updateResultsScreen()
	if not (matchState and matchState.Result) then return end
	if lastResultsSessionId == matchState.MatchSessionId and resultsCountdownLbl and resultsCountdownLbl.Parent then
		resultsCountdownLbl.Text = `Returning to lobby in {matchState.Timer}s...`
		return
	end
	lastResultsSessionId = matchState.MatchSessionId
	for _, c in resultsPanel:GetChildren() do if c:IsA("GuiObject") then c:Destroy() end end
	local res = matchState.Result
	local myReward = res.RewardsByUserId[localPlayer.UserId]
	local title = if myReward then myReward.Outcome else "MATCH OVER"
	local titleCol = if title == "WIN" then COLORS.Mint elseif title == "LOSS" then COLORS.Coral else COLORS.Gold
	label(resultsPanel, title, UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 16), 34, titleCol, true, Enum.TextXAlignment.Center)
	label(resultsPanel, if res.IsFFA then `{res.WinnerName} • Top Kills: {res.TopKills}` else `{res.WinnerName} • Score {res.Scores[1] or 0} - {res.Scores[2] or 0}`, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 62), 14, COLORS.Muted, true, Enum.TextXAlignment.Center)
	if myReward then
		local rStr = if myReward.RatingDelta > 0 then `+{myReward.RatingDelta} ELO` elseif myReward.RatingDelta < 0 then `{myReward.RatingDelta} ELO` else "CASUAL"
		label(resultsPanel, `+{myReward.XP} XP • +{myReward.Coins} C • +{myReward.BPXP} BP XP • {rStr}`, UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 90), 14, COLORS.Gold, true, Enum.TextXAlignment.Center)
	end
	local y = 128
	for _, row in matchState.Rows do
		local line = Instance.new("Frame"); line.Size = UDim2.new(1, -48, 0, 32); line.Position = UDim2.fromOffset(24, y); line.BackgroundColor3 = COLORS.Card; line.Parent = resultsPanel; corner(line, 6)
		label(line, `{row.Name} ({row.RankId})`, UDim2.new(0.5, 0, 1, 0), UDim2.fromOffset(12, 0), 12, COLORS.Text, true)
		label(line, `K {row.Kills} / D {row.Deaths} / HS {row.Headshots}`, UDim2.new(0.45, 0, 1, 0), UDim2.fromScale(0.52, 0), 12, COLORS.Cyan, true, Enum.TextXAlignment.Right)
		y += 38
	end
	resultsCountdownLbl = label(resultsPanel, `Returning to lobby in {matchState.Timer}s...`, UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 1, -68), 12, COLORS.Muted, false, Enum.TextXAlignment.Center)
	button(resultsPanel, "RETURN TO LOBBY", UDim2.fromOffset(190, 36), UDim2.new(0.5, -95, 1, -44), COLORS.Cyan, function()
		lastResultsSessionId = -1; remoteMap.MatchAction:FireServer("LeaveMatch", {}); menuOpen = true; syncCombatMode()
	end).TextColor3 = COLORS.BG
end

local function buildUI()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "StrikezoneMenu"; screenGui.ResetOnSpawn = false; screenGui.IgnoreGuiInset = true; screenGui.DisplayOrder = 15
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
	uiScale = Instance.new("UIScale", screenGui)

	toastFrame = Instance.new("Frame")
	toastFrame.Size = UDim2.fromOffset(304, 240); toastFrame.Position = UDim2.fromOffset(18, 60); toastFrame.BackgroundTransparency = 1; toastFrame.Parent = screenGui
	Instance.new("UIListLayout", toastFrame).Padding = UDim.new(0, 6)

	mainPanel = Instance.new("Frame")
	mainPanel.Size = UDim2.fromOffset(920, 560); mainPanel.Position = UDim2.fromScale(0.5, 0.5); mainPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	mainPanel.BackgroundColor3 = COLORS.BG; mainPanel.BackgroundTransparency = 0.06; mainPanel.BorderSizePixel = 0; mainPanel.Parent = screenGui
	corner(mainPanel, 14)
	local grad = Instance.new("UIGradient", mainPanel); grad.Color = ColorSequence.new(Color3.fromRGB(16, 22, 36), Color3.fromRGB(8, 12, 20)); grad.Rotation = 135
	local stroke = Instance.new("UIStroke", mainPanel); stroke.Color = COLORS.Cyan; stroke.Transparency = 0.65; stroke.Thickness = 1.5

	-- Left Sidebar (10 crisp main menu items!)
	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.new(0, 152, 1, -16); sidebar.Position = UDim2.fromOffset(8, 8)
	sidebar.BackgroundColor3 = COLORS.Sidebar; sidebar.BorderSizePixel = 0; sidebar.Parent = mainPanel; corner(sidebar, 10)
	label(sidebar, "STRIKEZONE", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(10, 12), 18, COLORS.Text, true, Enum.TextXAlignment.Center)
	label(sidebar, MatchDefinitions.SeasonId .. " COMPETITIVE", UDim2.new(1, -16, 0, 14), UDim2.fromOffset(8, 40), 9, COLORS.Cyan, true, Enum.TextXAlignment.Center)

	local tabs = { "PLAY", "LOADOUT", "WEAPONS", "SKINS", "BATTLE PASS", "SHOP", "MISSIONS", "LEADERBOARD", "PROFILE", "SETTINGS" }
	for i, tabName in tabs do
		local b = button(sidebar, tabName, UDim2.new(1, -18, 0, 38), UDim2.fromOffset(9, 64 + (i - 1) * 43), COLORS.Sidebar, function() setTab(tabName) end)
		b.TextSize = 11; tabButtons[tabName] = b
		local pg = Instance.new("ScrollingFrame")
		pg.Size = UDim2.new(1, -184, 1, -68); pg.Position = UDim2.fromOffset(172, 54); pg.BackgroundTransparency = 1
		pg.BorderSizePixel = 0; pg.ScrollBarThickness = 5; pg.Visible = false; pg.Parent = mainPanel
		tabPages[tabName] = pg
	end

	-- Top Header Bar inside main content area
	headerStatsLbl = label(mainPanel, "LVL 1 • Silver (1000) • 400 C", UDim2.new(1, -320, 0, 24), UDim2.fromOffset(174, 16), 13, COLORS.Gold, true)
	resumeBtn = button(mainPanel, "RESUME", UDim2.fromOffset(108, 30), UDim2.new(1, -124, 0, 13), COLORS.Mint, function() menuOpen = false; syncCombatMode() end)
	resumeBtn.TextColor3 = COLORS.BG; resumeBtn.Visible = false

	resultsPanel = Instance.new("Frame")
	resultsPanel.Size = UDim2.fromOffset(580, 386); resultsPanel.Position = UDim2.fromScale(0.5, 0.5); resultsPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	resultsPanel.BackgroundColor3 = COLORS.BG; resultsPanel.BackgroundTransparency = 0.05; resultsPanel.Visible = false; resultsPanel.Parent = screenGui
	corner(resultsPanel, 14); Instance.new("UIStroke", resultsPanel).Color = COLORS.Cyan

	updateResponsiveScale()
	if Workspace.CurrentCamera then Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale) end

	-- Spin 3D weapon preview models smoothly
	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		if not mainPanel.Visible or #previewSpinModels == 0 then return end
		for i = #previewSpinModels, 1, -1 do if not previewSpinModels[i].Model.Parent then table.remove(previewSpinModels, i) end end
		t += dt
		for _, entry in previewSpinModels do
			if entry.Model.Parent then
				local rotCF = entry.BaseCF * CFrame.Angles(0, t * entry.Speed, 0)
				for _, d in entry.Model:GetDescendants() do
					if d:IsA("BasePart") then
						local off = d:GetAttribute("LocalOffset")
						d.CFrame = rotCF * (if typeof(off) == "CFrame" then off else CFrame.new())
					end
				end
			end
		end
	end)
end

function MenuController.Start(remotes: Remotes.RemoteMap)
	remoteMap = remotes
	buildUI(); setTab("PLAY")
	HUDController.SetOpenMenuCallback(function() menuOpen = true; syncCombatMode() end)
	MobileController.SetSaveLayoutCallback(function(layout)
		remoteMap.LoadoutAction:FireServer("SaveMobileLayout", { Layout = layout })
	end)

	remoteMap.ProfileSync.OnClientEvent:Connect(function(p)
		profile = p
		headerStatsLbl.Text = `LVL {p.Level}  •  {p.RankId} ({p.Rating})  •  {p.Coins} C  •  BP {p.BattlePassXP}`
		CameraController.SetSensitivity(p.Settings.Sensitivity, p.Settings.ADSSensitivityMult)
		CameraController.SetBaseFOV(p.Settings.BaseFOV)
		CameraController.SetGraphicsBoost(p.Settings.GraphicsBoost)
		MobileController.SetForceShow(p.Settings.ForceMobileControls)
		MobileController.SetButtonScale(p.Settings.MobileScale)
		MobileController.ApplySavedLayout(p.MobileLayout)
		SoundController.SetMuted(p.Settings.MuteSounds)
		HUDController.ApplyProfile(p)
		if mainPanel.Visible and activeTab ~= "PLAY" then rebuildActiveTab() end
	end)

	remoteMap.MatchStateSync.OnClientEvent:Connect(function(ms)
		local wasInMatch = matchState and matchState.InMatch
		matchState = ms; HUDController.UpdateMatchState(ms)
		if ms.SpawnYaw ~= nil then CameraController.SetYawPitch(ms.SpawnYaw, 0) end
		if ms.InMatch and (ms.Phase == "ROUND_START" or ms.Phase == "IN_PROGRESS") and (not wasInMatch or ms.MatchSessionId ~= lastMatchSessionSeen) then
			lastMatchSessionSeen = ms.MatchSessionId; menuOpen = false
		end
		if ms.Phase == "MATCH_END" then updateResultsScreen() else lastResultsSessionId = -1 end
		syncCombatMode()
		if mainPanel.Visible and activeTab == "PLAY" then
			if computePlayStructuralKey() ~= lastPlayStructuralKey then renderPlayTab(tabPages["PLAY"])
			elseif playStatusLbl and playStatusLbl.Parent then
				local cs = if ms.RoomCode ~= "" then `  [CODE: {ms.RoomCode}]` else ""
				playStatusLbl.Text = ms.RoomSummary .. cs
			end
		end
	end)

	remoteMap.PartySync.OnClientEvent:Connect(function(ps)
		partyState = ps
		if mainPanel.Visible and activeTab == "PLAY" then renderPlayTab(tabPages["PLAY"]) end
	end)
	remoteMap.Notification.OnClientEvent:Connect(function(title, msg, kind) showToast(tostring(title), tostring(msg), tostring(kind)) end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.M or input.KeyCode == Enum.KeyCode.ButtonStart then
			if matchState ~= nil and (matchState.InPractice or matchState.InMatch) then menuOpen = not menuOpen; syncCombatMode() end
		end
	end)
	syncCombatMode()
end

return MenuController
