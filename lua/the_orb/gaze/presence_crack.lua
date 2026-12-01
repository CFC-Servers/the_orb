local presence = TheOrbGaze.presence

presence.crack = presence.crack or {}

local crack = presence.crack
local frame = presence.frame
local paintVertex = TheOrbDraw.paintVertex

local Lerp = Lerp

local math_max = math.max
local math_min = math.min
local math_sin = math.sin
local math_cos = math.cos
local math_sqrt = math.sqrt
local math_Rand = math.Rand

local mesh_Begin = mesh.Begin
local mesh_End = mesh.End

local tau = math.pi * 2
local fullShade = 255

local crackSpreadShare = 0.6
local crackHairlineQuickness = 8
local crackGapLastOrder = 0.6
local crackLift = 1.05
local crackHairline = 0.02
local crackEdgeWidth = 0.005
local crackEdgeFaintest = 0.5
local crackEdgeHottest = 1
local crackShadedLip = 0.2
local crackJitter = 0.22
local crackNarrowest = 0.55
local crackWidest = 1.6
local crackRefinements = 2

local crackSpines = {
    {
        { x = -0.4, y = 0.66, left = 0, right = 0 },
        { x = -0.36, y = 0.48, left = 0.05, right = 0.04 },
        { x = -0.33, y = 0.3, left = 0.1, right = 0.07 },
        { x = -0.3, y = 0.12, left = 0.2, right = 0.16 },
        { x = -0.27, y = -0.04, left = 0.26, right = 0.2 },
        { x = -0.24, y = -0.2, left = 0.22, right = 0.18 },
        { x = -0.18, y = -0.36, left = 0.14, right = 0.12 },
        { x = -0.08, y = -0.52, left = 0.08, right = 0.09 },
        { x = 0.06, y = -0.64, left = 0.04, right = 0.05 },
        { x = 0.22, y = -0.7, left = 0, right = 0 },
    },
    {
        sproutsAt = 0.2,
        { x = -0.25, y = 0, left = 0.03, right = 0.03 },
        { x = 0.05, y = 0.12, left = 0.022, right = 0.018 },
        { x = 0.3, y = 0.2, left = 0.012, right = 0.012 },
        { x = 0.62, y = 0.3, left = 0, right = 0 },
    },
    {
        sproutsAt = 0.5,
        { x = 0.05, y = 0.12, left = 0.015, right = 0.015 },
        { x = 0.12, y = 0.38, left = 0.016, right = 0.012 },
        { x = 0.3, y = 0.52, left = 0.008, right = 0.008 },
        { x = 0.36, y = 0.72, left = 0, right = 0 },
    },
    {
        sproutsAt = 0.55,
        { x = 0.06, y = -0.64, left = 0.02, right = 0.02 },
        { x = 0.3, y = -0.6, left = 0.014, right = 0.012 },
        { x = 0.5, y = -0.52, left = 0.008, right = 0.008 },
        { x = 0.58, y = -0.38, left = 0, right = 0 },
    },
    {
        sproutsAt = 0.25,
        { x = -0.4, y = -0.12, left = 0.03, right = 0.03 },
        { x = -0.6, y = -0.22, left = 0.014, right = 0.014 },
        { x = -0.72, y = -0.4, left = 0, right = 0 },
    },
}

local shaftDepth = 8
local shaftMouthX = 0.6
local shaftMouthY = -0.55
local shaftMouthZ = 0
local shaftMouthHalf = 0.75
local shaftBottomY = -0.34
local shaftBottomZ = -0.12
local shaftGulfStart = 0.7
local shaftFadePower = 0.8
local shaftRevealOpenness = 0.3

local shaftWalls = {
    { fixedY = -1, fixedZ = 0, acrossY = 0, acrossZ = 1 },
    { fixedY = 0, fixedZ = -1, acrossY = 1, acrossZ = 0 },
    { fixedY = 1, fixedZ = 0, acrossY = 0, acrossZ = 1 },
    { fixedY = 0, fixedZ = 1, acrossY = 1, acrossZ = 0 },
}

local ringFaintest = 0.45
local ringShadeSteps = 4
local ringCount = 20
local ringCrowding = 0.1
local ringThickness = 0.016
local ringsPerSecond = 0.6
local ringBrightness = 0.8
local ringBreakEvery = 5

