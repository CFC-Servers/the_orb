local IsValid = IsValid
local CurTime = CurTime

util.AddNetworkString( "TheOrb_Zap" )
resource.AddWorkshop( "3114953830" )

AddCSLuaFile( "the_orb/gaze.lua" )
AddCSLuaFile( "the_orb/draw.lua" )
include( "the_orb/gaze.lua" )

for _, folder in ipairs( { "the_orb/zap/", "the_orb/gaze/" } ) do
    for _, name in ipairs( file.Find( folder .. "*.lua", "LUA" ) ) do
        AddCSLuaFile( folder .. name )
    end
end

local gaze = TheOrbGaze

local graceDuration = 1.25
local decayDuration = 0.4
local riseRate = 1 / gaze.riseDuration
local decayRate = -1 / decayDuration

local mergeChance = CreateConVar(
    "the_orb_merge_chance", "0.0025", FCVAR_ARCHIVE,
    "Chance that a full gaze merges the player with the orb instead of obliterating them", 0, 1
)

local function setGazeRate( ply, rate )
    local progress = gaze.progress( ply )

    ply:SetNW2Float( "TheOrb_GazeProgress", progress )
    ply:SetNW2Float( "TheOrb_GazeRateSetAt", CurTime() )
    ply:SetNW2Float( "TheOrb_GazeRate", rate )
end

local function holsterWeapon( ply )
    local weapon = ply:GetActiveWeapon()
    if not IsValid( weapon ) then return end
    if weapon:GetClass() == "none" then return end

    ply:Give( "none" )
    ply:SelectWeapon( "none" )
end

local function lockToOrb( ply )
    if ply.OrbLocked then return end

    ply.OrbLocked = true
    ply.ScreamLoop = ply:StartLoopingSound( gaze.screamSound )
    ply:Lock()
end

local function releaseFromOrb( ply )
    if not ply.OrbLocked then return end

    ply.OrbLocked = false
    ply:StopLoopingSound( ply.ScreamLoop )
    ply:UnLock()
end

local function clearGaze( ply )
    releaseFromOrb( ply )

    ply.GazeOrb = nil
    ply.GazeLookStart = nil

    ply:SetNW2Float( "TheOrb_GazeProgress", 0 )
    ply:SetNW2Float( "TheOrb_GazeRate", 0 )
    ply:SetNW2Entity( "TheOrb_GazingAt", NULL )
    ply:SetNW2Bool( "TheOrb_IsMerging", false )
end

local function finishGaze( ply, orb )
    local isMerging = math.random() < mergeChance:GetFloat()

    releaseFromOrb( ply )

    if isMerging then
        setGazeRate( ply, 0 )
        ply:SetNW2Bool( "TheOrb_IsMerging", true )
    end

    orb:Zap( ply, isMerging )
end

local function trackLookingAway( ply )
    ply.GazeLookStart = nil

    local progress = gaze.progress( ply )

    if progress < gaze.lockProgress then releaseFromOrb( ply ) end

    if progress == 0 then
        local hasDecayedAway = ply:GetNW2Float( "TheOrb_GazeRate" ) ~= 0
        if hasDecayedAway then clearGaze( ply ) end

        return
    end

    if not gaze.isDecaying( ply ) then setGazeRate( ply, decayRate ) end
end

local function trackLookingAtOrb( ply, orb )
    if orb ~= ply.GazeOrb then
        clearGaze( ply )
        ply.GazeOrb = orb
    end

    ply.GazeLookStart = ply.GazeLookStart or CurTime()

    local progress = gaze.progress( ply )
    local isRising = ply:GetNW2Float( "TheOrb_GazeRate" ) > 0
    local mouseStillSince = math.max( ply.GazeLookStart, ply.GazeMouseMovedAt or 0 )
    local mouseStillDuration = CurTime() - mouseStillSince
    local shouldRise = progress > 0 or mouseStillDuration >= graceDuration

    if shouldRise and not isRising then
        holsterWeapon( ply )
        ply:SetNW2Entity( "TheOrb_GazingAt", orb )
        setGazeRate( ply, riseRate )
    end

    if progress >= gaze.lockProgress then lockToOrb( ply ) end
    if progress >= 1 then finishGaze( ply, orb ) end
end

local function trackGaze( ply )
    if not ply:Alive() then
        local isWatchingMerge = ply:GetNW2Bool( "TheOrb_IsMerging" )
        if ply.GazeOrb and not isWatchingMerge then clearGaze( ply ) end

        return
    end

    if ply.GotZapped then return end

    local target = ply:GetEyeTrace().Entity

    if IsValid( target ) and target.IsOrb then
        trackLookingAtOrb( ply, target )
    else
        trackLookingAway( ply )
    end
end

local function trackGazes()
    for _, ply in ipairs( player.GetAll() ) do
        trackGaze( ply )
    end
end

local function noteMouseMovement( ply, cmd )
    local mouseMoved = cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0
    if mouseMoved then ply.GazeMouseMovedAt = CurTime() end
end

hook.Add( "TheOrb_OrbAdded", "TheOrb_StartGazeTracking", function()
    hook.Add( "Think", "TheOrb_TrackGazes", trackGazes )
    hook.Add( "StartCommand", "TheOrb_TrackMouseMovement", noteMouseMovement )
end )

hook.Add( "TheOrb_LastOrbRemoved", "TheOrb_StopGazeTracking", function()
    hook.Remove( "Think", "TheOrb_TrackGazes" )
    hook.Remove( "StartCommand", "TheOrb_TrackMouseMovement" )

    for _, ply in ipairs( player.GetAll() ) do
        clearGaze( ply )
    end
end )

hook.Add( "TheOrb_OrbRemoved", "TheOrb_ReleaseGazers", function( orb )
    for _, ply in ipairs( player.GetAll() ) do
        if ply.GazeOrb == orb then clearGaze( ply ) end
    end
end )

hook.Add( "EntityTakeDamage", "TheOrb_Revenge", function( ent, dmg )
    if not ent.IsOrb then return end
    ---@cast ent TheOrb

    local inflictor = dmg:GetInflictor()
    if IsValid( inflictor ) then
        ent:Zap( inflictor )
    end
end )

hook.Add( "PlayerSpawn", "TheOrb_PlayerReset", function( ply )
    clearGaze( ply )

    ply.GotZapped = nil
    ply:UnSpectate()
end )

hook.Add( "CanPlayerSuicide", "TheOrb_PlayerLocked", function( ply )
    if ply.OrbLocked then return false end
end )
