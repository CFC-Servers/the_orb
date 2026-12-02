---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.magnetism = gaze.magnetism or {}

local magnetism = gaze.magnetism

local RealTime = RealTime
local FrameTime = FrameTime
local LocalPlayer = LocalPlayer

local math_min = math.min
local math_max = math.max
local math_Approach = math.Approach
local math_deg = math.deg
local math_sqrt = math.sqrt
local math_Rand = math.Rand
local math_acos = math.acos
local math_asin = math.asin
local math_Clamp = math.Clamp
local math_AngleDifference = math.AngleDifference

local stillnessDelay = 6
local maxPullAngle = 70
local restAngle = 0.05
local closeStartTimeScale = 1.5
local immunityDuration = 8
local landingScatter = 0.45
local landingZoneRadii = 3.5
local landingSlowestFactor = 0.03
local startPullRate = 0.0225
local pullRamp = 0.0045
local pullRampExponent = 4
local maxPullRate = 34

local minEffectArc = 10
local effectHandoffProgress = 0.2
local effectFadeDuration = 0.4
local maxDesaturation = 0.65
local maxEdgeBlurHeight = 0.42
local edgeBlurPasses = 2

local maxWarpAmount = 0.007
local warpRadii = 5
local warpMat = TheOrbDraw.createWarpMaterial( "TheOrb_MagnetismDistortion", "particle/warp1" )

local pullingOrb
local isDrawingWarpedOrb = false

local pullColorModify = {
    ["$pp_colour_addr"] = 0,
    ["$pp_colour_addg"] = 0,
    ["$pp_colour_addb"] = 0,
    ["$pp_colour_brightness"] = 0,
    ["$pp_colour_contrast"] = 1,
    ["$pp_colour_colour"] = 1,
    ["$pp_colour_mulr"] = 0,
    ["$pp_colour_mulg"] = 0,
    ["$pp_colour_mulb"] = 0,
}

local effectStrength = 0
local strengthAtGazeStart = 0
local approachFraction = 0
local pullStartAngle
local immuneSince = -immunityDuration
local landingPitch = 0
local landingYaw = 0
local lastLookedOrWalkedAt = 0
local wasGazing = false
local pullStartedAt
local sightTrace = {}
local sightTraceResult = {}

sightTrace.output = sightTraceResult
sightTrace.mask = MASK_SHOT

local function angleFromView( viewForward, eyePos, orb )
    local towardOrb = orb:GetPos() - eyePos
    towardOrb:Normalize()

    local alignment = math_Clamp( viewForward:Dot( towardOrb ), -1, 1 )

    return math_deg( math_acos( alignment ) )
end

local function hasLineOfSight( ply, eyePos, orb )
    sightTrace.start = eyePos
    sightTrace.endpos = orb:GetPos()
    sightTrace.filter = ply

    util.TraceLine( sightTrace )

    return sightTraceResult.Entity == orb
end

local function isOnScreen( orb )
    local screenPos = orb:GetPos():ToScreen()
    local isInWidth = screenPos.x >= 0 and screenPos.x <= ScrW()
    local isInHeight = screenPos.y >= 0 and screenPos.y <= ScrH()

    return screenPos.visible and isInWidth and isInHeight
end

local function canPullFrom( ply, eyePos, orb )
    if not orb:GetPullsViews() then return false end

    local reach = orb:GetPullDistance()
    local isInReach = eyePos:DistToSqr( orb:GetPos() ) <= reach * reach

    return isInReach and isOnScreen( orb ) and hasLineOfSight( ply, eyePos, orb )
end

local function nearestVisibleOrb( ply, eyePos, viewForward )
    local nearestOrb
    local nearestAngle = maxPullAngle

    for orb in pairs( OrbManager.orbs ) do
        local angle = angleFromView( viewForward, eyePos, orb )

        if angle < nearestAngle and canPullFrom( ply, eyePos, orb ) then
            nearestOrb = orb
            nearestAngle = angle
        end
    end

    return nearestOrb, nearestAngle
end

local function pullRate()
    local startCloseness = 1 - pullStartAngle / maxPullAngle
    local timeScale = Lerp( startCloseness, 1, closeStartTimeScale )
    local pulledFor = ( RealTime() - pullStartedAt ) * timeScale
    local rampedTime = pulledFor ^ pullRampExponent
    local acceleratedRate = startPullRate + pullRamp * rampedTime

    return math_min( acceleratedRate, maxPullRate )
end

local function hasLookedOrWalked( cmd )
    local mouseMoved = cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0
    local isWalking = cmd:GetForwardMove() ~= 0 or cmd:GetSideMove() ~= 0

    return mouseMoved or isWalking
end

local function noteInput( cmd, ply )
    local hasInput = hasLookedOrWalked( cmd )
    local hasBrokenPull = hasInput and pullStartedAt ~= nil

    if hasBrokenPull then immuneSince = RealTime() end
    if hasInput or not ply:Alive() then lastLookedOrWalkedAt = RealTime() end
end

local function findPullingOrb( ply, eyePos, viewAngles )
    if not ply:Alive() then return end

    local immuneUntil = immuneSince + immunityDuration
    local stillSince = math_max( lastLookedOrWalkedAt, immuneUntil )
    local stillFor = RealTime() - stillSince
    if stillFor < stillnessDelay then return end

    return nearestVisibleOrb( ply, eyePos, viewAngles:Forward() )
end

local function startPull( angleFromOrb )
    pullStartedAt = RealTime()
    pullStartAngle = math_max( angleFromOrb, minEffectArc )
    landingPitch = math_Rand( -landingScatter, landingScatter )
    landingYaw = math_Rand( -landingScatter, landingScatter )
end

local function stopPull()
    pullStartedAt = nil
    pullStartAngle = nil
end

