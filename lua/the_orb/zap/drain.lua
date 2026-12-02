---@class TheOrbZap
local fx = TheOrbZap

local math_max = math.max
local math_min = math.min
local math_Rand = math.Rand

local drainStart = 0.2
local drainEnd = 0.38
local drainSnap = 3
local drainStretch = 1.6
local drainDrift = 0.8
local drainMinScale = 0.02

local closureFlashDuration = 0.04
local closureFlashScale = 1.5

local dimStart = 0.05
local dimScale = 5
local dimEndScale = 0.6

local scorchReachScale = 1.5
local scorchCount = 5
local scorchSpreadScale = 0.6
local scorchDepth = 16

local inflowCount = 26
local inflowMinShell = 1.5
local inflowMaxShell = 2
local inflowMinTravel = 0.2
local inflowMaxTravel = 0.33
local inflowSize = 4
local inflowLength = 30

local smokeCount = 5
local smokeSpeed = 20
local smokeLift = Vector( 0, 0, 40 )
local smokeMinLife = 2
local smokeMaxLife = 3
local smokeStartScale = 0.6
local smokeEndScale = 2
local smokeAlpha = 170
local smokeAirResistance = 60

local ashCount = 8
local ashSpeed = 30
local ashGravity = Vector( 0, 0, -600 )
local ashMaxLife = 1.5
local ashSize = 3
local ashAlpha = 150
local ashBounce = 0.4

local ghostMat = Material( "models/XQM/LightLinesRed_tool" )
local ghostScale = Vector( 1, 1, 1 )
local down = Vector( 0, 0, -1 )

---@param zap TheOrbZap.Zap
function fx.startDrain( zap )
    local strikePoint = zap.endPos
    local radius = zap.targetRadius
    local color = zap.hotColor
    local emitter = ParticleEmitter( strikePoint )

    for _ = 1, inflowCount do
        local outward = VectorRand():GetNormalized()
        local distance = radius * math_Rand( inflowMinShell, inflowMaxShell )
        local travel = math_Rand( inflowMinTravel, inflowMaxTravel )
        local ember = emitter:Add( "effects/spark", strikePoint + outward * distance )

        if ember then
            ember:SetVelocity( outward * -distance / travel )
            ember:SetDieTime( travel )

            ember:SetColor( color.r, color.g, color.b )
            ember:SetStartAlpha( 255 )
            ember:SetEndAlpha( 255 )
            ember:SetStartSize( inflowSize )
            ember:SetEndSize( 0 )
            ember:SetStartLength( inflowLength )
            ember:SetEndLength( 0 )
        end
    end

    emitter:Finish()
end

local function scorchGround( zap )
    local radius = zap.targetRadius

    local tr = util.TraceLine( {
        start = zap.endPos,
        endpos = zap.endPos + down * radius * scorchReachScale,
        mask = MASK_SOLID_BRUSHONLY,
    } )

    if not tr.Hit then return end

    local normal = tr.HitNormal
    local inset = normal * scorchDepth

    for _ = 1, scorchCount do
        local offset = VectorRand() * radius * scorchSpreadScale
        local alongSurface = offset - normal * offset:Dot( normal )
        local center = tr.HitPos + alongSurface

        util.Decal( "Scorch", center + inset, center - inset )
    end
end

local function emitSmoke( zap )
    local origin = zap.endPos
    local radius = zap.targetRadius
    local emitter = ParticleEmitter( origin )

    for _ = 1, smokeCount do
        local puff = emitter:Add( "particle/particle_smokegrenade", origin )

        if puff then
            puff:SetVelocity( VectorRand() * smokeSpeed + smokeLift )
            puff:SetAirResistance( smokeAirResistance )
            puff:SetRoll( math_Rand( 0, 360 ) )
            puff:SetRollDelta( math_Rand( -1, 1 ) )

            puff:SetDieTime( math_Rand( smokeMinLife, smokeMaxLife ) )
            puff:SetColor( 0, 0, 0 )
            puff:SetStartAlpha( smokeAlpha )
            puff:SetEndAlpha( 0 )
            puff:SetStartSize( radius * smokeStartScale )
            puff:SetEndSize( radius * smokeEndScale )
        end
    end

    emitter:Finish()
end

local function emitAsh( zap )
    local origin = zap.endPos
    local color = zap.color
    local emitter = ParticleEmitter( origin )

    for _ = 1, ashCount do
        local fleck = emitter:Add( "effects/spark", origin )

        if fleck then
            fleck:SetVelocity( VectorRand() * ashSpeed )
            fleck:SetGravity( ashGravity )
            fleck:SetCollide( true )
            fleck:SetBounce( ashBounce )

            fleck:SetDieTime( math_Rand( ashMaxLife / 2, ashMaxLife ) )
            fleck:SetColor( color.r, color.g, color.b )
            fleck:SetStartAlpha( ashAlpha )
            fleck:SetEndAlpha( 0 )
            fleck:SetStartSize( ashSize )
            fleck:SetEndSize( 0 )
        end
    end

    emitter:Finish()
end

local function closeDrain( zap )
    zap.closed = true

    scorchGround( zap )
    emitSmoke( zap )
    emitAsh( zap )
end

local function drainedFraction( age )
    local elapsed = age - drainStart
    local duration = drainEnd - drainStart
    local progress = math.Clamp( elapsed / duration, 0, 1 )

    return progress ^ drainSnap
end

local function drawDim( zap, age )
    if age < dimStart or age >= drainEnd then return end

    local elapsed = age - dimStart
    local fadeDuration = drainStart - dimStart
    local fadeIn = math_min( 1, elapsed / fadeDuration )
    local remaining = 1 - fadeIn
    local easedIn = 1 - remaining * remaining

    local scale = Lerp( drainedFraction( age ), dimScale, dimEndScale )
    local size = zap.targetRadius * scale * easedIn

    fx.drawDarkSpot( zap.endPos, size, easedIn )
end

---@param zap TheOrbZap.Zap
---@param age number
local function drawDrainingGhost( zap, age )
    local ghost = zap.ghost
    if not ghost or age >= drainEnd then return end

    local drained = drainedFraction( age )
    local thickness = math_max( drainMinScale, 1 - drained )
    local driftTowardOrb = zap.direction * -zap.targetRadius * drainDrift * drained

    ghostScale.x = Lerp( drained, 1, drainStretch )
    ghostScale.y = thickness
    ghostScale.z = thickness

    local squeezeTowardBolt = Matrix()
    squeezeTowardBolt:Translate( zap.endPos + driftTowardOrb )
    squeezeTowardBolt:Rotate( zap.drainAngle )
    squeezeTowardBolt:Scale( ghostScale )

    fx.transformGhost( ghost, squeezeTowardBolt * zap.strikeToLocal )

    render.SuppressEngineLighting( true )
    render.MaterialOverride( ghostMat )
    fx.drawGhost( ghost )
    render.MaterialOverride()
    render.SuppressEngineLighting( false )
end

---@param zap TheOrbZap.Zap
---@param age number seconds since the strike
function fx.updateDrain( zap, age )
    if not zap.closed and age >= drainEnd then closeDrain( zap ) end
end

---@param zap TheOrbZap.Zap
---@param age number seconds since the strike
function fx.drawDrain( zap, age )
    local closureFlashSize = zap.targetRadius * closureFlashScale
    local sinceClosure = age - drainEnd

    drawDim( zap, age )
    drawDrainingGhost( zap, age )
    fx.drawFlashSprite( zap.endPos, closureFlashSize, sinceClosure, closureFlashDuration )
end
