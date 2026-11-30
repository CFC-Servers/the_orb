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
ENT.RagdollVelocityScale = 43
ENT.RagdollBoneJitter = 25
ENT.ExtraRagdollVelocity = Vector( 0, 0, 2250 )
ENT.RagdollOptions = {
    "models/Humans/Charple01.mdl",
    "models/Humans/Charple02.mdl",
    "models/Humans/Charple03.mdl",
}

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

function ENT:CanZap( e )
    if not IsValid( e ) then return false end
    if e == self then return false end
    if e.ZapImmune then return false end

    local orbOwner = self.CPPIGetOwner and self:CPPIGetOwner() or self:GetOwner()
    if e == orbOwner then return false end
    if e.CPPIGetOwner and e:CPPIGetOwner() == orbOwner then
        return false
    end

    local eClass = e:GetClass()
    if rawget( self.ZapClassBlacklist, eClass ) then
        return false
    end

    if e:MapCreationID() ~= -1 then return false end

    if e:IsWeapon() then
        return not IsValid( e:GetOwner() )
    end

    if StartsWith( eClass, "env_" ) then return false end
    if StartsWith( eClass, "func_" ) then return false end
    if StartsWith( eClass, "shadow_" ) then return false end
    if StartsWith( eClass, "info_" ) then return false end
    if StartsWith( eClass, "point_" ) then return false end
    if StartsWith( eClass, "path_" ) then return false end
    if StartsWith( eClass, "scene_" ) then return false end
    if StartsWith( eClass, "logic_" ) then return false end

    return true
end

function ENT:TossRagdoll( ragdoll, vel )
    local boneCount = ragdoll:GetPhysicsObjectCount() - 1

    for i = 0, boneCount do
        local bonePhys = ragdoll:GetPhysicsObjectNum( i )

        if IsValid( bonePhys ) then
            local jitter = VectorRand() * self.RagdollBoneJitter
            bonePhys:SetVelocity( vel + jitter )
        end
    end
end

function ENT:GetRandomRagdoll()
    local options = self.RagdollOptions
    return options[math.random( 1, #options )]
end

function ENT:MakePlayerRagdoll( ply )
    local plyPos = ply:GetPos()

    local awayFromOrb = plyPos - self:GetPos()
    local vel = awayFromOrb * self.RagdollVelocityScale + self.ExtraRagdollVelocity

    local ragdoll = ents.Create( "prop_ragdoll" )
    ragdoll.ZapImmune = true
    ragdoll:SetPos( plyPos )
    ragdoll:SetModel( self:GetRandomRagdoll() )
    ragdoll:SetAngles( ply:GetAngles() )
    ragdoll:SetVelocity( vel )
    ragdoll:Spawn()

    ply:Spectate( OBS_MODE_CHASE )
    ply:SpectateEntity( ragdoll )

    if IsValid( ply.ZappedRagdoll ) then
        ply.ZappedRagdoll:Remove()
    end

    ply.ZappedRagdoll = ragdoll

    self:TossRagdoll( ragdoll, vel )
end

function ENT:BroadcastZap( target, isDrain )
    local recipients = RecipientFilter()
    recipients:AddPVS( target:GetPos() )

    net.Start( "TheOrb_Zap" )
    net.WriteEntity( self )
    net.WriteEntity( target )
    net.WriteBool( isDrain == true )
    net.Send( recipients )
end

function ENT:HandlePlayerZap( ply )
    local plyPos = ply:GetPos()
    local owner = self.CPPIGetOwner and self:CPPIGetOwner() or self:GetOwner()

    local dmg = DamageInfo()
    dmg:SetAttacker( owner )
    dmg:SetInflictor( self )
    dmg:SetDamageType( DMG_SHOCK + DMG_ENERGYBEAM )
    dmg:SetDamage( self.KillDamage )
    dmg:SetDamagePosition( plyPos )
    dmg:SetReportedPosition( plyPos )

    ply:KillSilent()
    self:MakePlayerRagdoll( ply )

    hook.Run( "DoPlayerDeath", ply, owner, dmg )
    hook.Run( "PlayerDeath", ply, self, owner )
end

function ENT:Zap( target, isDrain )
    if not target.IsOrb then
        if target.GotZapped then return end
        target.GotZapped = true
    end

    local targetPhys = target:GetPhysicsObject()
    if IsValid( targetPhys ) then
        targetPhys:EnableMotion( false )
    end

    if not target.IsOrb then
        target.ZapBuzzSound = target:StartLoopingSound( self.BuzzSound )
    end

    if target:IsPlayer() then target:Lock() end

    timer.Simple( self.BroadcastDelay, function()
        if not IsValid( self ) then return end
        if not IsValid( target ) then return end

        self:BroadcastZap( target, isDrain )
    end )

    util.ScreenShake(
        target:GetPos(),
        self.ShakeAmplitude,
        self.ShakeFrequency,
        self.ShakeDuration,
        self.ShakeRadius
    )

    if target.IsOrb then return end

    timer.Simple( self.KillDelay, function()
        if not IsValid( target ) then return end

        if target.ZapBuzzSound then
            target:StopLoopingSound( target.ZapBuzzSound )
        end

        if target:IsPlayer() then
            target:UnLock()

            if IsValid( self ) then
                self:HandlePlayerZap( target )
            else
                target.GotZapped = nil
            end

            return
        end

        target:Remove()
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
    local nearbyCount = #nearby

    local maxZaps = self.MaxZapsPerCheck
    local zapCount = 0
    local maxZapsThisTime = math_random( 1, maxZaps )

    for i = 1, nearbyCount do
        if zapCount >= maxZapsThisTime then
            break
        end

        local ent = nearby[i]

        if not ent.GotZapped and self:CanZap( ent ) then
            zapCount = zapCount + 1

            if self:ShouldZapNow( ent, here ) then
                self:Zap( ent )
            end
        end
    end

    self:NextThink( CurTime() )

    return true
end

function ENT:Remove()
    -- noop
end
