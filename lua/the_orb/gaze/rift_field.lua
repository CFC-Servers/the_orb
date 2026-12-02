---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.riftField = gaze.riftField or {}

local field = gaze.riftField
local paintVertex = TheOrbDraw.paintVertex

local Lerp = Lerp

local math_max = math.max
local math_min = math.min
local math_sin = math.sin
local math_cos = math.cos
local math_sqrt = math.sqrt
local math_Rand = math.Rand
local math_random = math.random

local mesh_Begin = mesh.Begin
local mesh_End = mesh.End

local tau = math.pi * 2
local fullShade = 255

local edgeRoots = {
    count = 10,
    delayJitter = 0.012,
    depth = 0.7,
    attractorCount = 320,
    killDistance = 0.07,
    influenceRadius = 0.22,
}

local planeRoots = {
    count = 5,
    latestStart = 0.008,
    angleJitter = 0.3,
    turnsBetweenRoots = 2,
    reach = 0.9,
    attractorCandidates = 1500,
    nearKillDistance = 0.05,
    farKillDistance = 0.08,
    influenceRadius = 0.3,
}

local growth = {
    stepLength = 0.012,
    kink = math.rad( 6 ),
    turnShare = 0.35,
    waveSize = math.rad( 8 ),
    waveFrequency = 25,
    maxChildren = 2,
    maxRounds = 450,
    shortestForkPause = 0.002,
    longestForkPause = 0.008,
    hesitationChance = 0.035,
    shortestHesitation = 0.003,
    longestHesitation = 0.006,
    delayPerLength = 0.026,
    widthSlope = 3,
    capSides = 16,
}

local splinters = {
    chance = 0.01,
    minAngle = math.rad( 30 ),
    maxAngle = math.rad( 150 ),
    minReach = 4,
    maxReach = 8,
    tipMinReach = 3,
    tipMaxReach = 5,
    thornDrop = 0.08,
    thornTipShare = 0.3,
}

local probes = {
    fewest = 2,
    most = 3,
    fewestSteps = 3,
    mostSteps = 6,
    stepLength = 0.012,
    spread = math.rad( 70 ),
    curl = math.rad( 14 ),
    kink = math.rad( 10 ),
    capSides = 6,
}

local border = {
    start = 0.78,
    stop = 0.98,
    cornerRadius = 1.5,
    sides = 24,
}

local planeFieldSize = 2048
local edgeFieldSize = 1024
local fieldScale = 2

-- the engine rounds the reference to a multiple of 1 / 255
local alphaTestReference = 51 / 255

local valuesPerCorner = 3
local cornersPerTriangle = 3
local valuesPerTriangle = valuesPerCorner * cornersPerTriangle
local maxTrianglesPerMesh = 8000

field.scale = fieldScale
field.alphaTestReference = alphaTestReference

---@class TheOrbRift.Surface
---@field texture ITexture how late each texel burns, painted once per gaze
---@field front IMaterial shows the texture where the burn has already passed

---@return TheOrbRift.Surface
local function createSurface( textureName, frontName, size )
    local texture = GetRenderTargetEx(
        textureName .. "_" .. size, size, size,
        RT_SIZE_NO_CHANGE,
        MATERIAL_RT_DEPTH_NONE,
        0,
        0,
        IMAGE_FORMAT_RGBA16161616F
    )

    local front = CreateMaterial( frontName .. "_" .. size, "UnlitGeneric", {
        ["$basetexture"] = texture:GetName(),
        ["$alphatest"] = "1",
        ["$alphatestreference"] = tostring( alphaTestReference ),
        ["$nocull"] = "1",
    } )

    return { texture = texture, front = front }
end

---@type TheOrbRift.Surface?
local plane

---@type TheOrbRift.Surface?
local edge

local paintMat = TheOrbDraw.createPaintMaterial( "TheOrb_RiftFieldBrush" )

local cornerValues = {}
local cornerValueCount = 0
local paintAspect = 1
local paintSize = planeFieldSize

