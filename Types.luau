--!strict

export type WeaponCategory = "Primary" | "Secondary" | "Melee"
export type FireMode = "Auto" | "Semi" | "Burst" | "Melee"
export type GameModeId = "Duel1v1" | "Team2v2" | "Team3v3" | "Team4v4" | "FreeForAll" | "PracticeRange"
export type MapId = "NeonDistrict" | "DesertOutpost" | "ArcticBase" | "IndustrialZone" | "CyberArena" | "PracticeRange"
export type RankId = "Bronze" | "Silver" | "Gold" | "Platinum" | "Diamond" | "Master" | "Elite"
export type MatchPhase = "LOBBY" | "QUEUE" | "COUNTDOWN" | "ROUND_START" | "IN_PROGRESS" | "ROUND_END" | "MATCH_END"
export type CrosshairStyle = "Cross" | "Brackets" | "Dot" | "Hairline"

export type WeaponDefinition = {
	Id: string,
	DisplayName: string,
	Category: WeaponCategory,
	Slot: number,
	FireMode: FireMode,
	Damage: number,
	HeadshotMultiplier: number,
	FireRateRPM: number,
	BurstCount: number,
	BurstDelay: number,
	MagazineSize: number,
	MaxReserve: number,
	ReloadTime: number,
	EquipTime: number,
	Range: number,
	PelletCount: number,
	HipSpreadDeg: number,
	ADSSpreadDeg: number,
	RecoilPitch: number,
	RecoilYawRange: number,
	RecoilPattern: { number },
	RecoilRecovery: number,
	ADSFOV: number,
	ADSTime: number,
	MoveSpeedMult: number,
	FalloffStart: number,
	FalloffEnd: number,
	MinDamageMult: number,
	ViewmodelOffset: Vector3,
	ADSOffset: Vector3,
	AccentColor: Color3,
	BarrelLength: number,
	HasScopeOverlay: boolean,
	CrosshairStyle: CrosshairStyle,
}

export type SkinDefinition = {
	Id: string,
	DisplayName: string,
	Rarity: "Common" | "Rare" | "Epic" | "Legendary",
	BaseColor: Color3,
	SecondaryColor: Color3,
	AccentColor: Color3,
	Material: Enum.Material,
	Reflectance: number,
	Animated: boolean,
	AnimMode: "None" | "Rainbow" | "Pulse" | "Ember",
	CoinCost: number,
}

export type CharmDefinition = {
	Id: string,
	DisplayName: string,
	Color: Color3,
	Shape: "Cube" | "Ball" | "Diamond",
	CoinCost: number,
}

export type KillEffectDefinition = {
	Id: string,
	DisplayName: string,
	Color: Color3,
	SecondaryColor: Color3,
	CoinCost: number,
}

export type BattlePassTier = {
	Tier: number,
	XPRequired: number,
	FreeRewardType: "Coins" | "Skin" | "Charm",
	FreeRewardValue: string,
	FreeLabel: string,
	PremRewardType: "Coins" | "Skin" | "Charm" | "KillEffect",
	PremRewardValue: string,
	PremLabel: string,
}

export type GameModeDefinition = {
	Id: GameModeId,
	DisplayName: string,
	ShortDesc: string,
	TeamSize: number,
	TeamCount: number,
	MinPlayersToStart: number,
	TargetScore: number,
	RoundBased: boolean,
	RoundsToWin: number,
	RoundDurationSec: number,
	MatchDurationSec: number,
	RankedEligible: boolean,
	HasObjective: boolean,
}

export type MapDefinition = {
	Id: MapId,
	DisplayName: string,
	Theme: string,
	AccentColor: Color3,
}

export type CrosshairConfig = {
	ColorIndex: number,
	Gap: number,
	Length: number,
	Thickness: number,
	Opacity: number,
	ShowDot: boolean,
	Dynamic: boolean,
}

export type PlayerSettings = {
	Sensitivity: number,
	ADSSensitivityMult: number,
	BaseFOV: number,
	ForceMobileControls: boolean,
	MuteSounds: boolean,
	HitmarkersEnabled: boolean,
	GraphicsBoost: boolean,
	MobileScale: number,
}

export type MissionProgress = {
	Id: string,
	Title: string,
	Period: "Daily" | "Weekly",
	StatKey: string,
	Target: number,
	Progress: number,
	RewardCoins: number,
	RewardXP: number,
	Claimed: boolean,
}