local function angularRadius( orb, eyePos )
    local distance = eyePos:Distance( orb:GetPos() )
    local radiusOverDistance = math_min( orb:GetBallRadius() / distance, 1 )

    return math_deg( math_asin( radiusOverDistance ) )
end

local function approachTowardOrb( orbAngularRadius, angleFromOrb )
    local angleToCover = pullStartAngle - orbAngularRadius
    if angleToCover <= 0 then return 1 end

    local angleLeft = angleFromOrb - orbAngularRadius
    local remaining = math_Clamp( angleLeft / angleToCover, 0, 1 )

    return 1 - remaining
end

local function noteGazeState( ply )
    local isGazing = gaze.progress( ply ) > 0
    local hasGazeEnded = wasGazing and not isGazing

    if not isGazing then strengthAtGazeStart = effectStrength end
    if hasGazeEnded then immuneSince = RealTime() end

    wasGazing = isGazing
end

local function turnTowardLanding( cmd, viewAngles, towardOrb, orbAngularRadius )
    local landingPitchAngle = towardOrb.p + landingPitch * orbAngularRadius
    local landingYawAngle = towardOrb.y + landingYaw * orbAngularRadius

    local pitchOffset = math_AngleDifference( landingPitchAngle, viewAngles.p )
    local yawOffset = math_AngleDifference( landingYawAngle, viewAngles.y )
    local angleToLanding = math_sqrt( pitchOffset * pitchOffset + yawOffset * yawOffset )

    if angleToLanding < restAngle then return end

    local landingZone = orbAngularRadius * landingZoneRadii
    local landingSlowdown = math_Clamp( angleToLanding / landingZone, landingSlowestFactor, 1 )

    local turn = pullRate() * landingSlowdown * FrameTime()
    local turnFraction = math_min( turn / angleToLanding, 1 )

    viewAngles.p = viewAngles.p + pitchOffset * turnFraction
    viewAngles.y = viewAngles.y + yawOffset * turnFraction

    cmd:SetViewAngles( viewAngles )
end

local function pullViewTowardOrb( cmd )
    local ply = LocalPlayer()
    local eyePos = ply:EyePos()
    local viewAngles = cmd:GetViewAngles()

    noteGazeState( ply )
    noteInput( cmd, ply )

    local orb, angleFromOrb = findPullingOrb( ply, eyePos, viewAngles )
    if not orb then return stopPull() end

    if not pullStartedAt then startPull( angleFromOrb ) end

    pullingOrb = orb

    local orbAngularRadius = angularRadius( orb, eyePos )
    local towardOrb = ( orb:GetPos() - eyePos ):Angle()

    approachFraction = approachTowardOrb( orbAngularRadius, angleFromOrb )
    turnTowardLanding( cmd, viewAngles, towardOrb, orbAngularRadius )
end

local function strengthDuringGaze( ply, progress )
    if gaze.isDecaying( ply ) then return 0 end

    local remaining = 1 - progress / effectHandoffProgress

    return strengthAtGazeStart * math_max( remaining, 0 )
end

local function targetEffectStrength()
    local ply = LocalPlayer()
    local progress = gaze.progress( ply )

    if progress > 0 then return strengthDuringGaze( ply, progress ) end
    if not pullStartedAt then return 0 end

    return approachFraction
end

local function drawPullEffect()
    local fadeStep = FrameTime() / effectFadeDuration

    effectStrength = math_Approach( effectStrength, targetEffectStrength(), fadeStep )
    if effectStrength <= 0 then return end

    local blurHeight = ScrH() * maxEdgeBlurHeight * effectStrength

    pullColorModify["$pp_colour_colour"] = 1 - maxDesaturation * effectStrength

    DrawColorModify( pullColorModify )
    DrawToyTown( edgeBlurPasses, blurHeight )
end

---@param orb Entity
---@return boolean isWarping the warp draws this orb itself, after distorting what is behind it
function magnetism.isWarping( orb )
    if isDrawingWarpedOrb then return false end
    if orb ~= pullingOrb or effectStrength <= 0 then return false end

    return gaze.progress( LocalPlayer() ) == 0
end

local function drawPullWarp( _, isDrawingSkybox, isDrawing3DSkybox )
    if isDrawingSkybox or isDrawing3DSkybox then return end
    if not IsValid( pullingOrb ) or not magnetism.isWarping( pullingOrb ) then return end

    local warpSize = pullingOrb:GetBallRadius() * warpRadii * 2

    render.UpdateRefractTexture()
    TheOrbDraw.drawWarp( warpMat, pullingOrb:GetPos(), warpSize, maxWarpAmount * effectStrength )

    isDrawingWarpedOrb = true
    pullingOrb:DrawModel()
    isDrawingWarpedOrb = false
end

hook.Add( "TheOrb_OrbAdded", "TheOrb_StartMagnetism", function()
    local isFirstOrb = table.Count( OrbManager.orbs ) == 1
    if isFirstOrb then lastLookedOrWalkedAt = RealTime() end

    hook.Add( "CreateMove", "TheOrb_Magnetism", pullViewTowardOrb )
    hook.Add( "RenderScreenspaceEffects", "TheOrb_Magnetism", drawPullEffect )
    hook.Add( "PostDrawTranslucentRenderables", "TheOrb_Magnetism", drawPullWarp )
end )

hook.Add( "TheOrb_LastOrbRemoved", "TheOrb_StopMagnetism", function()
    hook.Remove( "CreateMove", "TheOrb_Magnetism" )
    hook.Remove( "RenderScreenspaceEffects", "TheOrb_Magnetism" )
    hook.Remove( "PostDrawTranslucentRenderables", "TheOrb_Magnetism" )

    stopPull()

    effectStrength = 0
    wasGazing = false
    pullingOrb = nil
end )
