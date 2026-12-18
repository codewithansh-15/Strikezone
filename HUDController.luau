--!strict
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local WeaponDefinitions = require(ReplicatedStorage.Shared.Config.WeaponDefinitions)
local MatchDefinitions = require(ReplicatedStorage.Shared.Config.MatchDefinitions)
local Types = require(ReplicatedStorage.Shared.Config.Types)
local CameraController = require(script.Parent.CameraController)
local WeaponController = require(script.Parent.WeaponController)

local HUDController = {}

local localPlayer = Players.LocalPlayer
local screenGui: ScreenGui
local hudRoot: Frame
local ammoLabel: TextLabel
local weaponLabel: TextLabel
local skinLabel: TextLabel
local reloadFill: Frame
local reloadBg: Frame
local healthFill: Frame
local healthLabel: TextLabel
local killFeedFrame: Frame
local hitmarkerFrame: Frame
local hitmarkerScale: UIScale
local bannerLabel: TextLabel
local killBannerLabel: TextLabel
local matchBar: Frame
local scoreALabel: TextLabel
local scoreBLabel: TextLabel
local timerLabel: TextLabel
local modeRoundLabel: TextLabel
local objBar: Frame
local objFill: Frame
local objLabel: TextLabel
local roomCodeBadge: TextLabel
local scoreboardFrame: Frame
local scoreboardList: Frame
local dmgFloatLabel: TextLabel
local scopeOverlay: Frame
local damageVignette: Frame
local damageDirPivot: Frame
local slotDockButtons: { TextButton } = {}
local teammateMarkers: { [Player]: BillboardGui } = {}

local crosshairRoot: Frame
local crosshairBars: { Frame } = {}
local shotgunRing: Frame
local crosshairDot: Frame
local crosshairCfg: Types.CrosshairConfig = { ColorIndex = 2, Gap = 7, Length = 8, Thickness = 2, Opacity = 0.92, ShowDot = true, Dynamic = true }
local hitmarkersEnabled = true
local hitToken = 0
local killToken = 0
local dmgToken = 0
local lastMatchState: Types.MatchStatePayload? = nil
local onOpenMenuClick: (() -> ())? = nil

function HUDController.SetOpenMenuCallback(cb: () -> ()) onOpenMenuClick = cb end
function HUDController.SetVisible(visible: boolean)
	if hudRoot then hudRoot.Visible = visible end
	if not visible then
		if scopeOverlay then scopeOverlay.Visible = false end
		if scoreboardFrame then scoreboardFrame.Visible = false end
	end
end

function HUDController.ApplyProfile(profile: Types.PlayerProfile)
	crosshairCfg = profile.Crosshair
	hitmarkersEnabled = profile.Settings.HitmarkersEnabled
	local col = WeaponDefinitions.CrosshairColors[crosshairCfg.ColorIndex] or Color3.fromRGB(0, 230, 255)
	for i, bar in crosshairBars do
		bar.BackgroundColor3 = col
		bar.BackgroundTransparency = 1 - crosshairCfg.Opacity
		bar.Size = if i <= 2 then UDim2.fromOffset(crosshairCfg.Thickness, crosshairCfg.Length) else UDim2.fromOffset(crosshairCfg.Length, crosshairCfg.Thickness)
	end
	crosshairDot.Visible = crosshairCfg.ShowDot
	crosshairDot.BackgroundColor3 = col
	crosshairDot.BackgroundTransparency = 1 - crosshairCfg.Opacity
	crosshairDot.Size = UDim2.fromOffset(math.max(2, crosshairCfg.Thickness), math.max(2, crosshairCfg.Thickness))
end

local function makeFrame(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, color: Color3, transp: number): Frame
	local f = Instance.new("Frame")
	f.Size = size; f.Position = pos; f.AnchorPoint = anchor
	f.BackgroundColor3 = color; f.BackgroundTransparency = transp; f.BorderSizePixel = 0; f.Parent = parent
	return f
end

local function makeText(parent: Instance, text: string, size: UDim2, pos: UDim2, anchor: Vector2, fontSize: number, color: Color3, align: Enum.TextXAlignment): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size; lbl.Position = pos; lbl.AnchorPoint = anchor
	lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.GothamBold; lbl.Text = text
	lbl.TextSize = fontSize; lbl.TextColor3 = color; lbl.TextXAlignment = align; lbl.Parent = parent
	return lbl