local function addCorner( x, y, value )
    cornerValues[cornerValueCount + 1] = x
    cornerValues[cornerValueCount + 2] = y
    cornerValues[cornerValueCount + 3] = value
    cornerValueCount = cornerValueCount + valuesPerCorner
end

local function addTriangle( x1, y1, value1, x2, y2, value2, x3, y3, value3 )
    addCorner( x1, y1, value1 )
    addCorner( x2, y2, value2 )
    addCorner( x3, y3, value3 )
end

local function texelAt( fieldCoordinate )
    return ( fieldCoordinate + 1 ) * paintSize / 2
end

local function drawTriangleBatch( firstTriangle, triangleCount )
    local firstValue = ( firstTriangle - 1 ) * valuesPerTriangle
    local lastCorner = triangleCount * cornersPerTriangle - 1

    mesh_Begin( MATERIAL_TRIANGLES, triangleCount )

    for corner = 0, lastCorner do
        local at = firstValue + corner * valuesPerCorner
        local x = cornerValues[at + 1] / paintAspect
        local value = math_min( cornerValues[at + 3], 1 )

        paintVertex( texelAt( x ), texelAt( cornerValues[at + 2] ), 0, fullShade, value * fullShade )
    end

    mesh_End()
end

local function blendQueuedTriangles( blendFunction )
    local triangleCount = cornerValueCount / valuesPerTriangle

    render.OverrideBlend( true, BLEND_ZERO, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ONE, blendFunction )

    for firstTriangle = 1, triangleCount, maxTrianglesPerMesh do
        local remaining = triangleCount - firstTriangle + 1

        drawTriangleBatch( firstTriangle, math_min( maxTrianglesPerMesh, remaining ) )
    end

    render.OverrideBlend( false )

    cornerValueCount = 0
end

local function rimPoint( x, y, angle, radius )
    return x + math_cos( angle ) * radius, y + math_sin( angle ) * radius
end

local function addCone( x, y, peak, radius, sides )
    local firstAngle = math_Rand( 0, tau )
    local angleStep = tau / sides
    local firstX, firstY = rimPoint( x, y, firstAngle, radius )
    local previousX, previousY = firstX, firstY

    for side = 1, sides - 1 do
        local rimX, rimY = rimPoint( x, y, firstAngle + side * angleStep, radius )

        addTriangle( x, y, peak, previousX, previousY, 0, rimX, rimY, 0 )
        previousX, previousY = rimX, rimY
    end

    addTriangle( x, y, peak, previousX, previousY, 0, firstX, firstY, 0 )
end

local function addRidgeSide( x1, y1, peak1, x2, y2, peak2, reachX, reachY )
    local footX1 = x1 + reachX * peak1
    local footY1 = y1 + reachY * peak1
    local footX2 = x2 + reachX * peak2
    local footY2 = y2 + reachY * peak2

    addTriangle( x1, y1, peak1, x2, y2, peak2, footX2, footY2, 0 )
    addTriangle( x1, y1, peak1, footX2, footY2, 0, footX1, footY1, 0 )
end

local function addRidge( x1, y1, peak1, x2, y2, peak2 )
    local alongX = x2 - x1
    local alongY = y2 - y1
    local length = math_sqrt( alongX * alongX + alongY * alongY )
    local reachPerPeak = 1 / ( length * fieldScale * growth.widthSlope )
    local reachX = -alongY * reachPerPeak
    local reachY = alongX * reachPerPeak

    addRidgeSide( x1, y1, peak1, x2, y2, peak2, reachX, reachY )
    addRidgeSide( x1, y1, peak1, x2, y2, peak2, -reachX, -reachY )
end

local function addSplinter( x, y, peak, angle, reach )
    local length = peak / fieldScale * reach
    local tipX = x + math_cos( angle ) * length
    local tipY = y + math_sin( angle ) * length

    addRidge( x, y, peak, tipX, tipY, 0 )
end

