---@class TheOrbZap
local fx = TheOrbZap

local viewHeight = 150
local viewSetback = 60
local lookAhead = 35
local wallGap = 12
local pivotLift = 8
local timeout = 2

local up = Vector( 0, 0, 1 )
local view = { drawviewer = false }
local wallTrace = { mask = MASK_SOLID_BRUSHONLY }
local pivot = Vector()
local startAngles = Angle()
local distance = 0
local expiresAt = 0
local hasDied = false

local function orbitShadow( angles )
    local wantedOrigin = pivot - angles:Forward() * distance

    wallTrace.start = pivot
    wallTrace.endpos = wantedOrigin

    local blocked = util.TraceLine( wallTrace )

    view.origin = blocked.HitPos + blocked.HitNormal * wallGap
    view.angles = angles

    return view
end

local function viewOwnShadow( ply, _, angles )
    if ply:Alive() then
        local hasTimedOut = CurTime() > expiresAt
        if hasDied or hasTimedOut then hook.Remove( "CalcView", "TheOrb_ShadowView" ) end

        return
    end

    if not hasDied then
        hasDied = true
        angles = startAngles
        ply:SetEyeAngles( angles )
    end

    return orbitShadow( angles )
end

---@param orb Entity
---@param ply Player the local player, about to be obliterated
function fx.watchOwnShadow( orb, ply )
    local feet = ply:GetPos()

    local awayFromOrb = feet - orb:GetPos()
    awayFromOrb.z = 0
    awayFromOrb:Normalize()

    local startOrigin = feet - awayFromOrb * viewSetback + up * viewHeight
    local shadowCenter = feet + awayFromOrb * lookAhead + up * pivotLift
    local towardShadow = shadowCenter - startOrigin

    pivot:Set( shadowCenter )
    startAngles:Set( towardShadow:Angle() )
    distance = towardShadow:Length()
    expiresAt = CurTime() + timeout
    hasDied = false

    hook.Add( "CalcView", "TheOrb_ShadowView", viewOwnShadow )
end