end

local function formatTime(sec: number): string
	local s = math.max(0, math.floor(sec))
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function rebuildScoreboard(state: Types.MatchStatePayload)
	for _, child in scoreboardList:GetChildren() do
		if child:IsA("Frame") then child:Destroy() end
	end
	for _, row in state.Rows do
		local tint = if row.Team == 1 then Color3.fromRGB(0, 195, 245) elseif row.Team == 2 then Color3.fromRGB(255, 82, 88) else Color3.fromRGB(165, 178, 198)
		local r = makeFrame(scoreboardList, UDim2.new(1, 0, 0, 30), UDim2.zero, Vector2.zero, Color3.fromRGB(20, 26, 38), 0.12)
		Instance.new("UICorner", r).CornerRadius = UDim.new(0, 6)
		makeFrame(r, UDim2.new(0, 4, 1, 0), UDim2.zero, Vector2.zero, tint, 0)
		makeText(r, `{row.Name} ({row.RankId})`, UDim2.new(0.45, 0, 1, 0), UDim2.fromOffset(12, 0), Vector2.zero, 13, Color3.fromRGB(240, 246, 255), Enum.TextXAlignment.Left)
		makeText(r, `{row.Kills}`, UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.48, 0), Vector2.zero, 13, Color3.fromRGB(240, 246, 255), Enum.TextXAlignment.Center)
		makeText(r, `{row.Deaths}`, UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.61, 0), Vector2.zero, 13, Color3.fromRGB(205, 215, 230), Enum.TextXAlignment.Center)
		makeText(r, `{row.Headshots}`, UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.74, 0), Vector2.zero, 13, Color3.fromRGB(255, 212, 80), Enum.TextXAlignment.Center)
		makeText(r, `{row.Score}`, UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.87, 0), Vector2.zero, 13, Color3.fromRGB(0, 220, 255), Enum.TextXAlignment.Center)
	end
end

local function refreshTeammateMarkers(state: Types.MatchStatePayload)
	for p, bb in teammateMarkers do
		if not p.Parent then
			if bb.Parent then bb:Destroy() end
			teammateMarkers[p] = nil
		end
	end
	if not state.InMatch or state.ModeId == "FreeForAll" or state.MyTeam == 0 then
		for _, bb in teammateMarkers do bb.Enabled = false end
		return
	end
	for _, row in state.Rows do
		if row.UserId ~= localPlayer.UserId then
			local p = Players:GetPlayerByUserId(row.UserId)
			if p and p.Character then
				local head = p.Character:FindFirstChild("Head")
				local isAlly = (row.Team == state.MyTeam)
				if isAlly and head and head:IsA("BasePart") then
					local bb = teammateMarkers[p]
					if not bb or not bb.Parent then
						bb = Instance.new("BillboardGui")
						bb.Size = UDim2.fromOffset(70, 20); bb.StudsOffset = Vector3.new(0, 2.2, 0); bb.AlwaysOnTop = true
						local lbl = Instance.new("TextLabel")
						lbl.Size = UDim2.fromScale(1, 1); lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.GothamBlack
						lbl.Text = `◆ {p.DisplayName}`; lbl.TextColor3 = Color3.fromRGB(0, 225, 255); lbl.TextStrokeTransparency = 0.3; lbl.TextSize = 11
						lbl.Parent = bb; bb.Parent = head; teammateMarkers[p] = bb
					end
					bb.Enabled = true
				elseif teammateMarkers[p] then
					teammateMarkers[p].Enabled = false
				end
			end
		end
	end
end

