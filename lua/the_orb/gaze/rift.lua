include( "the_orb/gaze/rift_field.lua" )

---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.rift = gaze.rift or {}

local rift = gaze.rift
local field = gaze.riftField
local orbDraw = TheOrbDraw

local Lerp = Lerp
local EyePos = EyePos
local CurTime = CurTime
local EyeAngles = EyeAngles
local LocalPlayer = LocalPlayer

local math_max = math.max
local math_min = math.min
local math_sin = math.sin
local math_random = math.random

local mesh_Begin = mesh.Begin
local mesh_End = mesh.End
local mesh_Position = mesh.Position
local mesh_TexCoord = mesh.TexCoord
local mesh_AdvanceVertex = mesh.AdvanceVertex

local render_SetMaterial = render.SetMaterial
local render_DrawScreenQuad = render.DrawScreenQuad
local render_SetStencilEnable = render.SetStencilEnable
local render_DrawTextureToScreen = render.DrawTextureToScreen
local render_SetStencilFailOperation = render.SetStencilFailOperation
local render_SetStencilReferenceValue = render.SetStencilReferenceValue
local render_SetStencilCompareFunction = render.SetStencilCompareFunction

local surface_DrawRect = surface.DrawRect
local surface_SetDrawColor = surface.SetDrawColor

local fieldScale = field.scale
local alphaTestReference = field.alphaTestReference

local joltThresholds = { 0.08, 0.2, 0.31, 0.41, 0.5, 0.58, 0.65, gaze.lockProgress }
local collapseStep = #joltThresholds

local pacing = {
    power = 2,
    firstBurn = 0.002,
    lockBurn = 0.036,
    joltShare = 0.35,
    progressSpan = gaze.lockProgress - joltThresholds[1],
    surgeFrequency = 45,
    surgeSize = 0.018,
    dormantBurn = -0.015,
    collapsedBurn = 0.3,
    lurchSpeed = 0.3,
    rushSpeed = 1,
}

local jolts = {
    sounds = { "physics/concrete/concrete_break2.wav", "physics/concrete/concrete_break3.wav" },
    collapseSound = "physics/glass/glass_largesheet_break1.wav",
    soundLevel = 75,
    quietVolume = 0.15,
    basePitch = 115,
    pitchDropPerStep = 8,
    collapsePitch = 55,
    peakShake = 9.5,
    shakeFrequency = 40,
    shakeDuration = 0.15,
    faintFlare = 0.3,
}

local planeHalfHeights = 1.25
local largestOrbRadius = 0.35

local emberWidth = 0.0025
local charWidth = 0.005
local developWidth = 0.006
local emberLayer = 3
local firstRevealedLayer = 4

local burnLayers = {
    { reach = emberWidth + charWidth, darkness = 0.88 },
    { reach = emberWidth + charWidth * 0.45, darkness = 0.96 },
    { reach = emberWidth, darkness = 0 },
    { reach = 0, darkness = 0.8 },
    { reach = -developWidth, darkness = 0 },
}

local layerCount = #burnLayers

local ember = {
    restBrightness = 0.8,
    flickerSize = 0.12,
    flickerFastRate = 31,
    flickerSlowRate = 7.3,
    flareDuration = 0.2,
}

local edgeStrength = 0.02
local edgeStartProgress = 0.45
local edgeProgressSpan = gaze.lockProgress - edgeStartProgress
local edgeDormant = -( emberWidth + charWidth )

local planeHalfSize
local burnMat
local edgeMat
local isEdgePainted = false
local emberRed, emberGreen, emberBlue = 255, 0, 0
local burnShown = pacing.dormantBurn
local edgeShown = edgeDormant
local joltStep = 0
local joltedAt = 0
local joltFlare = 0
local lastProgress = 0

local function openPlane( orb, viewHalfHeight )
    planeHalfSize = viewHalfHeight * planeHalfHeights
    emberRed, emberGreen, emberBlue = orb:GetEnergyColor():Unpack()

    local orbRadius = math_min( orb:GetBallRadius() / planeHalfSize, largestOrbRadius )

    burnMat = field.paintPlane( orbRadius )
