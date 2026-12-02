---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.presence = gaze.presence or {}

local presence = gaze.presence
local orbDraw = TheOrbDraw
local paintVertex = orbDraw.paintVertex

local Lerp = Lerp
local EyePos = EyePos
local CurTime = CurTime

local math_min = math.min
local math_sin = math.sin
local math_cos = math.cos
local math_sqrt = math.sqrt

local mesh_Begin = mesh.Begin
local mesh_End = mesh.End

local cam_IgnoreZ = cam.IgnoreZ
local cam_PopModelMatrix = cam.PopModelMatrix
local cam_PushModelMatrix = cam.PushModelMatrix

local render_SetMaterial = render.SetMaterial
local render_SetStencilEnable = render.SetStencilEnable
local render_SetStencilFailOperation = render.SetStencilFailOperation
local render_SetStencilPassOperation = render.SetStencilPassOperation
local render_SetStencilReferenceValue = render.SetStencilReferenceValue
local render_SetStencilCompareFunction = render.SetStencilCompareFunction

local fullShade = 255
local closestViewRadii = 1.2
local idleArrival = 0.3

local orbMark = 1
local crackMark = 2

local eclipseFaintest = 0.85
local eclipsePower = 0.5
local eclipseCover = 1.1
local eclipseLift = 1

local gloomReach = 4000
local gloomDarkest = 0.55
local gloomPower = 1.5

local warpReach = 4.5
local warpAmount = 0.035

local glowRestBrightness = 0.85
local glowFlickerSize = 0.15
local glowFlickerFastRate = 29
local glowFlickerSlowRate = 6.7

local spikeRoot = 0.92
local spikeSmallestGrowth = 0.7
local spikeFlickerSize = 0.12
local spikeFlickerFastRate = 23
local spikeFlickerSlowRate = 6.1
local spikePhaseStep = 2.4
local spikeEdgeWiden = 1.3
local spikeEdgeExtraLength = 0.05
local spikeEdgeBrightness = 0.45

local spikes = {
    { angle = 97, lean = -3, length = 0.2, width = 0.022 },
    { angle = 84, lean = 2, length = 0.46, width = 0.034 },
    { angle = 22, lean = 4, length = 0.3, width = 0.026 },
    { angle = -48, lean = -5, length = 0.24, width = 0.03 },
    { angle = -57, lean = 1, length = 0.4, width = 0.024 },
    { angle = -112, lean = -2, length = 0.34, width = 0.032 },
    { angle = 168, lean = 3, length = 0.28, width = 0.026 },
}

local crackOpeningDuration = 1
local crackEasePower = 2

local paintMat = orbDraw.createPaintMaterial( "TheOrb_PresenceOrbPaint" )
local warpMat = orbDraw.createWarpMaterial( "TheOrb_PresenceOrbWarp", "effects/strider_pinch" )

---@class TheOrbGaze.PresenceFrame
---@field now number
---@field flicker number brightness of the orb's glow
---@field strength number rises from 0 to 1 until the gaze locks
---@field arrival number rests at a faint level and rises to 1 over the first moments of a gaze
---@field tint Vector the orb's energy color, from 0 to 1 per channel
---@field crackOpenness number? from 0 to 1 once the crack has started to open
---@field showsThroughWalls boolean?
presence.frame = presence.frame or { now = 0, flicker = 0, strength = 0, arrival = 0, tint = Vector() }

include( "the_orb/gaze/presence_ring.lua" )
include( "the_orb/gaze/presence_crack.lua" )

local ring = presence.ring
local crack = presence.crack
local frame = presence.frame

local spikeCount = #spikes

local function spikeRootPoint( angle, halfWidth )
    local tangentY = -math_sin( angle ) * halfWidth
    local tangentZ = math_cos( angle ) * halfWidth

    return math_cos( angle ) * spikeRoot + tangentY, math_sin( angle ) * spikeRoot + tangentZ
end