function HUDController.UpdateMatchState(state: Types.MatchStatePayload)
	lastMatchState = state
	if state.InPractice and not state.InMatch then
		matchBar.Visible = true; scoreALabel.Text = "--"; scoreBLabel.Text = "--"
		timerLabel.Text = "RANGE"; modeRoundLabel.Text = "PRACTICE RANGE"
	elseif state.InMatch then
		matchBar.Visible = true
		if state.ModeId == "FreeForAll" then
			scoreALabel.Text = tostring(if #state.Rows > 0 then state.Rows[1].Kills else 0)
			scoreBLabel.Text = "20"; modeRoundLabel.Text = "FREE FOR ALL • TOP / GOAL"
		else
			scoreALabel.Text = tostring(state.TeamScores[1] or 0)
			scoreBLabel.Text = tostring(state.TeamScores[2] or 0)
			local mDef = MatchDefinitions.Modes[state.ModeId]
			modeRoundLabel.Text = if mDef.RoundBased then `{string.upper(mDef.DisplayName)} • RD {state.Round}` else string.upper(mDef.DisplayName)
		end
		timerLabel.Text = formatTime(state.Timer)
	else
		matchBar.Visible = false
	end
	if objBar then
		local showObj = state.InMatch and MatchDefinitions.Modes[state.ModeId].HasObjective
		objBar.Visible = showObj
		if showObj then
			local norm = (state.ObjectiveProgress + 100) / 200
			objFill.Size = UDim2.fromScale(math.clamp(norm, 0.02, 1), 1)
			objFill.BackgroundColor3 = if state.ObjectiveOwner == 1 then Color3.fromRGB(0, 215, 255) elseif state.ObjectiveOwner == 2 then Color3.fromRGB(255, 82, 92) else Color3.fromRGB(205, 215, 230)
			objLabel.Text = if state.ObjectiveOwner == 1 then "ZONE: ALPHA" elseif state.ObjectiveOwner == 2 then "ZONE: BRAVO" else "ZONE: CONTESTED"
		end
	end
	if roomCodeBadge then
		roomCodeBadge.Visible = state.Private and state.RoomCode ~= "" and state.InMatch
		roomCodeBadge.Text = `ROOM: {state.RoomCode}`
	end
	bannerLabel.Text = state.BannerText
	bannerLabel.Visible = state.BannerText ~= ""
	if scoreboardFrame.Visible then rebuildScoreboard(state) end
	refreshTeammateMarkers(state)
end

local function buildHUD()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "StrikezoneHUD"; screenGui.ResetOnSpawn = false; screenGui.IgnoreGuiInset = true; screenGui.DisplayOrder = 5
	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

	hudRoot = makeFrame(screenGui, UDim2.fromScale(1, 1), UDim2.zero, Vector2.zero, Color3.new(), 1)
	hudRoot.Visible = false

	damageVignette = makeFrame(hudRoot, UDim2.fromScale(1, 1), UDim2.zero, Vector2.zero, Color3.fromRGB(220, 28, 38), 1)
	damageVignette.ZIndex = 0
	local vStroke = Instance.new("UIStroke")
	vStroke.Color = Color3.fromRGB(255, 36, 48); vStroke.Thickness = 26; vStroke.Transparency = 1; vStroke.Parent = damageVignette

	damageDirPivot = makeFrame(hudRoot, UDim2.fromOffset(110, 110), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(), 1)
	damageDirPivot.Visible = false
	local dirArc = makeFrame(damageDirPivot, UDim2.fromOffset(28, 5), UDim2.new(0.5, 0, 0, 0), Vector2.new(0.5, 0), Color3.fromRGB(255, 58, 68), 0.1)
	Instance.new("UICorner", dirArc).CornerRadius = UDim.new(1, 0)

	scopeOverlay = makeFrame(hudRoot, UDim2.fromScale(1, 1), UDim2.zero, Vector2.zero, Color3.new(), 1)
	scopeOverlay.Visible = false; scopeOverlay.ZIndex = 2
	makeFrame(scopeOverlay, UDim2.new(1, 0, 0.002, 1), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(0, 0, 0), 0.1)
	makeFrame(scopeOverlay, UDim2.new(0.002, 1, 1, 0), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(0, 0, 0), 0.1)
	local sRing = makeFrame(scopeOverlay, UDim2.fromOffset(460, 460), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(), 1)
	Instance.new("UICorner", sRing).CornerRadius = UDim.new(1, 0)
	local sBorder = Instance.new("UIStroke", sRing)
	sBorder.Thickness = 1200; sBorder.Color = Color3.fromRGB(4, 6, 10); sBorder.Transparency = 0.03
	local centerDot = makeFrame(scopeOverlay, UDim2.fromOffset(4, 4), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.fromRGB(255, 65, 80), 0)
	Instance.new("UICorner", centerDot).CornerRadius = UDim.new(1, 0)

	local topInset = GuiService:GetGuiInset().Y
	local menuBtn = Instance.new("TextButton")
	menuBtn.Size = UDim2.fromOffset(96, 34); menuBtn.Position = UDim2.fromOffset(18, math.max(58, topInset + 10))
	menuBtn.BackgroundColor3 = Color3.fromRGB(14, 18, 28); menuBtn.BackgroundTransparency = 0.18
	menuBtn.Text = "MENU [M]"; menuBtn.Font = Enum.Font.GothamBold; menuBtn.TextSize = 12; menuBtn.TextColor3 = Color3.fromRGB(230, 240, 255)
	menuBtn.Parent = hudRoot
	Instance.new("UICorner", menuBtn).CornerRadius = UDim.new(0, 8)
	local mbStroke = Instance.new("UIStroke", menuBtn); mbStroke.Color = Color3.fromRGB(0, 210, 255); mbStroke.Transparency = 0.72
	menuBtn.Activated:Connect(function() if onOpenMenuClick then onOpenMenuClick() end end)

	matchBar = makeFrame(hudRoot, UDim2.fromOffset(316, 56), UDim2.new(0.5, 0, 0, math.max(12, topInset * 0.25)), Vector2.new(0.5, 0), Color3.fromRGB(12, 16, 26), 0.16)
	Instance.new("UICorner", matchBar).CornerRadius = UDim.new(0, 10)
	local mStroke = Instance.new("UIStroke", matchBar); mStroke.Color = Color3.fromRGB(0, 210, 255); mStroke.Transparency = 0.75
	scoreALabel = makeText(matchBar, "0", UDim2.fromOffset(66, 34), UDim2.fromOffset(14, 14), Vector2.zero, 26, Color3.fromRGB(0, 220, 255), Enum.TextXAlignment.Center)
	timerLabel = makeText(matchBar, "0:00", UDim2.fromOffset(126, 28), UDim2.new(0.5, 0, 0, 16), Vector2.new(0.5, 0), 22, Color3.fromRGB(246, 250, 255), Enum.TextXAlignment.Center)
	scoreBLabel = makeText(matchBar, "0", UDim2.fromOffset(66, 34), UDim2.new(1, -14, 0, 14), Vector2.new(1, 0), 26, Color3.fromRGB(255, 86, 92), Enum.TextXAlignment.Center)
	modeRoundLabel = makeText(matchBar, "1V1 DUEL • RD 1", UDim2.new(1, 0, 0, 14), UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0), 10, Color3.fromRGB(154, 174, 202), Enum.TextXAlignment.Center)

	objBar = makeFrame(hudRoot, UDim2.fromOffset(220, 20), UDim2.new(0.5, 0, 0, math.max(74, topInset + 22)), Vector2.new(0.5, 0), Color3.fromRGB(14, 18, 28), 0.2)
	objBar.Visible = false; Instance.new("UICorner", objBar).CornerRadius = UDim.new(0, 6)
	objFill = makeFrame(objBar, UDim2.fromScale(0.5, 1), UDim2.fromScale(0, 0), Vector2.zero, Color3.fromRGB(205, 215, 230), 0.35)
	Instance.new("UICorner", objFill).CornerRadius = UDim.new(0, 6)
	objLabel = makeText(objBar, "ZONE: CONTESTED", UDim2.fromScale(1, 1), UDim2.zero, Vector2.zero, 10, Color3.fromRGB(245, 250, 255), Enum.TextXAlignment.Center)
	roomCodeBadge = makeText(hudRoot, "ROOM: ----", UDim2.fromOffset(110, 22), UDim2.fromOffset(18, math.max(98, topInset + 50)), Vector2.zero, 11, Color3.fromRGB(245, 200, 68), Enum.TextXAlignment.Left)
	roomCodeBadge.Visible = false
	bannerLabel = makeText(hudRoot, "", UDim2.fromOffset(640, 48), UDim2.new(0.5, 0, 0.22, 0), Vector2.new(0.5, 0.5), 28, Color3.fromRGB(248, 252, 255), Enum.TextXAlignment.Center)
	bannerLabel.TextStrokeTransparency = 0.35; bannerLabel.Visible = false

	killBannerLabel = makeText(hudRoot, "", UDim2.fromOffset(420, 34), UDim2.new(0.5, 0, 0.72, 0), Vector2.new(0.5, 0.5), 18, Color3.fromRGB(255, 220, 92), Enum.TextXAlignment.Center)
	killBannerLabel.TextStrokeTransparency = 0.35; killBannerLabel.Visible = false

	crosshairRoot = makeFrame(hudRoot, UDim2.fromOffset(0, 0), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(), 1)
	table.insert(crosshairBars, makeFrame(crosshairRoot, UDim2.fromOffset(2, 8), UDim2.fromOffset(0, -10), Vector2.new(0.5, 0.5), Color3.fromRGB(0, 230, 255), 0.1))
	table.insert(crosshairBars, makeFrame(crosshairRoot, UDim2.fromOffset(2, 8), UDim2.fromOffset(0, 10), Vector2.new(0.5, 0.5), Color3.fromRGB(0, 230, 255), 0.1))
	table.insert(crosshairBars, makeFrame(crosshairRoot, UDim2.fromOffset(8, 2), UDim2.fromOffset(-10, 0), Vector2.new(0.5, 0.5), Color3.fromRGB(0, 230, 255), 0.1))
	table.insert(crosshairBars, makeFrame(crosshairRoot, UDim2.fromOffset(8, 2), UDim2.fromOffset(10, 0), Vector2.new(0.5, 0.5), Color3.fromRGB(0, 230, 255), 0.1))
	crosshairDot = makeFrame(crosshairRoot, UDim2.fromOffset(2, 2), UDim2.fromOffset(0, 0), Vector2.new(0.5, 0.5), Color3.fromRGB(0, 230, 255), 0.1)
	shotgunRing = makeFrame(crosshairRoot, UDim2.fromOffset(42, 42), UDim2.fromOffset(0, 0), Vector2.new(0.5, 0.5), Color3.new(), 1)
	shotgunRing.Visible = false
	Instance.new("UICorner", shotgunRing).CornerRadius = UDim.new(1, 0)
	local sgStroke = Instance.new("UIStroke", shotgunRing); sgStroke.Color = Color3.fromRGB(0, 230, 255); sgStroke.Thickness = 2; sgStroke.Transparency = 0.25

	hitmarkerFrame = makeFrame(hudRoot, UDim2.fromOffset(28, 28), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(), 1)
	hitmarkerFrame.Visible = false; hitmarkerScale = Instance.new("UIScale", hitmarkerFrame)
	for _, angle in { 45, -45 } do
		makeFrame(hitmarkerFrame, UDim2.fromOffset(22, 2), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.new(1, 1, 1), 0).Rotation = angle
	end
	dmgFloatLabel = makeText(hudRoot, "", UDim2.fromOffset(90, 24), UDim2.new(0.5, 24, 0.5, -20), Vector2.zero, 16, Color3.fromRGB(255, 215, 90), Enum.TextXAlignment.Left)
	dmgFloatLabel.TextStrokeTransparency = 0.4; dmgFloatLabel.Visible = false

	local hpCard = makeFrame(hudRoot, UDim2.fromOffset(212, 54), UDim2.new(0, 22, 1, -22), Vector2.new(0, 1), Color3.fromRGB(12, 16, 26), 0.18)
	Instance.new("UICorner", hpCard).CornerRadius = UDim.new(0, 9)
	Instance.new("UIStroke", hpCard).Color = Color3.fromRGB(48, 62, 86)
	healthLabel = makeText(hpCard, "100", UDim2.fromOffset(70, 26), UDim2.fromOffset(14, 6), Vector2.zero, 23, Color3.fromRGB(246, 250, 255), Enum.TextXAlignment.Left)
	makeText(hpCard, "HP", UDim2.fromOffset(40, 18), UDim2.new(1, -14, 0, 11), Vector2.new(1, 0), 11, Color3.fromRGB(142, 166, 198), Enum.TextXAlignment.Right)
	local barBg = makeFrame(hpCard, UDim2.new(1, -28, 0, 9), UDim2.new(0, 14, 1, -13), Vector2.new(0, 1), Color3.fromRGB(32, 40, 54), 0)
	Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)
	healthFill = makeFrame(barBg, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Vector2.zero, Color3.fromRGB(65, 232, 154), 0)
	Instance.new("UICorner", healthFill).CornerRadius = UDim.new(1, 0)

	local dock = makeFrame(hudRoot, UDim2.fromOffset(330, 38), UDim2.new(0.5, 0, 1, -18), Vector2.new(0.5, 1), Color3.new(), 1)
	local dockLayout = Instance.new("UIListLayout", dock)
	dockLayout.FillDirection = Enum.FillDirection.Horizontal; dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center; dockLayout.Padding = UDim.new(0, 6)
	for slot = 1, 3 do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(104, 34); b.BackgroundColor3 = Color3.fromRGB(14, 19, 30); b.BackgroundTransparency = 0.2
		b.Font = Enum.Font.GothamBold; b.Text = `[{slot}]`; b.TextSize = 11; b.TextColor3 = Color3.fromRGB(205, 218, 235); b.Parent = dock
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
		b.Activated:Connect(function() WeaponController.EquipSlot(slot) end)
		table.insert(slotDockButtons, b)
	end

	local ammoCard = makeFrame(hudRoot, UDim2.fromOffset(224, 70), UDim2.new(1, -22, 1, -22), Vector2.new(1, 1), Color3.fromRGB(12, 16, 26), 0.18)
	Instance.new("UICorner", ammoCard).CornerRadius = UDim.new(0, 9)
	Instance.new("UIStroke", ammoCard).Color = Color3.fromRGB(48, 62, 86)
	weaponLabel = makeText(ammoCard, "VX-4 CARBINE", UDim2.new(1, -24, 0, 16), UDim2.fromOffset(12, 7), Vector2.zero, 12, Color3.fromRGB(202, 218, 240), Enum.TextXAlignment.Right)
	skinLabel = makeText(ammoCard, "Factory Matte", UDim2.new(1, -24, 0, 13), UDim2.fromOffset(12, 22), Vector2.zero, 10, Color3.fromRGB(0, 220, 255), Enum.TextXAlignment.Right)
	ammoLabel = makeText(ammoCard, "30 / 120", UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 35), Vector2.zero, 23, Color3.fromRGB(246, 250, 255), Enum.TextXAlignment.Right)
	reloadBg = makeFrame(ammoCard, UDim2.new(1, -24, 0, 4), UDim2.new(0, 12, 1, -6), Vector2.new(0, 1), Color3.fromRGB(32, 42, 58), 0)
	reloadBg.Visible = false
	reloadFill = makeFrame(reloadBg, UDim2.fromScale(0, 1), UDim2.fromScale(0, 0), Vector2.zero, Color3.fromRGB(0, 220, 255), 0)

	killFeedFrame = makeFrame(hudRoot, UDim2.fromOffset(320, 150), UDim2.new(1, -18, 0, 16), Vector2.new(1, 0), Color3.new(), 1)
	local kfLayout = Instance.new("UIListLayout", killFeedFrame)
	kfLayout.Padding = UDim.new(0, 4); kfLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right

	scoreboardFrame = makeFrame(hudRoot, UDim2.fromOffset(580, 350), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), Color3.fromRGB(10, 14, 24), 0.1)
	Instance.new("UICorner", scoreboardFrame).CornerRadius = UDim.new(0, 12)
	Instance.new("UIStroke", scoreboardFrame).Color = Color3.fromRGB(0, 210, 255)
	scoreboardFrame.Visible = false
	makeText(scoreboardFrame, "SCOREBOARD", UDim2.new(0.5, 0, 0, 32), UDim2.fromOffset(18, 10), Vector2.zero, 18, Color3.fromRGB(242, 248, 255), Enum.TextXAlignment.Left)
	local hdr = makeFrame(scoreboardFrame, UDim2.new(1, -32, 0, 24), UDim2.fromOffset(16, 46), Vector2.zero, Color3.fromRGB(24, 32, 48), 0.1)
	makeText(hdr, "PLAYER", UDim2.new(0.45, 0, 1, 0), UDim2.fromOffset(12, 0), Vector2.zero, 11, Color3.fromRGB(152, 172, 200), Enum.TextXAlignment.Left)
	makeText(hdr, "K", UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.48, 0), Vector2.zero, 11, Color3.fromRGB(152, 172, 200), Enum.TextXAlignment.Center)
	makeText(hdr, "D", UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.61, 0), Vector2.zero, 11, Color3.fromRGB(152, 172, 200), Enum.TextXAlignment.Center)
	makeText(hdr, "HS", UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.74, 0), Vector2.zero, 11, Color3.fromRGB(152, 172, 200), Enum.TextXAlignment.Center)
	makeText(hdr, "PTS", UDim2.new(0.13, 0, 1, 0), UDim2.fromScale(0.87, 0), Vector2.zero, 11, Color3.fromRGB(152, 172, 200), Enum.TextXAlignment.Center)
	scoreboardList = makeFrame(scoreboardFrame, UDim2.new(1, -32, 1, -86), UDim2.fromOffset(16, 76), Vector2.zero, Color3.new(), 1)
	Instance.new("UIListLayout", scoreboardList).Padding = UDim.new(0, 4)
