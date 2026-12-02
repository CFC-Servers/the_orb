---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.camera = gaze.camera or {}

local camera = gaze.camera

local IsValid = IsValid
local CurTime = CurTime
local math_max = math.max
local math_min = math.min

local orbFitMargin = 2.5
local maxFittedHalfFov = math.rad( 40 )
local fovAspect = 4 / 3
local defaultFov = 90
local fovResetDuration = 0.1

local mergePullDuration = 0.7
local mergeContactMargin = 6
local mergeBlackDuration = 0.25
local mergeFadeInDuration = 0.5
local mergeOrbitDistance = 190

local function verticalTangentOf( fov )
    local horizontalTangent = math.tan( math.rad( fov ) / 2 )
    return horizontalTangent / fovAspect
end

local viewVerticalTangent = verticalTangentOf( defaultFov )
local gazeEyePos = Vector()
local gazeView = { drawviewer = false }
local mergedSceneView = { drawviewmodel = false }
local isFacingDeathSpot = false

---@type number?
local mergeStartedAt

local function fovFittingOrb( orb, eyePos )
    local radius = orb:GetBallRadius()
    local distance = math_max( eyePos:Distance( orb:GetPos() ), radius )
    local angularRadius = math.asin( radius / distance )

    local verticalHalfFov = math_min( angularRadius * orbFitMargin, maxFittedHalfFov )
    local horizontalHalfFov = math.atan( math.tan( verticalHalfFov ) * fovAspect )

    return math.deg( horizontalHalfFov * 2 )
end

local function pullOrigin( orb, pullFraction )
    local orbPos = orb:GetPos()
    local sightline = ( orbPos - gazeEyePos ):GetNormalized()
    local contactDistance = orb:GetBallRadius() + mergeContactMargin
    local contactPos = orbPos - sightline * contactDistance
    local easedPull = math.ease.InCubic( pullFraction )

    return LerpVector( easedPull, gazeEyePos, contactPos )
end

local function viewFrom( origin, angles, fov )
    gazeView.origin = origin
    gazeView.angles = angles
    gazeView.fov = fov

    return gazeView
end

local function faceDeathSpot( ply, orbPos )
    local towardDeathSpot = ( gazeEyePos - orbPos ):Angle()

    isFacingDeathSpot = true
    ply:SetEyeAngles( towardDeathSpot )

    return towardDeathSpot
end

local function mergedView( ply, angles, fov )
    local orb = ply:GetNW2Entity( "TheOrb_GazingAt" )
    if not IsValid( orb ) then return end

    local orbPos = orb:GetPos()
    local mergeAge = CurTime() - mergeStartedAt
    local fovResetFraction = math_min( mergeAge / fovResetDuration, 1 )
    local mergedFov = Lerp( fovResetFraction, fovFittingOrb( orb, gazeEyePos ), fov )

    if mergeAge < mergePullDuration then
        local origin = pullOrigin( orb, mergeAge / mergePullDuration )

        return viewFrom( origin, ( orbPos - origin ):Angle(), mergedFov )
    end

    if not isFacingDeathSpot then angles = faceDeathSpot( ply, orbPos ) end

    return viewFrom( TheOrbDraw.orbitOrigin( orbPos, angles, mergeOrbitDistance ), angles, mergedFov )
end

local function mergeDarkness()
    local mergeAge = CurTime() - mergeStartedAt
    local sinceContact = mergeAge - mergePullDuration
    if sinceContact < 0 then return 0 end

    local fadeAge = sinceContact - mergeBlackDuration
    local fadedIn = math.Clamp( fadeAge / mergeFadeInDuration, 0, 1 )

    return 1 - fadedIn
end

---@param ply Player
---@param pos Vector
---@param angles Angle
---@param fov number
---@return ViewData?
function camera.calcView( ply, pos, angles, fov )
    if mergeStartedAt then return mergedView( ply, angles, fov ) end

    local progress = gaze.progress( ply )
    local orb = ply:GetNW2Entity( "TheOrb_GazingAt" )

    if progress < 1 then gazeEyePos:Set( pos ) end

    local isLookingAtOrb = IsValid( orb ) and ply:GetEyeTrace().Entity == orb
    local isZooming = isLookingAtOrb and not gaze.isDecaying( ply )
    local smallestFov = isZooming and fovFittingOrb( orb, pos ) or fov
    local narrowedFov = fov * ( 1 - progress )
    local viewFov = math_max( smallestFov, narrowedFov )

    viewVerticalTangent = verticalTangentOf( viewFov )

    return viewFrom( pos, angles, viewFov )
end

---@param origin Vector
---@param angles Angle
---@param fov number
---@return boolean isRendered
function camera.renderMergedScene( origin, angles, fov )
    mergedSceneView.origin = origin
    mergedSceneView.angles = angles
    mergedSceneView.fov = fov

    gaze.lineWorld.render( mergedSceneView )

    cam.Start2D()
    surface.SetDrawColor( 0, 0, 0, 255 * mergeDarkness() )
    surface.DrawRect( 0, 0, ScrW(), ScrH() )
    cam.End2D()

    return true
end

---@return number verticalTangent half the view's height at a distance of one unit
function camera.verticalTangent()
    return viewVerticalTangent
end

---@return boolean
function camera.isMerging()
    return mergeStartedAt ~= nil
end

function camera.startMerge()
    mergeStartedAt = CurTime()
    isFacingDeathSpot = false
end

function camera.stopMerge()
    mergeStartedAt = nil
end
