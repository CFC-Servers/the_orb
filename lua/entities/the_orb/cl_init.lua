local IsValid = IsValid
local CurTime = CurTime
local DynamicLight = DynamicLight

local math_random = math.random
local sound_Play = sound.Play
local sound_PlayFile = sound.PlayFile

include( "shared.lua" )

---@class TheOrb
local ENT = ENT

ENT.ChargeDuration = 0.2
ENT.ChargeSound = "ambient/machines/thumper_hit.wav"
ENT.ChargeSoundLevel = 75

ENT.ThunderSoundCount = 3
ENT.ThunderVolume = 3
ENT.ThunderFullVolumeDistance = 600
ENT.ThunderMaxDistance = 8500

ENT.SparkSoundCount = 9
ENT.SparkSoundLevel = 75

ENT.LightOffset = Vector( 0, 0, 45 )
ENT.LightBrightness = 4
ENT.LightRadiusScale = 0.8
ENT.LightDuration = 0.75
ENT.LightDecay = 850

function ENT:PlayThunderSound( pos )
    local thunderIndex = math_random( 1, self.ThunderSoundCount )
    local thunderPath = "sound/the_orb/thunder-" .. thunderIndex .. ".mp3"

    sound_PlayFile( thunderPath, "3d", function( audio )
        if not IsValid( audio ) then return end
        if not IsValid( self ) then return end

        -- an unreferenced sound is garbage collected before it finishes
        timer.Simple( audio:GetLength(), function() audio:Stop() end )

        local awayFromOrb = pos - self:GetPos()

        audio:Set3DFadeDistance( self.ThunderFullVolumeDistance, self.ThunderMaxDistance )
        audio:SetVolume( self.ThunderVolume )
        audio:SetPos( pos, awayFromOrb )
        audio:Play()
    end )
end

function ENT:PlaySparkSound( pos )
    local sparkIndex = math_random( 1, self.SparkSoundCount )
    local sparkPath = "ambient/energy/zap" .. sparkIndex .. ".wav"

    sound_Play( sparkPath, pos, self.SparkSoundLevel )
end

function ENT:MakeFlash( pos )
    local light = DynamicLight( self:EntIndex() )
    if not light then return end

    local color = self:GetEnergyColor()

    light.Pos = pos + self.LightOffset
    light.r = color.x
    light.g = color.y
    light.b = color.z
    light.Brightness = self.LightBrightness
    light.Size = self:GetRadius() * self.LightRadiusScale
    light.DieTime = CurTime() + self.LightDuration
    light.Decay = self.LightDecay
end

function ENT:PlayStrike( target )
    local targetPos = target:GetPos()

    self:PlayThunderSound( targetPos )
    self:PlaySparkSound( targetPos )
    self:MakeFlash( targetPos )
end

function ENT:StartZap( target )
    self:EmitSound( self.ChargeSound, self.ChargeSoundLevel, 100, 1, CHAN_WEAPON )

    timer.Simple( self.ChargeDuration, function()
        if not IsValid( target ) then return end
        if not IsValid( self ) then return end

        self:PlayStrike( target )
    end )
end