local railsPerWall = 13
local railPlaceJitter = 0.05
local railWidth = 0.008
local railFaintest = 0.45
local railBreakEarliest = 0.1
local railBreakLatest = 0.4
local railBreakShortest = 0.03
local railBreakLongest = 0.12
local railThinnest = 0.5
local railThickest = 1.7
local railDrift = 0.04

local straysPerWall = 6
local strayDeepest = 0.45
local strayShortest = 0.04
local strayLongest = 0.14
local straySmallestSlant = 0.15
local strayLargestSlant = 0.45

local emberSides = 14
local emberDepth = 0.94
local emberCoreRadius = 0.02
local emberGlowRadius = 0.1
local emberCoreEdgeShade = 0.55
local emberGlowEdgeShade = 0.2
local emberPulseRate = 0.4
local emberPulseDimming = 0.35
local emberPulseShrink = 0.2

local emberY = {}
local emberZ = {}
local railPieces = {}

local function buildEmber()
    local angleStep = tau / emberSides

    for i = 1, emberSides + 1 do
        emberY[i] = math_cos( i * angleStep )
        emberZ[i] = math_sin( i * angleStep )
    end
end

local function addMark( wall, from, to, acrossFrom, acrossTo )
    table.insert( railPieces, {
        wall = wall,
        from = from,
        to = to,
        acrossFrom = acrossFrom,
        acrossTo = acrossTo,
        width = railWidth * math_Rand( railThinnest, railThickest ),
        heat = math_Rand( railFaintest, 1 ),
    } )
end

local function addRail( wall, place )
    local isCorner = place == -1
    local jitter = isCorner and 0 or math_Rand( -railPlaceJitter, railPlaceJitter )
    local breakAt = math_Rand( railBreakEarliest, railBreakLatest )
    local breakEnd = breakAt + math_Rand( railBreakShortest, railBreakLongest )
    local across = place + jitter
    local drifted = across + math_Rand( -railDrift, railDrift )

    addMark( wall, 0, breakAt, across, across )
    addMark( wall, breakEnd, shaftGulfStart, drifted, drifted )
end

local function addStray( wall )
    local from = math_Rand( 0, strayDeepest )
    local to = from + math_Rand( strayShortest, strayLongest )
    local acrossFrom = math_Rand( -1, 1 )
    local slant = math_Rand( straySmallestSlant, strayLargestSlant )
    local acrossTo = acrossFrom > 0 and acrossFrom - slant or acrossFrom + slant

    addMark( wall, from, to, acrossFrom, acrossTo )
end

local function buildRails()
    for _, wall in ipairs( shaftWalls ) do
        for rail = 0, railsPerWall - 1 do
            addRail( wall, -1 + 2 * rail / railsPerWall )
        end

        for _ = 1, straysPerWall do
            addStray( wall )
        end
    end
end

---@class TheOrbGaze.CrackStrip
---@field count number
---@field y number[]
---@field z number[]
---@field perpY number[]
---@field perpZ number[]
---@field left number[]
---@field right number[]
---@field taper number[]
---@field heat number[]
---@field order number[] how late each point starts opening, from 0 to 1

---@type TheOrbGaze.CrackStrip[]
local crackStrips = {}
local crackQuadCount = 0

local function jaggedWidth( width )
    return width * math_Rand( crackNarrowest, crackWidest )
end

local function midpoint( from, to )
    local alongX = to.x - from.x
    local alongY = to.y - from.y
    local sideways = math_Rand( -crackJitter, crackJitter )

    return {
        x = ( from.x + to.x ) / 2 - alongY * sideways,
        y = ( from.y + to.y ) / 2 + alongX * sideways,
        left = jaggedWidth( ( from.left + to.left ) / 2 ),
        right = jaggedWidth( ( from.right + to.right ) / 2 ),
    }
end

local function roughened( spine )
    local points = {}

    for i, point in ipairs( spine ) do
        points[i] = {
            x = point.x,
            y = point.y,
            left = jaggedWidth( point.left ),
            right = jaggedWidth( point.right ),
        }
    end

    return points
end