local function addThorn( x, y, peak, angle, reach )
    local drop = math_min( splinters.thornDrop, peak )
    local length = drop / fieldScale * reach
    local tipLength = length * ( 1 + splinters.thornTipShare )
    local aimX = math_cos( angle )
    local aimY = math_sin( angle )
    local midX = x + aimX * length
    local midY = y + aimY * length

    addRidge( x, y, peak, midX, midY, peak - drop )
    addRidge( midX, midY, peak - drop, x + aimX * tipLength, y + aimY * tipLength, 0 )
end

local function randomSide()
    return math_random( 2 ) == 1 and -1 or 1
end

local function addProbe( x, y, peak, heading, hesitation )
    local stepCount = math_random( probes.fewestSteps, probes.mostSteps )
    local peakDropPerStep = hesitation * fieldScale / stepCount
    local curl = math_Rand( -probes.curl, probes.curl )

    for _ = 1, stepCount do
        local nextPeak = peak - peakDropPerStep
        if nextPeak <= 0 then return end

        local nextX = x + math_cos( heading ) * probes.stepLength
        local nextY = y + math_sin( heading ) * probes.stepLength

        addRidge( x, y, peak, nextX, nextY, nextPeak )
        addCone( nextX, nextY, nextPeak, nextPeak / ( fieldScale * growth.widthSlope ), probes.capSides )

        x, y, peak = nextX, nextY, nextPeak
        heading = heading + curl + math_Rand( -probes.kink, probes.kink )
    end

    addSplinter( x, y, peak, heading, splinters.tipMinReach )
end

local function addProbes( x, y, peak, branchHeading, hesitation )
    for _ = 1, math_random( probes.fewest, probes.most ) do
        local heading = branchHeading + math_Rand( -probes.spread, probes.spread )

        addProbe( x, y, peak, heading, hesitation )
    end
end

---@class TheOrbRift.Tree nodes are stored parents first
---@field count number
---@field x number[]
---@field y number[]
---@field parent number[] 0 for a root
---@field childCount number[]
---@field lastChild number[]
---@field pathLength number[] distance along the branches from the root
---@field pause number[] burn spent waiting at forks and hesitations on the way from the root
---@field hesitation number[] burn a tip waits before reaching this node while it probes other directions
---@field rootDelay number[]
---@field heading number[]
---@field wavePhase number[]

---@class TheOrbRift.Attractors points the branch tips grow toward until a branch reaches them
---@field count number
---@field x number[]
---@field y number[]
---@field killDistance number[]
---@field nearest number[] the closest node
---@field nearestDistance number[]

---@return TheOrbRift.Tree
local function newTree()
    return {
        count = 0,
        x = {},
        y = {},
        parent = {},
        childCount = {},
        lastChild = {},
        pathLength = {},
        pause = {},
        hesitation = {},
        rootDelay = {},
        heading = {},
        wavePhase = {},
    }
end

---@return TheOrbRift.Attractors
local function newAttractors()
    return { count = 0, x = {}, y = {}, killDistance = {}, nearest = {}, nearestDistance = {} }
end

local function addNode( tree, x, y, parent )
    local node = tree.count + 1

    tree.count = node
    tree.x[node] = x
    tree.y[node] = y
    tree.parent[node] = parent
    tree.childCount[node] = 0

    return node
end

local function addRoot( tree, x, y, heading, rootDelay )
    local node = addNode( tree, x, y, 0 )

    tree.pathLength[node] = 0
    tree.rootDelay[node] = rootDelay
    tree.heading[node] = heading
    tree.wavePhase[node] = math_Rand( 0, tau )
end

local function addChild( tree, parent, x, y, heading )
    local node = addNode( tree, x, y, parent )

    tree.childCount[parent] = tree.childCount[parent] + 1
    tree.lastChild[parent] = node
    tree.pathLength[node] = tree.pathLength[parent] + growth.stepLength
    tree.rootDelay[node] = tree.rootDelay[parent]
    tree.heading[node] = heading
    tree.wavePhase[node] = tree.wavePhase[parent]
end

