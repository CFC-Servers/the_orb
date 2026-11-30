local IsValid = IsValid
local CurTime = CurTime
local DynamicLight = DynamicLight

local math_random = math.random
local sound_Play = sound.Play
local sound_PlayFile = sound.PlayFile

include( "shared.lua" )

ENT.EmitOnZap = "ambient/machines/thumper_hit.wav"
ENT.LightOffset = Vector( 0, 0, 45 )
ENT.ChargeDuration = 0.2

function ENT:PlayThunderSound( pos )
    local thunderIndex = math_random( 1, 3 )
    local thunderPath = "sound/the_orb/thunder-" .. thunderIndex .. ".mp3"

    sound_PlayFile( thunderPath, "3d", function( audio )
        if not IsValid( audio ) then return end
        if not IsValid( self ) then return end

        -- an unreferenced sound is garbage collected before it finishes
        timer.Simple( audio:GetLength(), function() audio:Stop() end )

        audio:Set3DFadeDistance( 600, 8500 )
        audio:SetVolume( 3 )
        audio:SetPos( pos, pos - self:GetPos() )
        audio:Play()
    end )
end

function ENT:PlaySparkSound( pos )
    local sparkIndex = math_random( 1, 9 )
    local zapPath = "ambient/energy/zap" .. sparkIndex .. ".wav"
    sound_Play( zapPath, pos, 75, 100, 1 )
end

function ENT:MakeFlash( pos )
    local light = DynamicLight( self:EntIndex() )
    if not light then return end

    light.Pos = pos + self.LightOffset

    local col = self:GetEnergyColor()
    light.r = col[1]
    light.g = col[2]
    light.b = col[3]
    light.Brightness = 4
    light.Size = self:GetRadius() * 0.8
    light.DieTime = CurTime() + 0.75
    light.Decay = 850
end

function ENT:Zap( target )
    if not IsValid( target ) then return end
    if not IsValid( self ) then return end

    local targetPos = target:GetPos()
    self:PlayThunderSound( targetPos )
    self:PlaySparkSound( targetPos )
    self:MakeFlash( targetPos )
end

function ENT:StartZap( target )
    self:EmitSound( self.EmitOnZap, 75, 100, 1, CHAN_WEAPON )
    timer.Simple( self.ChargeDuration, function()
        if not IsValid( target ) then return end
        if not IsValid( self ) then return end
        self:Zap( target )
    end )
end