for i, spike in ipairs( spikes ) do
    local angle = math.rad( spike.angle )
    local tipAngle = math.rad( spike.angle + spike.lean )
    local edgeWidth = spike.width * spikeEdgeWiden

    spike.leftY, spike.leftZ = spikeRootPoint( angle, spike.width )
    spike.rightY, spike.rightZ = spikeRootPoint( angle, -spike.width )
    spike.edgeLeftY, spike.edgeLeftZ = spikeRootPoint( angle, edgeWidth )
    spike.edgeRightY, spike.edgeRightZ = spikeRootPoint( angle, -edgeWidth )
    spike.tipY = math_cos( tipAngle )
    spike.tipZ = math_sin( tipAngle )
    spike.phase = i * spikePhaseStep
end

local discMatrix = Matrix()
local anchorMatrix = Matrix()
local matrixScale = Vector()
local toEye = Vector()

---@type Angle?
local anchorAngle

local function placeMatrix( matrix, pos, angle, scale )
    matrixScale:SetUnpacked( scale, scale, scale )

    matrix:Identity()
    matrix:Translate( pos )
    matrix:Rotate( angle )
    matrix:Scale( matrixScale )
end

local function faceDiscToEye( orbPos, radius, distance )
    local tangentLength = math_sqrt( distance * distance - radius * radius )
    local silhouetteRadius = radius * distance / tangentLength

    placeMatrix( discMatrix, orbPos, toEye:Angle(), silhouetteRadius )

    return silhouetteRadius
end

local function startFrame( orb, progress )
    local now = CurTime()
    local flicker = orbDraw.flicker( now, glowFlickerFastRate, glowFlickerSlowRate, 0 )

    frame.now = now
    frame.flicker = glowRestBrightness + glowFlickerSize * flicker
    frame.strength = math_min( progress / gaze.lockProgress, 1 )
    frame.arrival = Lerp( math_min( progress / gaze.arrivalProgress, 1 ), idleArrival, 1 )
    frame.showsThroughWalls = progress > 0

    frame.tint:Set( orb:GetEnergyColor() )
    frame.tint:Div( fullShade )

    paintMat:SetVector( "$color", frame.tint )
end

local function crackOpennessAt( progress )
    local opensAt = gaze.intensifyProgress

    if progress <= opensAt then
        anchorAngle = nil
        return
    end

    local openingSpan = crackOpeningDuration / gaze.riseDuration
    local opened = math_min( ( progress - opensAt ) / openingSpan, 1 )

    anchorAngle = anchorAngle or toEye:Angle()

    return opened ^ crackEasePower
end

local function markOrb( orb )
    render_SetStencilReferenceValue( orbMark )
    render_SetStencilCompareFunction( STENCIL_NEVER )
    render_SetStencilFailOperation( STENCIL_REPLACE )

    orb:DrawModel()

    render_SetStencilFailOperation( STENCIL_KEEP )
end

local function drawWarp( orbPos, silhouetteRadius )
    if frame.strength <= 0 then return end

    local size = silhouetteRadius * warpReach * 2

    render.UpdateRefractTexture()
    orbDraw.drawWarp( warpMat, orbPos, size, warpAmount * frame.strength )
end

local function drawSpike( spike, growth, edgeGlow )
    local flicker = orbDraw.flicker( frame.now, spikeFlickerFastRate, spikeFlickerSlowRate, spike.phase )
    local length = spike.length * growth * ( 1 + spikeFlickerSize * flicker )
    local tipRadius = 1 + length
    local edgeTipRadius = tipRadius + spike.length * spikeEdgeExtraLength
    local tipY = spike.tipY
    local tipZ = spike.tipZ

    paintVertex( 0, spike.edgeLeftY, spike.edgeLeftZ, edgeGlow, fullShade )
    paintVertex( 0, tipY * edgeTipRadius, tipZ * edgeTipRadius, edgeGlow, fullShade )
    paintVertex( 0, spike.edgeRightY, spike.edgeRightZ, edgeGlow, fullShade )

    paintVertex( 0, spike.leftY, spike.leftZ, 0, fullShade )
    paintVertex( 0, tipY * tipRadius, tipZ * tipRadius, 0, fullShade )
    paintVertex( 0, spike.rightY, spike.rightZ, 0, fullShade )