end

local planeCorners = { Vector(), Vector(), Vector(), Vector() }
local cornerRights = { -1, 1, 1, -1 }
local cornerUps = { 1, 1, -1, -1 }
local cornerTextureU = { 0, 1, 1, 0 }
local cornerTextureV = { 0, 0, 1, 1 }

local function placePlane( orb )
    local viewAngles = EyeAngles()
    local centerX, centerY, centerZ = orb:GetPos():Unpack()
    local rightX, rightY, rightZ = viewAngles:Right():Unpack()
    local upX, upY, upZ = viewAngles:Up():Unpack()

    for i = 1, #planeCorners do
        local right = cornerRights[i] * planeHalfSize
        local up = cornerUps[i] * planeHalfSize

        planeCorners[i]:SetUnpacked(
            centerX + rightX * right + upX * up,
            centerY + rightY * right + upY * up,
            centerZ + rightZ * right + upZ * up
        )
    end
end

local function drawPlane()
    mesh_Begin( MATERIAL_QUADS, 1 )

    for i = 1, #planeCorners do
        mesh_Position( planeCorners[i] )
        mesh_TexCoord( 0, cornerTextureU[i], cornerTextureV[i] )
        mesh_AdvanceVertex()
    end

    mesh_End()
end

local function startMarkingLayers()
    orbDraw.startStencil()

    render_SetStencilCompareFunction( STENCIL_NEVER )
    render_SetStencilFailOperation( STENCIL_REPLACE )
end

local function showBurnedBeyond( frontMat, burned )
    local cutoff = math_max( 1 - burned * fieldScale, alphaTestReference )

    frontMat:SetFloat( "$alpha", alphaTestReference / cutoff )
end

local function markLayer( layer, unitsPerHalfHeight, hasEdge )
    local reach = burnLayers[layer].reach

    render_SetStencilReferenceValue( layer )

    showBurnedBeyond( burnMat, burnShown + reach * unitsPerHalfHeight )
    render_SetMaterial( burnMat )
    drawPlane()

    if not hasEdge then return end

    showBurnedBeyond( edgeMat, edgeShown + reach )
    render_SetMaterial( edgeMat )
    render_DrawScreenQuad()
end

local function unmarkOrb( orb )
    render_SetStencilReferenceValue( 0 )
    orb:DrawModel()
end

local function drawLineWorldBehindFront( lineWorldRT )
    render_SetStencilFailOperation( STENCIL_KEEP )
    render_SetStencilReferenceValue( firstRevealedLayer )
    render_SetStencilCompareFunction( STENCIL_LESSEQUAL )
    render_DrawTextureToScreen( lineWorldRT )
end

local function emberBrightness()
    local now = CurTime()
    local flicker = orbDraw.flicker( now, ember.flickerFastRate, ember.flickerSlowRate, 0 )
    local resting = ember.restBrightness + ember.flickerSize * flicker
    local flare = joltFlare * orbDraw.pulse( now - joltedAt, 0, ember.flareDuration )

    return Lerp( flare, resting, 1 )
end

local function shadeLayer( layer )
    local brightness = layer == emberLayer and emberBrightness() or 0
    local opacity = layer == emberLayer and 1 or burnLayers[layer].darkness
    local red = emberRed * brightness
    local green = emberGreen * brightness
    local blue = emberBlue * brightness

    render_SetStencilReferenceValue( layer )

    surface_SetDrawColor( red, green, blue, 255 * opacity )
    surface_DrawRect( 0, 0, ScrW(), ScrH() )
end

local function shadeLayers()
    render_SetStencilCompareFunction( STENCIL_EQUAL )

    cam.Start2D()

    for layer = 1, layerCount - 1 do
        shadeLayer( layer )
    end

    cam.End2D()
end

local function stepAt( progress )
    local step = 0

    for i = 1, collapseStep do
        if progress >= joltThresholds[i] then step = i end
    end

    return step
end