local function findLongestChildren( tree )
    local lengthBelow = {}
    local longestChild = {}

    for node = tree.count, 1, -1 do
        local parent = tree.parent[node]
        local lengthThroughNode = ( lengthBelow[node] or 0 ) + growth.stepLength
        local isLongest = parent ~= 0 and lengthThroughNode > ( lengthBelow[parent] or 0 )

        if isLongest then
            lengthBelow[parent] = lengthThroughNode
            longestChild[parent] = node
        end
    end

    return longestChild
end

local function pauseSideBranches( tree )
    local longestChild = findLongestChildren( tree )

    for node = 1, tree.count do
        local parent = tree.parent[node]
        local continuesParent = parent == 0 or longestChild[parent] == node
        local pauseBefore = parent == 0 and 0 or tree.pause[parent]
        local forkPause = math_Rand( growth.shortestForkPause, growth.longestForkPause )
        local hesitates = math_random() < growth.hesitationChance
        local hesitation = hesitates and math_Rand( growth.shortestHesitation, growth.longestHesitation ) or 0

        tree.hesitation[node] = hesitation
        tree.pause[node] = pauseBefore + ( continuesParent and 0 or forkPause ) + hesitation
    end
end

local function addAttractor( attractors, x, y, killDistance )
    local attractor = attractors.count + 1

    attractors.count = attractor
    attractors.x[attractor] = x
    attractors.y[attractor] = y
    attractors.killDistance[attractor] = killDistance
    attractors.nearest[attractor] = 0
    attractors.nearestDistance[attractor] = math.huge
end

local function claimNearestNode( attractors, attractor, tree, firstNewNode )
    local x = attractors.x[attractor]
    local y = attractors.y[attractor]
    local nodeX = tree.x
    local nodeY = tree.y
    local nearest = attractors.nearest[attractor]
    local nearestDistance = attractors.nearestDistance[attractor]

    for node = firstNewNode, tree.count do
        local offsetX = nodeX[node] - x
        local offsetY = nodeY[node] - y
        local distance = math_sqrt( offsetX * offsetX + offsetY * offsetY )

        if distance < nearestDistance then
            nearest = node
            nearestDistance = distance
        end
    end

    attractors.nearest[attractor] = nearest
    attractors.nearestDistance[attractor] = nearestDistance
end

local function moveAttractor( attractors, from, to )
    attractors.x[to] = attractors.x[from]
    attractors.y[to] = attractors.y[from]
    attractors.killDistance[to] = attractors.killDistance[from]
    attractors.nearest[to] = attractors.nearest[from]
    attractors.nearestDistance[to] = attractors.nearestDistance[from]
end

local function dropReachedAttractors( attractors )
    local kept = 0

    for attractor = 1, attractors.count do
        local isUnreached = attractors.nearestDistance[attractor] >= attractors.killDistance[attractor]

        if isUnreached then
            kept = kept + 1
            moveAttractor( attractors, attractor, kept )
        end
    end

    attractors.count = kept
end

local function pullNodes( attractors, tree, influenceRadius, pullX, pullY )
    for attractor = 1, attractors.count do
        local distance = attractors.nearestDistance[attractor]

        if distance < influenceRadius then
            local node = attractors.nearest[attractor]
            local towardX = ( attractors.x[attractor] - tree.x[node] ) / distance
            local towardY = ( attractors.y[attractor] - tree.y[node] ) / distance

            pullX[node] = ( pullX[node] or 0 ) + towardX
            pullY[node] = ( pullY[node] or 0 ) + towardY
        end
    end
end

local function isNearLastChild( tree, node, x, y )
    local lastChild = tree.lastChild[node]
    if not lastChild then return false end

    local offsetX = tree.x[lastChild] - x
    local offsetY = tree.y[lastChild] - y
    local distance = math_sqrt( offsetX * offsetX + offsetY * offsetY )

    return distance < growth.stepLength / 2
end