end

local function drawSpikes()
    local growth = Lerp( frame.strength, spikeSmallestGrowth, 1 ) * frame.arrival
    local edgeGlow = fullShade * spikeEdgeBrightness * frame.strength * frame.flicker

    render_SetMaterial( paintMat )
    mesh_Begin( MATERIAL_TRIANGLES, spikeCount * 2 )

    for i = 1, spikeCount do
        drawSpike( spikes[i], growth, edgeGlow )
    end

    mesh_End()
end

local function drawBlackSquare( x, halfSize, alpha )
    render_SetMaterial( paintMat )
    mesh_Begin( MATERIAL_QUADS, 1 )

    paintVertex( x, -halfSize, -halfSize, 0, alpha )
    paintVertex( x, -halfSize, halfSize, 0, alpha )
    paintVertex( x, halfSize, halfSize, 0, alpha )
    paintVertex( x, halfSize, -halfSize, 0, alpha )

    mesh_End()
end

local function drawEclipse()
    local darkness = Lerp( frame.strength ^ eclipsePower, eclipseFaintest, 1 )

    cam_PushModelMatrix( discMatrix )
    drawBlackSquare( eclipseLift, eclipseCover, fullShade * darkness * frame.arrival )
    cam_PopModelMatrix()
end

local function drawGloom()
    local alpha = fullShade * gloomDarkest * frame.strength ^ gloomPower * frame.arrival
    if alpha <= 0 then return end

    drawBlackSquare( 0, gloomReach, alpha )
end

local function drawAroundOrb( orbPos, silhouetteRadius )
    cam_IgnoreZ( frame.showsThroughWalls )
    drawWarp( orbPos, silhouetteRadius )

    cam_PushModelMatrix( discMatrix )
    drawGloom()
    ring.drawDim()
    drawSpikes()
    cam_PopModelMatrix()

    cam_IgnoreZ( false )
end

local function drawOverOrb()
    cam_IgnoreZ( frame.showsThroughWalls )
    cam_PushModelMatrix( discMatrix )
    ring.drawRim()
    cam_PopModelMatrix()
    cam_IgnoreZ( false )
end

local function drawCrack( orbPos, radius )
    placeMatrix( anchorMatrix, orbPos, anchorAngle, radius )
    cam_PushModelMatrix( anchorMatrix )

    render_SetMaterial( paintMat )
    crack.drawLips()

    render_SetStencilPassOperation( STENCIL_INCR )
    crack.drawOpening()
    render_SetStencilPassOperation( STENCIL_KEEP )

    render_SetStencilReferenceValue( crackMark )

    cam_IgnoreZ( true )
    crack.drawShaft()
    cam_IgnoreZ( false )

    cam_PopModelMatrix()
end

---@param orb TheOrb
---@param progress number 0 for an orb the viewer is not gazing at
function presence.draw( orb, progress )
    if orb:IsDormant() then return end

    local orbPos = orb:WorldSpaceCenter()
    local radius = orb:GetBallRadius()

    toEye:Set( EyePos() )
    toEye:Sub( orbPos )

    local distance = toEye:Length()
    if distance < radius * closestViewRadii then return end

    local silhouetteRadius = faceDiscToEye( orbPos, radius, distance )

    startFrame( orb, progress )
    frame.crackOpenness = crackOpennessAt( progress )

    orbDraw.startStencil()
    markOrb( orb )

    render_SetStencilCompareFunction( STENCIL_NOTEQUAL )
    drawAroundOrb( orbPos, silhouetteRadius )

    render_SetStencilCompareFunction( STENCIL_EQUAL )
    drawEclipse()
    if frame.crackOpenness then drawCrack( orbPos, radius ) end

    render_SetStencilEnable( false )

    drawOverOrb()
end

function presence.close()
    frame.crackOpenness = nil
    anchorAngle = nil
end
