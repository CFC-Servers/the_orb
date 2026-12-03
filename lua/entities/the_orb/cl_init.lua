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

function ENT:Draw(flags)
	local distance = self:GetPos():Distance(LocalPlayer():GetPos())
	if distance > 100 then
		distance = (distance / 100) / (2000 / 100)
	end

	local pulseSize = math.Clamp(distance, 1.2, 5)
	local pulseDuration = 0.5 * pulseSize

	local curTime = CurTime()
	local tbl = self:GetTable()
	local originalScale = self:GetModelScale()
	local nextPulse = tbl.nextPulse or curTime
	if curTime < nextPulse then
		tbl.currentPulseSize = Lerp(math.Clamp((curTime - tbl.lastPulse) / (tbl.endPulse - tbl.lastPulse), 0, 1), (tbl.lastPulseSize or originalScale), originalScale)
		self:SetModelScale(tbl.currentPulseSize, 0)
	else
		local newScale = originalScale * pulseSize
		self:SetModelScale(newScale, 0)
		self:EmitSound("the_orb/heartbeat.mp3", 75, 100, 1, CHAN_STATIC, 0, 1 / pulseSize)
		tbl.currentPulseSize = newScale
		tbl.nextPulse = nextPulse + math.random(2, 4) + (0.7 * math.pow(pulseSize, 1.1)) -- The further back you go- the slower it pulses!
		tbl.endPulse = nextPulse + pulseDuration
		tbl.lastPulse = curTime
		tbl.lastPulseSize = newScale
	end

	if tbl.lastPulse then
		local r, g, b = 255, 0, 0
		render.SetColorModulation(r / 255, g / 255, b / 255)
		render.SetBlend(1)
		render.SetBlend((tbl.currentPulseSize - originalScale) / (pulseSize - originalScale))
		self:DrawModel(flags)
		render.SetBlend(1)
		self:SetModelScale(originalScale, 0)
	end

	self:DrawModel(flags)
end