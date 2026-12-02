---@class TheOrbGaze
TheOrbGaze = TheOrbGaze or {}

---@class TheOrbGaze
local gaze = TheOrbGaze

local CurTime = CurTime
local math_Clamp = math.Clamp

gaze.riseDuration = 21.15
gaze.arrivalProgress = 0.04
gaze.lockProgress = 0.7
gaze.intensifyProgress = 0.88
gaze.screamSound = "ambient/levels/citadel/citadel_ambient_scream_loop1.wav"

local pacOutfitFlags = { FCVAR_ARCHIVE, FCVAR_REPLICATED }
local pacOutfitHelp = "Apply the orb's gaze effects to PAC3 outfits"

gaze.drawsPacOutfits = CreateConVar( "the_orb_pac3", "1", pacOutfitFlags, pacOutfitHelp, 0, 1 )

---@param ply Player
---@return number progress from 0 to 1
function gaze.progress( ply )
    local rate = ply:GetNW2Float( "TheOrb_GazeRate" )
    local elapsed = CurTime() - ply:GetNW2Float( "TheOrb_GazeRateSetAt" )
    local progress = ply:GetNW2Float( "TheOrb_GazeProgress" ) + rate * elapsed

    return math_Clamp( progress, 0, 1 )
end

---@param ply Player
---@return boolean isDecaying the player looked away and their progress is falling
function gaze.isDecaying( ply )
    return ply:GetNW2Float( "TheOrb_GazeRate" ) < 0
end
