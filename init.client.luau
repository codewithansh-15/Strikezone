--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CameraController = require(script.Controllers.CameraController)
local MovementController = require(script.Controllers.MovementController)
local HUDController = require(script.Controllers.HUDController)
local MobileController = require(script.Controllers.MobileController)
local WeaponController = require(script.Controllers.WeaponController)
local MenuController = require(script.Controllers.MenuController)

local remotes = Remotes.Get()
CameraController.Start()
MovementController.Start()
HUDController.Start()
MobileController.Start()
WeaponController.Start(remotes)
MenuController.Start(remotes)

print("[STRIKEZONE v2] All client controllers initialized cleanly.")
