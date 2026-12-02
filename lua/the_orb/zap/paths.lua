---@class TheOrbZap
local fx = TheOrbZap

local math_max = math.max
local math_min = math.min
local math_Rand = math.Rand
local math_random = math.random
local table_insert = table.insert

local minSegmentLength = 35
local maxSegments = 64
local displacementRatio = 0.3
local maxDisplacement = 40
local smallestDisplacementShare = 0.3

local branchSpread = 0.8
local branchMinReach = 0.2
local branchMaxReach = 0.5
local branchWidthScale = 0.5

local worldTrace = { mask = MASK_SOLID_BRUSHONLY, output = {} }

local function hitsWorld( from, to )
    worldTrace.start = from
    worldTrace.endpos = to
    util.TraceLine( worldTrace )

    return worldTrace.output.Hit
end

local function sidewaysOffset( direction, displacement )
    local offset = VectorRand()
    offset:Sub( direction * offset:Dot( direction ) )
    offset:Normalize()
    offset:Mul( displacement * math_Rand( smallestDisplacementShare, 1 ) )

    return offset
end

local function displaceClearOfWorld( middle, offset )
    if not hitsWorld( middle, middle + offset ) then return middle + offset end
    if not hitsWorld( middle, middle - offset ) then return middle - offset end

    return middle
end

--- Appends a jagged path from startPos to endPos onto points. startPos itself is not appended.
---@param points Vector[]
---@param startPos Vector
---@param endPos Vector
---@param minLength number segments shorter than this are not split further
---@param avoidsWorld boolean? keeps the path out of walls, at the cost of traces
function fx.buildPath( points, startPos, endPos, minLength, avoidsWorld )
    local length = startPos:Distance( endPos )

    if length <= minLength then
        table_insert( points, endPos )
        return
    end

    local middle = ( startPos + endPos ) / 2
    local displacement = math_min( length * displacementRatio, maxDisplacement )
    local direction = ( endPos - startPos ) / length
    local offset = sidewaysOffset( direction, displacement )
    local displaced = avoidsWorld and displaceClearOfWorld( middle, offset ) or middle + offset

    fx.buildPath( points, startPos, displaced, minLength, avoidsWorld )
    fx.buildPath( points, displaced, endPos, minLength, avoidsWorld )
end

local function buildBranch( origin, endPos, minLength )
    local remaining = endPos - origin
    local direction = remaining:GetNormalized() + VectorRand() * branchSpread
    local reach = remaining:Length() * math_Rand( branchMinReach, branchMaxReach )
    local tip = origin + direction * reach

    if hitsWorld( origin, tip ) then
        tip = worldTrace.output.HitPos + worldTrace.output.HitNormal * minLength
    end

    local points = { origin }
    fx.buildPath( points, origin, tip, minLength, true )

    return { points = points, widthScale = branchWidthScale }
end

---@param orbPos Vector
---@param startPos Vector
---@param endPos Vector
---@param branchChance number chance for each trunk point to grow a branch
---@return TheOrbZap.Path[] trunk
---@return TheOrbZap.Path[] branches
function fx.buildBolt( orbPos, startPos, endPos, branchChance )
    local minLength = math_max( minSegmentLength, startPos:Distance( endPos ) / maxSegments )

    -- the first segment runs from the orb's centre so the bolt's start is hidden inside the orb
    local trunkPoints = { orbPos, startPos }
    fx.buildPath( trunkPoints, startPos, endPos, minLength, true )

    local branches = {}

    for i = 2, #trunkPoints - 1 do
        if math_random() < branchChance then
            table_insert( branches, buildBranch( trunkPoints[i], endPos, minLength ) )
        end
    end

    return { { points = trunkPoints, widthScale = 1 } }, branches
end
