local presence = TheOrbGaze.presence

presence.ring = presence.ring or {}

local ring = presence.ring
local frame = presence.frame
local orbDraw = TheOrbDraw
local paintVertex = orbDraw.paintVertex

local Lerp = Lerp

local math_max = math.max
local math_sin = math.sin
local math_cos = math.cos
local math_Rand = math.Rand

local mesh_Begin = mesh.Begin
local mesh_End = mesh.End

local render_SetMaterial = render.SetMaterial

local tau = math.pi * 2
local fullShade = 255

local dimSides = 64
local dimUnevenness = 0.3
local dimFaintest = 0.85
local dimDarkest = 1
local dimBreathRate = 0.25
local dimBreathSize = 0.08

local dimRings = {
    { radius = 0.9, darkness = 1 },
    { radius = 1.3, darkness = 0.95 },
    { radius = 2, darkness = 0.72 },
    { radius = 3.2, darkness = 0.46 },
    { radius = 5, darkness = 0.22 },
    { radius = 8, darkness = 0 },
}

local dimWaves = {
    { frequency = 2, weight = 0.5 },
    { frequency = 3, weight = 0.3 },
    { frequency = 7, weight = 0.2 },
}

local bedInnerRadius = 0.93

local rimSides = 120
local rimThickness = 0.035
local rimThinnest = 0.6
local rimFaintestShade = 0.6
local rimOuterShade = 0.7
local rimGlowReach = 0.16
local rimTightGlowShare = 0.3
local rimGlowShade = 0.65
local rimHazeShade = 0.18
local rimInnerGlowReach = 0.07
local rimInnerGlowShade = 0.4
local rimFaintestGlow = 0.65

local rimWaves = {
    { frequency = 1, weight = 0.3 },
    { frequency = 2, weight = 0.25 },
    { frequency = 5, weight = 0.2 },
    { frequency = 13, weight = 0.25 },
}

local flareCount = 12
local flareRestLength = 0.25
local flareSharpness = 6
local flareSmallestGrowth = 0.6
local flareShade = 0.9
local flareNarrowest = 0.008
local flareWidest = 0.022
local flareShortest = 0.12
local flareLongest = 0.4
local flareSlowestRate = 0.5
local flareFastestRate = 1.6

local dimMat = orbDraw.createPaintMaterial( "TheOrb_PresenceRingDim" )
local rimMat = orbDraw.createPaintMaterial( "TheOrb_PresenceRingRim" )

local glowMat = CreateMaterial( "TheOrb_PresenceRingGlow", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$additive"] = "1",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
    ["$nocull"] = "1",
} )

local dimMesh = Mesh()
local bedMesh = Mesh()
local rimMesh = Mesh()
local glowMesh = Mesh()
local flares = {}

local function randomPhases( waves )
    local phases = {}

    for i = 1, #waves do
        phases[i] = math_Rand( 0, tau )
    end

    return phases
end

local function waveSum( waves, phases, angle )
    local sum = 0

    for i, wave in ipairs( waves ) do
        sum = sum + wave.weight * math_sin( wave.frequency * angle + phases[i] )
    end

    return sum
end

local function discVertex( angle, radius, shade, alpha )
    paintVertex( 0, math_cos( angle ) * radius, math_sin( angle ) * radius, shade, alpha )
end

local function eachSide( sides, addSide )
    local angleStep = tau / sides

    for side = 1, sides do
        addSide( ( side - 1 ) * angleStep, side * angleStep )
    end
end

local function dimVertex( angle, dimRing, phases )
    local reach = 1 + dimUnevenness * waveSum( dimWaves, phases, angle )
    local radius = 1 + ( dimRing.radius - 1 ) * reach

    discVertex( angle, radius, 0, fullShade * dimRing.darkness )
end

local function buildDimMesh()
    local bandCount = #dimRings - 1
    local phases = randomPhases( dimWaves )

    mesh_Begin( dimMesh, MATERIAL_QUADS, dimSides * bandCount )

    eachSide( dimSides, function( fromAngle, toAngle )
        for band = 1, bandCount do
            dimVertex( fromAngle, dimRings[band], phases )
            dimVertex( fromAngle, dimRings[band + 1], phases )
            dimVertex( toAngle, dimRings[band + 1], phases )
            dimVertex( toAngle, dimRings[band], phases )
        end
    end )

    mesh_End()
end

local function buildBedMesh()
    mesh_Begin( bedMesh, MATERIAL_QUADS, dimSides )

    eachSide( dimSides, function( fromAngle, toAngle )
        discVertex( fromAngle, bedInnerRadius, 0, fullShade )
        discVertex( fromAngle, 1, 0, fullShade )
        discVertex( toAngle, 1, 0, fullShade )
        discVertex( toAngle, bedInnerRadius, 0, fullShade )
    end )

    mesh_End()
end

local rimPhases = randomPhases( rimWaves )

