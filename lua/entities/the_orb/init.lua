AddCSLuaFile( "cl_init.lua" )
AddCSLuaFile( "shared.lua" )
include( "shared.lua" )

---@class TheOrb
local ENT = ENT

local IsValid = IsValid
local rawget = rawget
local StartsWith = string.StartsWith
local math_random = math.random

ENT.AutomaticFrameAdvance = true
ENT.MaxZapsPerCheck = 24
ENT.SpawnOffset = Vector( 0, 0, 175 )
ENT.BroadcastDelay = 0.1
ENT.KillDelay = 0.4
ENT.KillDamage = 55000
ENT.OrbZapDistancePerChance = 5
ENT.ShakeAmplitude = 125
ENT.ShakeFrequency = 25
ENT.ShakeDuration = 0.5
ENT.ShakeRadius = 1200
ENT.BuzzSound = "ambient/levels/citadel/zapper_ambient_loop1.wav"

ENT.ZapClassBlacklist = {
    hint = true,
    beam = true,
    none = true,
    light = true,
    network = true,
    worldspawn = true,
    sky_camera = true,
    gmod_gamerules = true,
    player_manager = true,
    predicted_viewmodel = true,
    physgun_beam = true,
    filter_activator_name = true,
    spotlight_end = true,
    lua_run = true,
    water_lod_control = true,
    hl2mp_ragdoll = true,
    gmod_hands = true,
    base_entity = true,
    soundent = true,
    bodyque = true,
    keyframe_rope = true
}

ENT.ZapClassPrefixBlacklist = { "env_", "func_", "shadow_", "info_", "point_", "path_", "scene_", "logic_" }

function ENT:SpawnFunction( ply, tr, className )
    if not tr.Hit then return end

    local ent = ents.Create( className ) --[[@as TheOrb]]
    ent:SetPos( tr.HitPos + self.SpawnOffset )
    ent:SetMaterial( self.Material )
    ent:SetPlayer( ply )

    if ent.CPPISetOwner then
        ent:CPPISetOwner( ply )
    else
        ent:SetOwner( ply )
    end

    ent:Spawn()

    return ent
end

---@return Entity owner the prop protection owner when there is one
function ENT:GetOrbOwner()
    local protectionOwner = self.CPPIGetOwner and self:CPPIGetOwner()

    return protectionOwner or self:GetOwner()
end

function ENT:CanEditVariables( ply )
    return ply == self:GetOrbOwner() or ply:IsAdmin()
end

local function hasBlacklistedPrefix( class, prefixes )
    for _, prefix in ipairs( prefixes ) do
        if StartsWith( class, prefix ) then return true end
    end

    return false
end

function ENT:ZapsKindOf( ent )
    if ent:IsPlayer() then return self:GetZapsPlayers() end
    if ent:IsNPC() or ent:IsNextBot() then return self:GetZapsNPCs() end
    if ent.IsOrb then return true end

    return self:GetZapsProps()
end

function ENT:CanDestroy( ent )
    if not IsValid( ent ) then return false end
    if ent == self then return false end
    if ent.ZapImmune then return false end
    if ent:IsPlayer() and not ent:Alive() then return false end
    if ent:MapCreationID() ~= -1 then return false end

    local class = ent:GetClass()
    if rawget( self.ZapClassBlacklist, class ) then return false end

    return not hasBlacklistedPrefix( class, self.ZapClassPrefixBlacklist )
end

function ENT:CanZap( ent )
    if not self:CanDestroy( ent ) then return false end

    local orbOwner = self:GetOrbOwner()
    if ent == orbOwner then return false end
    if ent.CPPIGetOwner and ent:CPPIGetOwner() == orbOwner then return false end

    if not self:ZapsKindOf( ent ) then return false end
    if ent:IsWeapon() then return not IsValid( ent:GetOwner() ) end

    return true
end