export type MatchHistoryEntry = {
	Timestamp: number,
	ModeId: string,
	MapId: string,
	Result: "WIN" | "LOSS" | "DRAW",
	Kills: number,
	Deaths: number,
	Headshots: number,
	RatingDelta: number,
	Ranked: boolean,
}

export type PlayerStats = {
	Kills: number,
	Deaths: number,
	Wins: number,
	Losses: number,
	Headshots: number,
	PlaytimeSec: number,
	MatchesPlayed: number,
	DuelWins: number,
	WeaponKills: { [string]: number },
}

export type PlayerProfile = {
	Level: number,
	XP: number,
	Coins: number,
	Rating: number,
	RankId: RankId,
	SeasonId: string,
	Loadout: { [number]: string },
	EquippedSkins: { [string]: string },
	OwnedSkins: { [string]: boolean },
	EquippedCharm: string,
	OwnedCharms: { [string]: boolean },
	EquippedKillEffect: string,
	OwnedKillEffects: { [string]: boolean },
	BattlePassXP: number,
	BattlePassClaimedFree: { [number]: boolean },
	BattlePassClaimedPrem: { [number]: boolean },
	Crosshair: CrosshairConfig,
	Settings: PlayerSettings,
	MobileLayout: { [string]: { X: number, Y: number } },
	Stats: PlayerStats,
	Missions: { MissionProgress },
	Achievements: { [string]: boolean },
	MatchHistory: { MatchHistoryEntry },
	DailyResetDay: number,
	WeeklyResetWeek: number,
	ProcessedReceipts: { [string]: boolean },
	BattlePassOwned: boolean,
	VictoryEffectOwned: boolean,
}

export type WeaponStateSync = {
	Slot: number,
	WeaponId: string,
	SkinId: string,
	CharmId: string,
	Loadout: { [number]: string },
	Ammo: number,
	Reserve: number,
	IsReloading: boolean,
	ReloadEndTime: number,
	EquipReadyTime: number,
}

export type HitConfirmPayload = {
	Damage: number,
	IsHeadshot: boolean,
	IsKill: boolean,
	KillEffectId: string,
	VictimName: string,
	WorldPos: Vector3,
	Normal: Vector3,
}

export type DamageTakenPayload = {
	Damage: number,
	AttackerPos: Vector3,
	IsHeadshot: boolean,
}

export type ShotHitSurface = {
	Pos: Vector3,
	Normal: Vector3,
	Material: string,
	HitEntity: boolean,
}

export type ShotReplicationPayload = {
	ShooterUserId: number,
	Origin: Vector3,
	Hits: { ShotHitSurface },
	WeaponId: string,
	SkinId: string,
}

export type KillFeedPayload = {
	KillerName: string,
	VictimName: string,
	WeaponId: string,
	IsHeadshot: boolean,
	KillEffectId: string,
}

export type ScoreboardRow = {
	UserId: number,
	Name: string,
	Team: number,
	Kills: number,
	Deaths: number,
	Headshots: number,
	Score: number,
	Alive: boolean,
	RankId: RankId,
	Rating: number,
}

export type MatchResultSummary = {
	WinnerTeam: number,
	WinnerName: string,
	Scores: { [number]: number },
	IsFFA: boolean,
	TopKills: number,
	RewardsByUserId: { [number]: { XP: number, Coins: number, RatingDelta: number, BPXP: number, Outcome: string } },
}

export type MatchStatePayload = {
	Phase: MatchPhase,
	InMatch: boolean,
	InPractice: boolean,
	InQueue: boolean,
	QueueCount: number,
	MyTeam: number,
	ModeId: GameModeId,
	MapId: MapId,
	Ranked: boolean,
	Private: boolean,
	RoomCode: string,
	HostUserId: number,
	Timer: number,
	Round: number,
	TeamScores: { [number]: number },
	ObjectiveOwner: number, -- 0 = Neutral, 1 = Alpha, 2 = Bravo
	ObjectiveProgress: number, -- -100..+100
	ParticipantCount: number,
	MaxPlayers: number,
	BannerText: string,
	SpawnYaw: number?,
	MatchSessionId: number,
	Rows: { ScoreboardRow },
	Result: MatchResultSummary?,
	RoomActive: boolean,
	RoomSummary: string,
}

export type PartyMember = {
	UserId: number,
	Name: string,
	IsLeader: boolean,
}

export type PartySyncPayload = {
	PartyId: string?,
	LeaderUserId: number?,
	Members: { PartyMember },
	PendingInviteFromUserId: number?,
	PendingInviteFromName: string?,
	LobbyPlayers: { { UserId: number, Name: string, RankId: RankId, InParty: boolean } },
}

return nil