local function sproutNode( tree, node, pullX, pullY )
    local hasNoPull = pullX == 0 and pullY == 0
    if hasNoPull then return end
    if tree.childCount[node] >= growth.maxChildren then return end

    local comingFrom = tree.heading[node]
    local turnTowardPull = math.AngleDifference( math.deg( math.atan2( pullY, pullX ) ), math.deg( comingFrom ) )
    local wave = math_sin( tree.pathLength[node] * growth.waveFrequency + tree.wavePhase[node] )
    local kink = math_Rand( -growth.kink, growth.kink )
    local heading = comingFrom + math.rad( turnTowardPull ) * growth.turnShare + wave * growth.waveSize + kink
    local x = tree.x[node] + math_cos( heading ) * growth.stepLength
    local y = tree.y[node] + math_sin( heading ) * growth.stepLength

    if isNearLastChild( tree, node, x, y ) then return end

    addChild( tree, node, x, y, heading )
end

local function growTowardAttractors( tree, attractors, influenceRadius )
    local firstNewNode = 1

    for _ = 1, growth.maxRounds do
        for attractor = 1, attractors.count do
            claimNearestNode( attractors, attractor, tree, firstNewNode )
        end

        dropReachedAttractors( attractors )

        local nodeCount = tree.count
        local pullX = {}
        local pullY = {}

        pullNodes( attractors, tree, influenceRadius, pullX, pullY )

        for node = 1, nodeCount do
            if pullX[node] then sproutNode( tree, node, pullX[node], pullY[node] ) end
        end

        if tree.count == nodeCount then return end

        firstNewNode = nodeCount + 1
    end
end

local function peakAt( tree, node )
    local lengthDelay = growth.delayPerLength * tree.pathLength[node]
    local delay = tree.rootDelay[node] + lengthDelay + tree.pause[node]

    return math_max( 0, 1 - delay * fieldScale )
end

local function addJoint( tree, node, from, peak )
    local x = tree.x[node]
    local y = tree.y[node]
    local fromX = tree.x[from]
    local fromY = tree.y[from]
    local heading = math.atan2( y - fromY, x - fromX )
    local isTip = tree.childCount[node] == 0

    addRidge( fromX, fromY, peakAt( tree, from ), x, y, peak )
    addCone( x, y, peak, peak / ( fieldScale * growth.widthSlope ), growth.capSides )

    if isTip then
        addSplinter( x, y, peak, heading, math_Rand( splinters.tipMinReach, splinters.tipMaxReach ) )
        return
    end

    local hesitation = tree.hesitation[node]
    if hesitation > 0 then addProbes( fromX, fromY, peakAt( tree, from ), heading, hesitation ) end

    if math_random() > splinters.chance then return end

    local angle = heading + randomSide() * math_Rand( splinters.minAngle, splinters.maxAngle )

    addThorn( x, y, peak, angle, math_Rand( splinters.minReach, splinters.maxReach ) )
end

local function addTree( tree )
    pauseSideBranches( tree )

    for node = 1, tree.count do
        local parent = tree.parent[node]
        local peak = peakAt( tree, node )

        if parent ~= 0 and peak > 0 then addJoint( tree, node, parent, peak ) end
    end
end

local function scatterPlaneAttractors( attractors, orbRadius )
    local reach = planeRoots.reach

    for _ = 1, planeRoots.attractorCandidates do
        local angle = math_Rand( 0, tau )
        local radius = reach * math_sqrt( math_random() )
        local killDistance = Lerp( radius / reach, planeRoots.nearKillDistance, planeRoots.farKillDistance )
        local densityShare = planeRoots.nearKillDistance / killDistance
        local isKept = radius > orbRadius and math_random() < densityShare * densityShare

        if isKept then
            addAttractor( attractors, math_cos( angle ) * radius, math_sin( angle ) * radius, killDistance )
        end
    end
end