local function refined( points )
    local finer = {}

    for i = 1, #points - 1 do
        table.insert( finer, points[i] )
        table.insert( finer, midpoint( points[i], points[i + 1] ) )
    end

    table.insert( finer, points[#points] )

    return finer
end

local function addStripPoint( strip, points, i )
    local point = points[i]
    local previous = points[math_max( i - 1, 1 )]
    local following = points[math_min( i + 1, #points )]
    local alongX = following.x - previous.x
    local alongY = following.y - previous.y
    local length = math_sqrt( alongX * alongX + alongY * alongY )
    local isOpen = point.left + point.right > 0

    strip.y[i] = point.x
    strip.z[i] = point.y
    strip.perpY[i] = -alongY / length
    strip.perpZ[i] = alongX / length
    strip.left[i] = point.left
    strip.right[i] = point.right
    strip.taper[i] = isOpen and 1 or 0
    strip.heat[i] = math_Rand( crackEdgeFaintest, crackEdgeHottest )
end

local function widestPoint( strip )
    local widest = 1

    for i = 2, strip.count do
        local width = strip.left[i] + strip.right[i]

        if width > strip.left[widest] + strip.right[widest] then widest = i end
    end

    return widest
end

local function orderOutwardFrom( strip, middle )
    local farthest = math_max( middle - 1, strip.count - middle )

    for i = 1, strip.count do
        strip.order[i] = math.abs( i - middle ) / farthest * crackGapLastOrder
    end
end

local function orderTowardTip( strip, sproutsAt )
    for i = 1, strip.count do
        strip.order[i] = Lerp( ( i - 1 ) / ( strip.count - 1 ), sproutsAt, 1 )
    end
end

local function orderOpening( strip, sproutsAt )
    if sproutsAt then
        orderTowardTip( strip, sproutsAt )
    else
        orderOutwardFrom( strip, widestPoint( strip ) )
    end
end

local function buildStrip( spine )
    local points = roughened( spine )

    for _ = 1, crackRefinements do
        points = refined( points )
    end

    ---@type TheOrbGaze.CrackStrip
    local strip = {
        count = #points,
        y = {},
        z = {},
        perpY = {},
        perpZ = {},
        left = {},
        right = {},
        taper = {},
        heat = {},
        order = {},
    }

    for i = 1, #points do
        addStripPoint( strip, points, i )
    end

    orderOpening( strip, spine.sproutsAt )

    return strip
end

local function buildStrips()
    for i, spine in ipairs( crackSpines ) do
        crackStrips[i] = buildStrip( spine )
        crackQuadCount = crackQuadCount + crackStrips[i].count - 1
    end
end

buildEmber()
buildRails()
buildStrips()

local function stripVertex( strip, i, side, edge, glow )
    local fullWidth = side > 0 and strip.left[i] or strip.right[i]
    local wait = strip.order[i] * crackSpreadShare
    local parted = math_max( ( frame.crackOpenness - wait ) / ( 1 - wait ), 0 )
    local split = math_min( parted * crackHairlineQuickness, 1 )
    local width = fullWidth * parted + ( crackHairline + edge ) * strip.taper[i] * split
    local reach = side * width
    local y = strip.y[i] + strip.perpY[i] * reach
    local z = strip.z[i] + strip.perpZ[i] * reach
    local x = math_sqrt( math_max( crackLift * crackLift - y * y - z * z, 0 ) )
    local lipShare = side > 0 and 1 or crackShadedLip

    paintVertex( x, y, z, glow * strip.heat[i] * lipShare, fullShade )
end

local function drawStrips( edge, glow )
    mesh_Begin( MATERIAL_QUADS, crackQuadCount )

    for _, strip in ipairs( crackStrips ) do
        for i = 1, strip.count - 1 do
            stripVertex( strip, i, 1, edge, glow )
            stripVertex( strip, i, -1, edge, glow )
            stripVertex( strip, i + 1, -1, edge, glow )
            stripVertex( strip, i + 1, 1, edge, glow )
        end
    end

    mesh_End()
end

local function shaftVertex( depth, wall, across, glow )
    local half = shaftMouthHalf * ( 1 - depth )
    local unitY = wall.fixedY + wall.acrossY * across
    local unitZ = wall.fixedZ + wall.acrossZ * across
    local x = Lerp( depth, shaftMouthX, -shaftDepth )
    local y = Lerp( depth, shaftMouthY, shaftBottomY ) + unitY * half
    local z = Lerp( depth, shaftMouthZ, shaftBottomZ ) + unitZ * half
    local nearness = math_max( 1 - depth / shaftGulfStart, 0 )

    paintVertex( x, y, z, glow * nearness ^ shaftFadePower, fullShade )
end

local function drawRing( place, number, glow )
    local depth = 1 - 1 / ( 1 + ringCrowding * place )
    local halfThickness = ringThickness * ( 1 - depth ) / 2
    local near = depth - halfThickness
    local far = depth + halfThickness

    for side, wall in ipairs( shaftWalls ) do
        local isBroken = ( number + side ) % ringBreakEvery == 0
        local shadeStep = ( number * 3 + side * 5 ) % ringShadeSteps
        local shade = Lerp( shadeStep / ( ringShadeSteps - 1 ), ringFaintest, 1 )
        local wallGlow = isBroken and 0 or glow * shade

        shaftVertex( near, wall, -1, wallGlow )
        shaftVertex( near, wall, 1, wallGlow )
        shaftVertex( far, wall, 1, wallGlow )
        shaftVertex( far, wall, -1, wallGlow )
    end
end

local function drawRings( glow )
    local scrolled = frame.now * ringsPerSecond
    local passed = math.floor( scrolled )
    local phase = scrolled - passed

    mesh_Begin( MATERIAL_QUADS, ringCount * #shaftWalls )

    for ring = 1, ringCount do
        drawRing( ring - phase, ring + passed, glow )
    end

    mesh_End()
end

local function drawRails( glow )
    mesh_Begin( MATERIAL_QUADS, #railPieces )

    for _, piece in ipairs( railPieces ) do
        local wall = piece.wall
        local width = piece.width
        local pieceGlow = glow * piece.heat

        shaftVertex( piece.from, wall, piece.acrossFrom - width, pieceGlow )
        shaftVertex( piece.from, wall, piece.acrossFrom + width, pieceGlow )
        shaftVertex( piece.to, wall, piece.acrossTo + width, pieceGlow )
        shaftVertex( piece.to, wall, piece.acrossTo - width, pieceGlow )
    end

    mesh_End()
end

local function emberVertex( i, radius, shade, alpha )
    local x = Lerp( emberDepth, shaftMouthX, -shaftDepth )
    local y = Lerp( emberDepth, shaftMouthY, shaftBottomY ) + emberY[i] * radius
    local z = Lerp( emberDepth, shaftMouthZ, shaftBottomZ ) + emberZ[i] * radius

    paintVertex( x, y, z, shade, alpha )
end

local function drawEmber( reveal )
    local pulse = 0.5 + 0.5 * math_sin( frame.now * emberPulseRate * tau )
    local heat = fullShade * reveal * ( 1 - emberPulseDimming * pulse )
    local size = 1 - emberPulseShrink * pulse
    local coreRadius = emberCoreRadius * size
    local glowRadius = emberGlowRadius * size
    local coreEdge = heat * emberCoreEdgeShade
    local glowEdge = heat * emberGlowEdgeShade

    mesh_Begin( MATERIAL_TRIANGLES, emberSides * 3 )

    for i = 1, emberSides do
        emberVertex( i, 0, heat, fullShade )
        emberVertex( i, coreRadius, coreEdge, fullShade )
        emberVertex( i + 1, coreRadius, coreEdge, fullShade )

        emberVertex( i, coreRadius, coreEdge, fullShade )
        emberVertex( i, glowRadius, glowEdge, 0 )
        emberVertex( i + 1, glowRadius, glowEdge, 0 )

        emberVertex( i, coreRadius, coreEdge, fullShade )
        emberVertex( i + 1, glowRadius, glowEdge, 0 )
        emberVertex( i + 1, coreRadius, coreEdge, fullShade )
    end

    mesh_End()
end

function crack.drawLips()
    drawStrips( crackEdgeWidth, fullShade * frame.flicker )
end

function crack.drawOpening()
    drawStrips( 0, 0 )
end

function crack.drawShaft()
    local reveal = math_min( frame.crackOpenness / shaftRevealOpenness, 1 )
    local glow = fullShade * reveal

    drawRings( glow * ringBrightness )
    drawRails( glow )
    drawEmber( reveal )
end
