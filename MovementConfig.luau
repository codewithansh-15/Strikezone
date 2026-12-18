--!strict

local MovementConfig = {
	WalkSpeed = 16.5,
	SprintSpeed = 24.5,
	CrouchSpeed = 10.5,
	SlideInitialSpeed = 34,
	SlideDuration = 0.62,
	SlideCooldown = 0.40,
	SlideMinStartSpeed = 16.5,
	SlideDragRate = 2.15,

	JumpHeight = 7.4,
	AirControlBonus = 1.0,

	StandingCameraOffset = Vector3.new(0, 0.25, 0),
	CrouchCameraOffset = Vector3.new(0, -1.4, 0),
	SlideCameraOffset = Vector3.new(0, -1.9, 0),
	CameraOffsetLerpSpeed = 13,

	BaseFOV = 80,
	SprintFOV = 88,
	SlideFOV = 95,
	FOVLerpSpeed = 11,

	DefaultSensitivity = 0.22,
	ADSSensitivityMult = 0.55,
	GamepadSensitivity = 185,
	GamepadDeadzone = 0.14,
	MaxPitchDeg = 85,

	MaxAllowedHorizontalSpeed = 54,
	MaxOriginOffsetStuds = 8.5,
}

return table.freeze(MovementConfig)
