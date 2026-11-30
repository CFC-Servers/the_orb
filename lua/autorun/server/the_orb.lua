local IsValid = IsValid

util.AddNetworkString( "TheOrb_Zap" )
resource.AddWorkshop( "3114953830" )

for _, name in ipairs( file.Find( "the_orb/zap/*.lua", "LUA" ) ) do
    AddCSLuaFile( "the_orb/zap/" .. name )
end

local minGazeDuration = 3
local maxGazeDuration = 21.15
local lockIntensity = 0.7
local gazeResetDelay = 0.15
local screamSound = "ambient/levels/citadel/citadel_ambient_scream_loop1.wav"

local function setWeapon( ply, orb )
    if not IsValid( orb ) then return end

    local weapon = ply:GetActiveWeapon()
    if not IsValid( weapon ) then return end
    if weapon:GetClass() == "none" then return end

    ply:Give( "none" )
    ply:SelectWeapon( "none" )
end

local function stopGazing( ply )
    ply.TargetingOrb = nil
    ply.StartedGazing = nil
    ply.IsGazing = nil

    if ply.OrbLocked then ply:UnLock() end
    ply.OrbLocked = false

    if ply.ScreamLoop then ply:StopLoopingSound( ply.ScreamLoop ) end
    ply.ScreamLoop = nil

    ply:SetNW2Bool( "TheOrb_IsGazing", false )
    ply:SetNW2Float( "TheOrb_StartedGazing", 0 )
end

-- TODO:
-- the nwfloat "StartedGazing" means 'when the player passed the minGazeDuration threshold'
-- but the ply.StartedGazing var means 'when the player originally looked at the orb'
local function handlePlayerView( ply )
    local target = ply:GetEyeTrace().Entity
    local isTargetingOrb = IsValid( target ) and target.IsOrb
    local wasTargetingOrb = ply.TargetingOrb

    if not wasTargetingOrb and not isTargetingOrb then return end

    if wasTargetingOrb and isTargetingOrb then
        -- Still looking at an orb

        if wasTargetingOrb == target then
            -- Looking at the same orb
            local duration = CurTime() - ply.StartedGazing

            -- Don't need to do anything yet
            if duration < minGazeDuration then
                return
            end

            local adjustedDuration = duration - minGazeDuration
            local intensity = adjustedDuration / maxGazeDuration

            if not ply.IsGazing then
                -- Is now considered gazing
                ply.IsGazing = true
                ply:SetNW2Bool( "TheOrb_IsGazing", true )
                ply:SetNW2Float( "TheOrb_StartedGazing", CurTime() )
                ply:SetNW2Entity( "TheOrb_GazingAt", target )
                setWeapon( ply, target )
            end

            if intensity >= lockIntensity and not ply.OrbLocked then
                -- Player becomes orb-locked
                ply.OrbLocked = true
                ply.ScreamLoop = ply:StartLoopingSound( screamSound )
                ply:Lock()
            end

            if intensity >= 1 then
                -- Distribute Judgement
                target:Zap( ply, true )

                ply.TargetingOrb = nil
                ply.StartedGazing = nil
                ply.IsGazing = nil

                ply:UnLock()
                ply.OrbLocked = nil

                ply:StopLoopingSound( ply.ScreamLoop )
                ply.ScreamLoop = nil

                timer.Simple( gazeResetDelay, function()
                    if not IsValid( ply ) then return end

                    ply:SetNW2Bool( "TheOrb_IsGazing", false )
                    ply:SetNW2Float( "TheOrb_StartedGazing", 0 )
                    ply:SetNW2Entity( "TheOrb_GazingAt", nil )
                end )
            end

            return
        else
            -- Looking at a new orb
            stopGazing( ply )

            ply.TargetingOrb = target
            ply.StartedGazing = CurTime()
        end

        return
    end

    if wasTargetingOrb and not isTargetingOrb then
        -- Stopped looking at an orb
        stopGazing( ply )
        return
    end

    if not wasTargetingOrb and isTargetingOrb then
        -- Started looking at an orb
        ply.TargetingOrb = target
        ply.StartedGazing = CurTime()
    end
end

local function trackGazes()
    for _, ply in ipairs( player.GetAll() ) do
        handlePlayerView( ply )
    end
end

hook.Add( "TheOrb_OrbAdded", "TheOrb_StartGazeTracking", function()
    hook.Add( "Think", "TheOrb_TrackGazes", trackGazes )
end )

hook.Add( "TheOrb_LastOrbRemoved", "TheOrb_StopGazeTracking", function()
    hook.Remove( "Think", "TheOrb_TrackGazes" )

    for _, ply in ipairs( player.GetAll() ) do
        stopGazing( ply )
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
    if IsValid( ply.ZappedRagdoll ) then
        ply.ZappedRagdoll:Remove()
        ply.ZappedRagdoll = nil
    end

    ply.GotZapped = nil
    ply:UnSpectate()
end )

hook.Add( "CanPlayerSuicide", "TheOrb_PlayerLocked", function( ply )
    if ply.OrbLocked then return false end
end )