local function jolt( step )
    local ply = LocalPlayer()
    local strength = ( step / collapseStep ) ^ pacing.power
    local pitch = jolts.basePitch - jolts.pitchDropPerStep * step
    local volume = Lerp( strength, jolts.quietVolume, 1 )
    local sound = jolts.sounds[math_random( #jolts.sounds )]
    local shake = jolts.peakShake * strength

    joltedAt = CurTime()
    joltFlare = Lerp( strength, jolts.faintFlare, 1 )

    ply:EmitSound( sound, jolts.soundLevel, pitch, volume )

    if step == collapseStep then
        ply:EmitSound( jolts.collapseSound, jolts.soundLevel, jolts.collapsePitch )
    end

    util.ScreenShake( ply:GetPos(), shake, jolts.shakeFrequency, jolts.shakeDuration, 0 )
end

local function burnAt( progress, step )
    if step == 0 then return pacing.dormantBurn end
    if step == collapseStep then return pacing.collapsedBurn end

    local sinceFirstJolt = progress - joltThresholds[1]
    local surge = math_sin( sinceFirstJolt * pacing.surgeFrequency ) * pacing.surgeSize
    local crawled = ( sinceFirstJolt + surge ) / pacing.progressSpan
    local jolted = step / collapseStep
    local paced = Lerp( pacing.joltShare, crawled, jolted )

    return Lerp( paced ^ pacing.power, pacing.firstBurn, pacing.lockBurn )
end

local function edgeBurnAt( progress )
    if progress < edgeStartProgress then return edgeDormant end

    local crept = ( progress - edgeStartProgress ) / edgeProgressSpan

    return edgeStrength * math_min( crept, 1 )
end

---@param progress number
function rift.update( progress )
    local step = stepAt( progress )
    local isReceding = progress < lastProgress
    local isRushing = isReceding or step == collapseStep

    if step > joltStep then jolt( step ) end

    joltStep = step
    lastProgress = progress

    local target = isReceding and pacing.dormantBurn or burnAt( progress, step )
    local speed = isRushing and pacing.rushSpeed or pacing.lurchSpeed
    local tickInterval = engine.TickInterval()
    local edgeCreep = math.Approach( edgeShown, edgeBurnAt( progress ), pacing.lurchSpeed * tickInterval )

    burnShown = math.Approach( burnShown, target, speed * tickInterval )
    edgeShown = isReceding and edgeDormant or edgeCreep
end

---@return boolean
function rift.isBurning()
    return burnShown > pacing.dormantBurn
end

---@return boolean hasCollapsed the line world covers the whole view
function rift.hasCollapsed()
    return burnShown >= pacing.collapsedBurn
end

---@param orb TheOrb
---@param lineWorldRT ITexture
---@param verticalTangent number half the view's height at a distance of one unit
function rift.draw( orb, lineWorldRT, verticalTangent )
    local distance = EyePos():Distance( orb:GetPos() )
    local viewHalfHeight = distance * verticalTangent
    local hasEdge = edgeShown > edgeDormant

    if not planeHalfSize then openPlane( orb, viewHalfHeight ) end

    if hasEdge and not isEdgePainted then
        edgeMat = field.paintEdge()
        isEdgePainted = true
    end

    local unitsPerHalfHeight = viewHalfHeight / planeHalfSize

    placePlane( orb )
    startMarkingLayers()

    for layer = 1, layerCount do
        markLayer( layer, unitsPerHalfHeight, hasEdge )
    end

    unmarkOrb( orb )
    drawLineWorldBehindFront( lineWorldRT )
    shadeLayers()

    render_SetStencilEnable( false )
end

function rift.close()
    planeHalfSize = nil
    isEdgePainted = false
    burnShown = pacing.dormantBurn
    edgeShown = edgeDormant
    joltStep = 0
    lastProgress = 0
end

-- render targets lose their contents when the resolution changes
hook.Add( "OnScreenSizeChanged", "TheOrb_RedrawRiftField", function()
    planeHalfSize = nil
    isEdgePainted = false
end )
