---@class TheOrbZap
local fx = TheOrbZap

local math_max = math.max
local math_min = math.min
local math_Rand = math.Rand
local table_insert = table.insert
local table_remove = table.remove

local whiteDuration = 0.09
local obliterationDuration = 0.35

local dustCount = 70
local dustSpawnScale = 0.6
local dustMinSpeed = 60
local dustMaxSpeed = 300
local dustScatter = 90
local dustGravity = Vector( 0, 0, -60 )
local dustAirResistance = 80
local dustMinLife = 1.2
local dustMaxLife = 3
local dustMinSize = 14
local dustMaxSize = 40
local dustGrowth = 2.5
local dustAlpha = 235

local shadowReachScale = 2.5
local shadowMaxStretch = 0.8
local shadowLift = 0.5
local shadowHoldDuration = 12
local shadowFadeDuration = 6
local maxShadows = 16

local flatMat = Material( "models/debug/debugwhite" )
local down = Vector( 0, 0, -1 )
---@type { ghost: TheOrbZap.Ghost, created: number }[]
local shadows = {}

---@param zap TheOrbZap.Zap
function fx.startObliteration( zap )
    local origin = zap.endPos
    local spawnRadius = zap.targetRadius * dustSpawnScale
    local emitter = ParticleEmitter( origin )

    for _ = 1, dustCount do
        local mote = emitter:Add( "particle/particle_smokegrenade", origin + VectorRand() * spawnRadius )

        if mote then
            local speed = math_Rand( dustMinSpeed, dustMaxSpeed )
            local size = math_Rand( dustMinSize, dustMaxSize )

            mote:SetVelocity( zap.direction * speed + VectorRand() * dustScatter )
            mote:SetGravity( dustGravity )
            mote:SetAirResistance( dustAirResistance )
            mote:SetRoll( math_Rand( 0, 360 ) )

            mote:SetDieTime( math_Rand( dustMinLife, dustMaxLife ) )
            mote:SetColor( 0, 0, 0 )
            mote:SetStartAlpha( dustAlpha )
            mote:SetEndAlpha( 0 )
            mote:SetStartSize( size )
            mote:SetEndSize( size * dustGrowth )
        end
    end

    emitter:Finish()
end

local function drawFlatGhost( ghost, shade, opacity )
    render.SuppressEngineLighting( true )
    render.ResetModelLighting( shade, shade, shade )
    render.MaterialOverride( flatMat )
    render.SetBlend( opacity )

    fx.drawGhost( ghost )

    render.SetBlend( 1 )
    render.MaterialOverride()
    render.SuppressEngineLighting( false )
end

local function flatGroundProjection( groundHeight, lightDirection )
    local slideX = lightDirection.x / lightDirection.z
    local slideY = lightDirection.y / lightDirection.z
    local projection = Matrix()

    projection:SetField( 1, 3, -slideX )
    projection:SetField( 1, 4, slideX * groundHeight )
    projection:SetField( 2, 3, -slideY )
    projection:SetField( 2, 4, slideY * groundHeight )
    projection:SetField( 3, 3, 0 )
    projection:SetField( 3, 4, groundHeight )

    return projection
end

local function lightDirectionFromOrb( zap )
    local direction = zap.direction
    local away = Vector( direction.x, direction.y, 0 )
    local steepness = math_max( -direction.z, 0.01 )
    local stretch = math_min( away:Length() / steepness, shadowMaxStretch )

    away:Normalize()

    return Vector( away.x * stretch, away.y * stretch, -1 )
end

---@param zap TheOrbZap.Zap
---@param now number
local function leaveShadow( zap, now )
    local ghost = zap.ghost
    if not ghost then return end

    local tr = util.TraceLine( {
        start = zap.endPos,
        endpos = zap.endPos + down * zap.targetRadius * shadowReachScale,
        mask = MASK_SOLID_BRUSHONLY,
    } )

    if not tr.Hit then return end

    local groundHeight = tr.HitPos.z + shadowLift
    local projection = flatGroundProjection( groundHeight, lightDirectionFromOrb( zap ) )

    fx.transformGhost( ghost, projection )

    zap.ghost = nil
    table_insert( shadows, { ghost = ghost, created = now } )

    if #shadows > maxShadows then
        fx.removeGhost( table_remove( shadows, 1 ).ghost )
    end
end

local function finishObliteration( zap, now )
    zap.closed = true

    if zap.targetIsPlayer then leaveShadow( zap, now ) end
end

---@param zap TheOrbZap.Zap
---@param now number
---@param age number seconds since the strike
function fx.drawObliteration( zap, now, age )
    if age >= obliterationDuration then
        if not zap.closed then finishObliteration( zap, now ) end
        return
    end

    local ghost = zap.ghost
    if not ghost then return end

    local isWhiteHot = age < whiteDuration
    local charDuration = obliterationDuration - whiteDuration
    local charElapsed = age - whiteDuration
    local charred = math.Clamp( charElapsed / charDuration, 0, 1 )

    drawFlatGhost( ghost, isWhiteHot and 1 or 0, 1 - charred )
end

---@param now number
function fx.drawShadows( now )
    for index = #shadows, 1, -1 do
        local entry = shadows[index]
        local age = now - entry.created
        local fading = ( age - shadowHoldDuration ) / shadowFadeDuration

        if fading >= 1 then
            fx.removeGhost( entry.ghost )
            table_remove( shadows, index )
        else
            drawFlatGhost( entry.ghost, 0, 1 - math_max( 0, fading ) )
        end
    end
end
