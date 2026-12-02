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
local shadowLayerCount = 8
local shadowEdgeSoftness = 1.6
local shadowGrainSize = 32
local shadowSootSize = 256

local flatMat = Material( "models/debug/debugwhite" )
local down = Vector( 0, 0, -1 )
local up = Vector( 0, 0, 1 )
---@type { ghost: TheOrbZap.Ghost, center: Vector, created: number }[]
local shadows = {}

local sootRepeats = shadowSootSize / shadowGrainSize
local sootScale = "scale " .. sootRepeats .. " " .. sootRepeats
local sootMat = CreateMaterial( "TheOrb_ShadowSoot", "UnlitGeneric", {
    ["$basetexture"] = "detail/noise_detail_01",
    ["$basetexturetransform"] = "center 0.5 0.5 " .. sootScale .. " rotate 0 translate 0 0",
    ["$vertexcolor"] = 1,
    ["$ignorez"] = 1,
    ["$nofog"] = 1,
} )

local sootColor = Color( 0, 0, 0 )
local layerEyePos = Vector()
local layerOffsets = {}

for layer = 1, shadowLayerCount do
    local angle = 2 * math.pi * layer / shadowLayerCount
    local offsetX = math.cos( angle ) * shadowEdgeSoftness
    local offsetY = math.sin( angle ) * shadowEdgeSoftness

    layerOffsets[layer] = Vector( offsetX, offsetY, 0 )
end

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

    local center = Vector( tr.HitPos.x, tr.HitPos.y, groundHeight )

    zap.ghost = nil
    table_insert( shadows, { ghost = ghost, center = center, created = now } )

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
function fx.updateObliteration( zap, now, age )
    if zap.closed or age < obliterationDuration then return end

    finishObliteration( zap, now )
end

---@param zap TheOrbZap.Zap
---@param age number seconds since the strike
function fx.drawObliteration( zap, age )
    if age >= obliterationDuration then return end

    local ghost = zap.ghost
    if not ghost then return end

    local isWhiteHot = age < whiteDuration
    local charDuration = obliterationDuration - whiteDuration
    local charElapsed = age - whiteDuration
    local charred = math.Clamp( charElapsed / charDuration, 0, 1 )

    drawFlatGhost( ghost, isWhiteHot and 1 or 0, 1 - charred )
end

local function markSilhouette( ghost, eyePos, offset )
    layerEyePos:Set( eyePos )
    layerEyePos:Add( offset )

    render.SetStencilCompareFunction( STENCIL_ALWAYS )
    render.SetStencilPassOperation( STENCIL_REPLACE )
    render.OverrideColorWriteEnable( true, false )

    cam.Start3D( layerEyePos )
    fx.drawGhost( ghost )
    cam.End3D()

    render.OverrideColorWriteEnable( false, false )
end

local function darkenSilhouette( center )
    render.SetStencilCompareFunction( STENCIL_EQUAL )
    render.SetStencilPassOperation( STENCIL_ZERO )

    render.SetMaterial( sootMat )
    render.DrawQuadEasy( center, up, shadowSootSize, shadowSootSize, sootColor, 0 )
end

local function drawSootShadow( entry, eyePos, opacity )
    local shade = 255 * opacity

    sootColor.r = shade
    sootColor.g = shade
    sootColor.b = shade

    for layer = 1, shadowLayerCount do
        markSilhouette( entry.ghost, eyePos, layerOffsets[layer] )
        darkenSilhouette( entry.center )
    end
end

local function startSootPass()
    TheOrbDraw.startStencil()
    render.SetStencilReferenceValue( 1 )

    render.MaterialOverride( flatMat )
    render.OverrideDepthEnable( true, false )
    render.OverrideBlend( true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD )
end

local function endSootPass()
    render.OverrideBlend( false )
    render.OverrideDepthEnable( false, false )
    render.MaterialOverride()

    render.SetStencilCompareFunction( STENCIL_ALWAYS )
    render.SetStencilPassOperation( STENCIL_KEEP )
    render.SetStencilEnable( false )
end

local function fadedFraction( entry, now )
    local age = now - entry.created
    local fading = ( age - shadowHoldDuration ) / shadowFadeDuration

    return math.Clamp( fading, 0, 1 )
end

---@param now number
function fx.removeFadedShadows( now )
    for index = #shadows, 1, -1 do
        local entry = shadows[index]

        if fadedFraction( entry, now ) >= 1 then
            fx.removeGhost( entry.ghost )
            table_remove( shadows, index )
        end
    end
end

---@param now number
function fx.drawShadows( now )
    if #shadows == 0 then return end
    if TheOrbGaze.lineWorld.isDrawing() then return end

    local eyePos = EyePos()

    startSootPass()

    for _, entry in ipairs( shadows ) do
        drawSootShadow( entry, eyePos, 1 - fadedFraction( entry, now ) )
    end

    endSootPass()
end