local function rimProfile( angle )
    local level = 0.5 + waveSum( rimWaves, rimPhases, angle )
    local heat = math.Clamp( level, 0, 1 )
    local shade = Lerp( heat, rimFaintestShade, 1 )
    local coreEdge = 1 + rimThickness * Lerp( heat, rimThinnest, 1 )
    local tightEdge = coreEdge + rimGlowReach * rimTightGlowShare * shade
    local hazeEdge = coreEdge + rimGlowReach * shade

    return shade, coreEdge, tightEdge, hazeEdge
end

local function addBand( fromAngle, toAngle, edges )
    local fromInner, fromInnerShade, fromOuter, fromOuterShade = edges( fromAngle )
    local toInner, toInnerShade, toOuter, toOuterShade = edges( toAngle )

    discVertex( fromAngle, fromInner, fullShade * fromInnerShade, fullShade )
    discVertex( fromAngle, fromOuter, fullShade * fromOuterShade, fullShade )
    discVertex( toAngle, toOuter, fullShade * toOuterShade, fullShade )
    discVertex( toAngle, toInner, fullShade * toInnerShade, fullShade )
end

local function coreEdges( angle )
    local shade, coreEdge = rimProfile( angle )

    return 1, shade, coreEdge, shade * rimOuterShade
end

local function tightGlowEdges( angle )
    local shade, coreEdge, tightEdge = rimProfile( angle )

    return coreEdge, shade * rimGlowShade, tightEdge, shade * rimHazeShade
end

local function hazeEdges( angle )
    local shade, _, tightEdge, hazeEdge = rimProfile( angle )

    return tightEdge, shade * rimHazeShade, hazeEdge, 0
end

local function innerGlowEdges( angle )
    local shade = rimProfile( angle )

    return 1 - rimInnerGlowReach, 0, 1, shade * rimInnerGlowShade
end

local function buildRimMesh()
    mesh_Begin( rimMesh, MATERIAL_QUADS, rimSides )

    eachSide( rimSides, function( fromAngle, toAngle )
        addBand( fromAngle, toAngle, coreEdges )
    end )

    mesh_End()
end

local function buildGlowMesh()
    mesh_Begin( glowMesh, MATERIAL_QUADS, rimSides * 3 )

    eachSide( rimSides, function( fromAngle, toAngle )
        addBand( fromAngle, toAngle, tightGlowEdges )
        addBand( fromAngle, toAngle, hazeEdges )
        addBand( fromAngle, toAngle, innerGlowEdges )
    end )

    mesh_End()
end

local function buildFlares()
    for i = 1, flareCount do
        local angle = math_Rand( 0, tau )
        local halfWidth = math_Rand( flareNarrowest, flareWidest )

        flares[i] = {
            leftY = math_cos( angle - halfWidth ),
            leftZ = math_sin( angle - halfWidth ),
            rightY = math_cos( angle + halfWidth ),
            rightZ = math_sin( angle + halfWidth ),
            tipY = math_cos( angle ),
            tipZ = math_sin( angle ),
            length = math_Rand( flareShortest, flareLongest ),
            rate = math_Rand( flareSlowestRate, flareFastestRate ) * tau,
            phase = math_Rand( 0, tau ),
        }
    end
end

buildDimMesh()
buildBedMesh()
buildRimMesh()
buildGlowMesh()
buildFlares()

local function drawFlare( flare, growth )
    local burst = math_max( math_sin( frame.now * flare.rate + flare.phase ), 0 ) ^ flareSharpness
    local length = flare.length * growth * Lerp( burst, flareRestLength, 1 )
    local tipRadius = 1 + length
    local shade = fullShade * flareShade

    paintVertex( 0, flare.leftY, flare.leftZ, shade, fullShade )
    paintVertex( 0, flare.tipY * tipRadius, flare.tipZ * tipRadius, 0, fullShade )
    paintVertex( 0, flare.rightY, flare.rightZ, shade, fullShade )
end

local function drawFlares()
    local growth = Lerp( frame.strength, flareSmallestGrowth, 1 )

    mesh_Begin( MATERIAL_TRIANGLES, flareCount )

    for i = 1, flareCount do
        drawFlare( flares[i], growth )
    end

    mesh_End()
end

function ring.drawDim()
    local breath = 0.5 + 0.5 * math_sin( frame.now * dimBreathRate * tau )
    local darkness = Lerp( frame.strength, dimFaintest, dimDarkest ) * frame.arrival

    dimMat:SetFloat( "$alpha", darkness * ( 1 - dimBreathSize * breath ) )
    render_SetMaterial( dimMat )
    dimMesh:Draw()

    dimMat:SetFloat( "$alpha", frame.arrival )
    render_SetMaterial( dimMat )
    bedMesh:Draw()
end

function ring.drawRim()
    local glow = Lerp( frame.strength, rimFaintestGlow, 1 ) * frame.arrival * frame.flicker

    rimMat:SetVector( "$color", frame.tint )
    rimMat:SetFloat( "$alpha", frame.arrival )
    render_SetMaterial( rimMat )
    rimMesh:Draw()

    glowMat:SetVector( "$color", frame.tint )
    glowMat:SetFloat( "$alpha", glow )
    render_SetMaterial( glowMat )
    glowMesh:Draw()
    drawFlares()
end