end

local function bindHealth(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local vStroke = damageVignette:FindFirstChildOfClass("UIStroke")
	local function update()
		local pct = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		healthFill.Size = UDim2.fromScale(pct, 1)
		healthFill.BackgroundColor3 = if pct < 0.3 then Color3.fromRGB(255, 76, 86) else Color3.fromRGB(65, 232, 154)
		healthLabel.Text = tostring(math.ceil(hum.Health))
		if vStroke then vStroke.Transparency = if pct < 0.35 then 0.45 + pct * 1.4 else 1 end
	end
	hum.HealthChanged:Connect(update)
	update()
end

function HUDController.Start()
	buildHUD()
	if localPlayer.Character then bindHealth(localPlayer.Character) end
	localPlayer.CharacterAdded:Connect(bindHealth)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.Tab and hudRoot.Visible then
			if lastMatchState then rebuildScoreboard(lastMatchState) end
			scoreboardFrame.Visible = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Tab then scoreboardFrame.Visible = false end
	end)

	WeaponController.SetHUDHooks({
		OnStateChanged = function(def, skinId, activeSlot, loadout, ammo, reserve, reloading)
			weaponLabel.Text = string.upper(def.DisplayName)
			skinLabel.Text = WeaponDefinitions.GetSkin(skinId).DisplayName
			if def.MagazineSize <= 0 then ammoLabel.Text = "MELEE"; reloadBg.Visible = false
			elseif reloading then ammoLabel.Text = "RELOADING"; reloadBg.Visible = true
			else ammoLabel.Text = `{ammo} / {reserve}`; reloadBg.Visible = false end
			for slot = 1, 3 do
				local b = slotDockButtons[slot]
				if b then
					local wDef = WeaponDefinitions.GetWeapon(loadout[slot] or "")
					b.Text = `[{slot}] {if wDef then wDef.DisplayName else "—"}`
					b.BackgroundColor3 = if slot == activeSlot then Color3.fromRGB(0, 175, 225) else Color3.fromRGB(14, 19, 30)
					b.TextColor3 = if slot == activeSlot then Color3.fromRGB(10, 16, 24) else Color3.fromRGB(200, 214, 232)
				end
			end
		end,
		OnReloadProgress = function(pct) reloadFill.Size = UDim2.fromScale(pct, 1) end,
		OnCrosshairSpread = function(dynamicSpreadPx, adsAlpha, style)
			local g = math.floor(crosshairCfg.Gap + (if crosshairCfg.Dynamic then dynamicSpreadPx else 0))
			local off = g + math.floor(crosshairCfg.Length * 0.5)
			crosshairBars[1].Position = UDim2.fromOffset(0, -off)
			crosshairBars[2].Position = UDim2.fromOffset(0, off)
			crosshairBars[3].Position = UDim2.fromOffset(-off, 0)
			crosshairBars[4].Position = UDim2.fromOffset(off, 0)
			local tr = if adsAlpha > 0.85 then 0.65 else (1 - crosshairCfg.Opacity)
			local col = WeaponDefinitions.CrosshairColors[crosshairCfg.ColorIndex] or Color3.fromRGB(0, 230, 255)
			shotgunRing.Visible = (style == "Brackets")
			if shotgunRing.Visible then
				local d = math.floor(24 + dynamicSpreadPx * 1.4)
				shotgunRing.Size = UDim2.fromOffset(d, d)
				local st = shotgunRing:FindFirstChildOfClass("UIStroke")
				if st then st.Color = col; st.Transparency = tr end
			end
			for i, bar in crosshairBars do
				bar.Visible = (style ~= "Dot" and style ~= "Brackets")
				bar.BackgroundTransparency = tr
				if style == "Hairline" then
					bar.Size = if i <= 2 then UDim2.fromOffset(1, 14) else UDim2.fromOffset(14, 1)
				else
					bar.Size = if i <= 2 then UDim2.fromOffset(crosshairCfg.Thickness, crosshairCfg.Length) else UDim2.fromOffset(crosshairCfg.Length, crosshairCfg.Thickness)
				end
			end
		end,
		OnScopeChanged = function(active) scopeOverlay.Visible = active; crosshairRoot.Visible = not active end,
		OnHitConfirm = function(payload)
			if not hitmarkersEnabled then return end
			hitToken += 1; local cur = hitToken
			local tint = if payload.IsKill then Color3.fromRGB(255, 62, 78) elseif payload.IsHeadshot then Color3.fromRGB(255, 210, 50) else Color3.new(1, 1, 1)
			for _, child in hitmarkerFrame:GetChildren() do if child:IsA("Frame") then child.BackgroundColor3 = tint end end
			hitmarkerFrame.Visible = true; hitmarkerScale.Scale = 1.45
			TweenService:Create(hitmarkerScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			dmgFloatLabel.Text = `-{math.round(payload.Damage)}`; dmgFloatLabel.TextColor3 = tint
			dmgFloatLabel.Position = UDim2.new(0.5, 24, 0.5, -18); dmgFloatLabel.Visible = true
			TweenService:Create(dmgFloatLabel, TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 24, 0.5, -38) }):Play()
			task.delay(0.24, function()
				if hitToken == cur then hitmarkerFrame.Visible = false; dmgFloatLabel.Visible = false end
			end)
			if payload.IsKill then
				killToken += 1; local kCur = killToken
				killBannerLabel.Text = if payload.IsHeadshot then `ELIMINATED {string.upper(payload.VictimName)}  [HEADSHOT]` else `ELIMINATED {string.upper(payload.VictimName)}`
				killBannerLabel.TextColor3 = if payload.IsHeadshot then Color3.fromRGB(255, 212, 65) else Color3.fromRGB(0, 225, 255)
				killBannerLabel.Visible = true
				task.delay(1.8, function() if killToken == kCur then killBannerLabel.Visible = false end end)
			end
		end,
		OnDamageTaken = function(payload)
			dmgToken += 1; local cur = dmgToken
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local toAtt = payload.AttackerPos - root.Position
				damageDirPivot.Rotation = math.deg(CameraController.GetLookYawRad() - math.atan2(toAtt.X, toAtt.Z)) + 180
				damageDirPivot.Visible = true
			end
			local vStroke = damageVignette:FindFirstChildOfClass("UIStroke")
			if vStroke then vStroke.Transparency = 0.25; TweenService:Create(vStroke, TweenInfo.new(0.35), { Transparency = 1 }):Play() end
			task.delay(0.65, function() if dmgToken == cur then damageDirPivot.Visible = false end end)
		end,
		OnKillFeed = function(payload)
			local def = WeaponDefinitions.GetWeapon(payload.WeaponId)
			local wName = def and def.DisplayName or payload.WeaponId
			local hs = if payload.IsHeadshot then " [HS]" else ""
			local row = makeText(killFeedFrame, `{payload.KillerName}  [{wName}{hs}]  {payload.VictimName}`, UDim2.fromOffset(320, 20), UDim2.zero, Vector2.zero, 12, if payload.IsHeadshot then Color3.fromRGB(255, 215, 95) else Color3.fromRGB(230, 240, 255), Enum.TextXAlignment.Right)
			row.TextStrokeTransparency = 0.5
			task.delay(4.5, function() if row.Parent then row:Destroy() end end)
		end,
	})
end

return HUDController
