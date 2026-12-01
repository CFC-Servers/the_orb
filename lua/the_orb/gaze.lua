---@class TheOrbGaze
TheOrbGaze = TheOrbGaze or {}

---@class TheOrbGaze
local gaze = TheOrbGaze

local CurTime = CurTime
local math_Clamp = math.Clamp

gaze.riseDuration = 21.15
gaze.lockProgress = 0.7
gaze.intensifyProgress = 0.88
gaze.screamSound = "ambient/levels/citadel/citadel_ambient_scream_loop1.wav"

gaze.magnetismDistance = CreateConVar(
    "the_orb_magnetism_distance", "3000", { FCVAR_REPLICATED, FCVAR_ARCHIVE },
    "How close a player must be to an orb, in units, before it pulls their view toward it", 0
)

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