local function paintPlaneShapes( orbRadius )
    local tree = newTree()
    local attractors = newAttractors()
    local firstAngle = math_Rand( 0, tau )
    local angleStep = tau / planeRoots.count

    for root = 1, planeRoots.count do
        local turn = root + math_Rand( -planeRoots.angleJitter, planeRoots.angleJitter )
        local angle = firstAngle + turn * angleStep * planeRoots.turnsBetweenRoots
        local x = math_cos( angle ) * orbRadius
        local y = math_sin( angle ) * orbRadius

        addRoot( tree, x, y, angle, math_Rand( 0, planeRoots.latestStart ) )
    end

    scatterPlaneAttractors( attractors, orbRadius )
    growTowardAttractors( tree, attractors, planeRoots.influenceRadius )

    addTree( tree )
    blendQueuedTriangles( BLENDFUNC_MAX )
end

local function addRingSlice( fromAngle, toAngle, innerRadius, innerValue, outerRadius, outerValue )
    local fromX = math_cos( fromAngle )
    local fromY = math_sin( fromAngle )
    local toX = math_cos( toAngle )
    local toY = math_sin( toAngle )

    addTriangle(
        fromX * innerRadius, fromY * innerRadius, innerValue,
        fromX * outerRadius, fromY * outerRadius, outerValue,
        toX * outerRadius, toY * outerRadius, outerValue
    )

    addTriangle(
        fromX * innerRadius, fromY * innerRadius, innerValue,
        toX * outerRadius, toY * outerRadius, outerValue,
        toX * innerRadius, toY * innerRadius, innerValue
    )
end

local function paintPlaneBorder()
    local angleStep = tau / border.sides

    for side = 1, border.sides do
        local fromAngle = ( side - 1 ) * angleStep
        local toAngle = side * angleStep

        addRingSlice( fromAngle, toAngle, border.start, 0, border.stop, 1 )
        addRingSlice( fromAngle, toAngle, border.stop, 1, border.cornerRadius, 1 )
    end

    blendQueuedTriangles( BLENDFUNC_REVERSE_SUBTRACT )
end

local function screenBorderPoint( aspect, depth )
    local along = math_Rand( 0, 2 * aspect + 2 )
    local side = randomSide()
    local isOnHorizontalEdge = along < 2 * aspect

    if isOnHorizontalEdge then return along - aspect, side * ( 1 - depth ) end

    return side * ( aspect - depth ), along - 2 * aspect - 1
end

local function paintEdgeShapes( aspect )
    local tree = newTree()
    local attractors = newAttractors()

    for _ = 1, edgeRoots.count do
        local x, y = screenBorderPoint( aspect, 0 )
        local towardCenter = math.atan2( -y, -x )

        addRoot( tree, x, y, towardCenter, math_Rand( 0, edgeRoots.delayJitter ) )
    end

    for _ = 1, edgeRoots.attractorCount do
        local x, y = screenBorderPoint( aspect, math_Rand( 0, edgeRoots.depth ) )

        addAttractor( attractors, x, y, edgeRoots.killDistance )
    end

    growTowardAttractors( tree, attractors, edgeRoots.influenceRadius )

    addTree( tree )
    blendQueuedTriangles( BLENDFUNC_MAX )
end

local function startPainting( texture, aspect )
    paintAspect = aspect
    paintSize = texture:Width()

    render.PushRenderTarget( texture )
    render.OverrideAlphaWriteEnable( true, true )
    render.Clear( 0, 0, 0, 0 )

    cam.Start2D()
    render.SetMaterial( paintMat )
end

local function stopPainting()
    cam.End2D()

    render.OverrideAlphaWriteEnable( false )
    render.PopRenderTarget()
end

---@param orbRadius number in plane half sizes
---@return IMaterial front
function field.paintPlane( orbRadius )
    plane = plane or createSurface( "the_orb_rift_field", "TheOrb_RiftPlaneFront", planeFieldSize )

    startPainting( plane.texture, 1 )
    paintPlaneShapes( orbRadius )
    paintPlaneBorder()
    stopPainting()

    return plane.front
end

---@return IMaterial front
function field.paintEdge()
    local aspect = ScrW() / ScrH()

    edge = edge or createSurface( "the_orb_rift_edge_field", "TheOrb_RiftScreenEdgeFront", edgeFieldSize )

    startPainting( edge.texture, aspect )
    paintEdgeShapes( aspect )
    stopPainting()

    return edge.front
end