function ENT:BroadcastZap( target, isDrain )
    local recipients = RecipientFilter()
    recipients:AddPVS( target:WorldSpaceCenter() )

    net.Start( "TheOrb_Zap" )
    net.WriteEntity( self )
    net.WriteEntity( target )
    net.WriteBool( isDrain == true )
    net.Send( recipients )
end

function ENT:HandlePlayerZap( ply, isDrain )
    local plyPos = ply:GetPos()
    local owner = self:GetOrbOwner()
    local attacker = IsValid( owner ) and owner or self

    local dmg = DamageInfo()
    dmg:SetAttacker( attacker )
    dmg:SetInflictor( self )
    dmg:SetDamageType( DMG_SHOCK + DMG_ENERGYBEAM )
    dmg:SetDamage( self.KillDamage )
    dmg:SetDamagePosition( plyPos )
    dmg:SetReportedPosition( plyPos )

    ply:KillSilent()

    if isDrain then
        ply:Spectate( OBS_MODE_CHASE )
        ply:SpectateEntity( self )
    end

    hook.Run( "DoPlayerDeath", ply, attacker, dmg )
    hook.Run( "PlayerDeath", ply, self, attacker )
end

local function freezeInPlace( target )
    local targetPhys = target:GetPhysicsObject()
    if IsValid( targetPhys ) then targetPhys:EnableMotion( false ) end

    if target:IsPlayer() then target:Lock() end
end

local function destroyTarget( orb, target, isDrain )
    if not IsValid( target ) then return end

    if target.ZapBuzzSound then target:StopLoopingSound( target.ZapBuzzSound ) end

    if not target:IsPlayer() then
        target:Remove()
        return
    end

    target:UnLock()

    local isStillCondemned = target.GotZapped and target:Alive()
    if not isStillCondemned then return end

    if IsValid( orb ) then
        orb:HandlePlayerZap( target, isDrain )
    else
        target.GotZapped = nil
    end
end

function ENT:ShakeGround( pos )
    util.ScreenShake( pos, self.ShakeAmplitude, self.ShakeFrequency, self.ShakeDuration, self.ShakeRadius )
end

function ENT:ZapOrb( orb )
    freezeInPlace( orb )
    self:ShakeGround( orb:GetPos() )

    timer.Simple( self.BroadcastDelay, function()
        if not IsValid( self ) then return end
        if not IsValid( orb ) then return end

        self:BroadcastZap( orb, false )
    end )
end

function ENT:Zap( target, isDrain )
    if target.IsOrb then return self:ZapOrb( target ) end
    if target.GotZapped then return end

    target.GotZapped = true
    target.ZapBuzzSound = target:StartLoopingSound( self.BuzzSound )

    freezeInPlace( target )
    if not isDrain then self:ShakeGround( target:GetPos() ) end

    timer.Simple( self.BroadcastDelay, function()
        if not IsValid( self ) then return end
        if not IsValid( target ) then return end

        self:BroadcastZap( target, isDrain )
    end )

    timer.Simple( self.KillDelay, function()
        destroyTarget( self, target, isDrain )
    end )
end

function ENT:ShouldZapNow( ent, here )
    if not ent.IsOrb then return true end

    local distance = ent:GetPos():Distance( here )
    local chances = distance / self.OrbZapDistancePerChance

    return math_random( 0, chances ) == 0
end

function ENT:Think()
    local here = self:GetPos()
    local nearby = ents.FindInSphere( here, self:GetRadius() )
    local targetsLeft = math_random( 1, self.MaxZapsPerCheck )

    for _, ent in ipairs( nearby ) do
        if targetsLeft <= 0 then break end

        if not ent.GotZapped and self:CanZap( ent ) then
            targetsLeft = targetsLeft - 1

            if self:ShouldZapNow( ent, here ) then self:Zap( ent ) end
        end
    end

    self:NextThink( CurTime() )

    return true
end

function ENT:Remove()
    -- noop
end
