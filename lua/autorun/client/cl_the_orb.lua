---@class TheOrbZap
TheOrbZap = TheOrbZap or {}

---@class TheOrbZap.Path
---@field points Vector[]
---@field widthScale number
---@field widths number[]? random width per point, assigned on first draw
---@field strengths number[]? random rim brightness per point, assigned on first draw

---@class TheOrbZap.Stroke
---@field at number seconds after the first stroke
---@field strength number
---@field hold number
---@field whiteHold number

---@class TheOrbZap.Zap
---@field orbPos Vector
---@field startPos Vector where the bolt leaves the orb's surface
---@field endPos Vector
---@field direction Vector
---@field target Entity
---@field targetIsOrb boolean?
---@field targetIsPlayer boolean
---@field targetRadius number
---@field ghost TheOrbZap.Ghost?
---@field isDrain boolean
---@field drainAngle Angle faces from the strike point back to the orb
---@field strikeToLocal VMatrix world space to the strike point's space, aligned with drainAngle
---@field color Color
---@field hotColor Color
---@field trunk TheOrbZap.Path[]
---@field branches TheOrbZap.Path[]
---@field leaderTrunk TheOrbZap.Path[]
---@field leaderBranches TheOrbZap.Path[]
---@field nextLeaderStep number
---@field strokes TheOrbZap.Stroke[]
---@field lifetime number seconds from the strike until the zap is removed
---@field leaderDuration number
---@field strikeAt number
---@field struck boolean? the strike effects have started
---@field hidTarget boolean? the ghost stands in for the target, which is hidden until the zap ends
---@field closed boolean? the impact effect has finished

include( "the_orb/draw.lua" )
include( "the_orb/zap/textures.lua" )
include( "the_orb/zap/paths.lua" )
include( "the_orb/zap/beams.lua" )
include( "the_orb/zap/screen.lua" )
include( "the_orb/zap/ghost.lua" )
include( "the_orb/zap/drain.lua" )
include( "the_orb/zap/obliteration.lua" )
include( "the_orb/zap/shadow_view.lua" )

local fx = TheOrbZap
local orbDraw = TheOrbDraw

local math_max = math.max
local math_Clamp = math.Clamp
local math_Rand = math.Rand
local math_random = math.random
local table_insert = table.insert
local table_remove = table.remove

local zapDeathWindow = 2

local leaderCoreWidth = 6
local leaderBrightness = 0.7
local leaderMinFlicker = 0.6
local leaderStepInterval = 0.03
local leaderBranchChance = 0.5
local leaderMinReach = 0.4
local leaderReachJitter = 0.7
local leaderScatter = 0.35

local firstStrokeHold = 0.12
local firstWhiteHold = 0.1
local restrokeHold = 0.03
local restrokeWhiteHold = 0.02
local whiteDecay = 0.03
local strokeDecay = 0.14
local minRestrokes = 2
local maxRestrokes = 3
local restrokeMinInterval = 0.08
local restrokeMaxInterval = 0.14
local restrokeMinStrength = 0.85
local restrokeMaxStrength = 1

local afterglowDuration = 0.5
local afterglowBrightness = 0.4
local afterglowWidthScale = 0.6

local coreWidth = 16
local branchChance = 0.3
local branchFlashBrightness = 0.5
local branchFlashDuration = 0.12

local ruptureShadowSize = 220
local ruptureMinFlicker = 0.5
local ruptureJitter = 8

local crackCount = 6
local crackSpread = 1.2
local crackMinLength = 30
local crackMaxLength = 90
local crackSegmentLength = 10
local crackWidth = 16

local targetMinRadius = 30
local targetMaxRadius = 300
local playerEyeDrop = Vector( 0, 0, 10 )
local playerLowestStrikeHeight = 0.45
local strikeSpread = 0.6

local contactFlashDuration = 0.05
local contactFlashScale = 4

local emergenceWarpSize = 34
local emergenceWarpAmount = 0.06
local emergenceWarpInset = 9
local rippleDuration = 0.25
local rippleStartScale = 0.8
local rippleEndScale = 2.2
local rippleAmount = 0.04

local whiteEnergy = Vector( 255, 255, 255 )
local warpMat = orbDraw.createWarpMaterial( "TheOrb_ZapDistortion", "particle/warp1" )

---@type TheOrbZap.Zap[]
local zaps = {}

local function buildStrokes()
    local strokes = { { at = 0, strength = 1, hold = firstStrokeHold, whiteHold = firstWhiteHold } }
    local at = 0
    local strength = 1

    for _ = 1, math_random( minRestrokes, maxRestrokes ) do
        at = at + math_Rand( restrokeMinInterval, restrokeMaxInterval )
        strength = strength * math_Rand( restrokeMinStrength, restrokeMaxStrength )

        table_insert( strokes, {
            at = at,
            strength = strength,
            hold = restrokeHold,
            whiteHold = restrokeWhiteHold,
        } )
    end

    return strokes, at + restrokeHold + strokeDecay + afterglowDuration
end

local function channelBrightness( zap, age )
    local afterglowRemaining = math_max( 0, 1 - age / zap.lifetime )
    local brightness = afterglowBrightness * afterglowRemaining

    for _, stroke in ipairs( zap.strokes ) do
        local sinceStroke = age - stroke.at
        local strokeBrightness = stroke.strength * orbDraw.pulse( sinceStroke, stroke.hold, strokeDecay )

        brightness = math_max( brightness, strokeBrightness )
    end

    return brightness
end

local function channelWhiteness( zap, age )
    local whiteness = 0

    for _, stroke in ipairs( zap.strokes ) do
        local sinceStroke = age - stroke.at
        local strokeWhiteness = orbDraw.pulse( sinceStroke, stroke.whiteHold, whiteDecay )

        whiteness = math_max( whiteness, strokeWhiteness )
    end

    return whiteness
end

local function buildCracks( origin, direction )
    local cracks = {}

    for i = 1, crackCount do
        local heading = ( direction + VectorRand() * crackSpread ):GetNormalized()
        local length = math_Rand( crackMinLength, crackMaxLength )

        local points = { origin }
        fx.buildPath( points, origin, origin + heading * length, crackSegmentLength )

        cracks[i] = { points = points, widthScale = 1 }
    end

    return cracks
end

local function drawRupture( zap, darkness )
    local flicker = math_Rand( ruptureMinFlicker, 1 )
    local origin = zap.startPos + VectorRand() * ruptureJitter

    fx.drawDarkSpot( origin, ruptureShadowSize * flicker, darkness )
    fx.drawVoid( buildCracks( zap.startPos, zap.direction ), crackWidth, darkness )
end

local function leaderProgress( zap, now )
    local untilStrike = zap.strikeAt - now

    return math_Clamp( 1 - untilStrike / zap.leaderDuration, 0, 1 )
end

local function stepLeader( zap, now )
    local progress = leaderProgress( zap, now )
    local span = zap.endPos - zap.startPos
    local reach = Lerp( progress, leaderMinReach, 1 ) * math_Rand( leaderReachJitter, 1 )
    local scatter = VectorRand() * span:Length() * leaderScatter * ( 1 - progress )
    local tip = zap.startPos + span * reach + scatter

    zap.leaderTrunk, zap.leaderBranches = fx.buildBolt( zap.orbPos, zap.startPos, tip, leaderBranchChance )
    zap.nextLeaderStep = now + leaderStepInterval
end

local function drawLeader( zap, now )
    local progress = leaderProgress( zap, now )
    local brightness = leaderBrightness * math_Rand( leaderMinFlicker, 1 )

    drawRupture( zap, progress )
    fx.drawPaths( zap.leaderTrunk, leaderCoreWidth, zap, brightness, 0 )
    fx.drawPaths( zap.leaderBranches, leaderCoreWidth, zap, brightness, 0 )
end

local function strike( zap, now )
    zap.struck = true
    if zap.targetIsOrb then return end

    fx.replaceTargetWithGhost( zap )
    fx.flashScreen( zap, now )

    if zap.isDrain then
        fx.startDrain( zap )
    else
        fx.startObliteration( zap )
    end
end

local function updateLeader( zap, now )
    if now >= zap.nextLeaderStep then stepLeader( zap, now ) end

    fx.darkenScreen( zap, leaderProgress( zap, now ) )
end

local function updateImpact( zap, now, age )
    if not zap.struck then strike( zap, now ) end
    if zap.targetIsOrb then return end

    if zap.isDrain then
        fx.updateDrain( zap, age )
    else
        fx.updateObliteration( zap, now, age )
    end
end

local function drawImpact( zap, age )
    if zap.targetIsOrb then return end

    if zap.isDrain then
        fx.drawDrain( zap, age )
    else
        fx.drawObliteration( zap, age )
    end

    fx.drawFlashSprite( zap.endPos, zap.targetRadius * contactFlashScale, age, contactFlashDuration )
end

local function drawStrike( zap, age )
    local brightness = channelBrightness( zap, age )
    local whiteness = channelWhiteness( zap, age )
    local widthScale = Lerp( brightness, afterglowWidthScale, 1 )
    local branchBrightness = branchFlashBrightness * ( 1 - age / branchFlashDuration )

    drawImpact( zap, age )
    drawRupture( zap, brightness )
    fx.drawPaths( zap.trunk, coreWidth * widthScale, zap, brightness, whiteness )

    if branchBrightness > 0 then
        fx.drawPaths( zap.branches, coreWidth, zap, branchBrightness, whiteness )
    end
end

local function drawWarps( now )
    -- the warp material samples this copy of the frame
    render.UpdateRefractTexture()

    for _, zap in ipairs( zaps ) do
        local age = now - zap.strikeAt

        if age >= 0 then
            local warpPos = zap.startPos - zap.direction * emergenceWarpInset
            local warpAmount = emergenceWarpAmount * channelBrightness( zap, age )

            orbDraw.drawWarp( warpMat, warpPos, emergenceWarpSize, warpAmount )
        end

        if age >= 0 and age < rippleDuration and not zap.targetIsOrb then
            local spread = age / rippleDuration
            local scale = Lerp( spread, rippleStartScale, rippleEndScale )
            local size = zap.targetRadius * scale
            local amount = rippleAmount * ( 1 - spread )

            orbDraw.drawWarp( warpMat, zap.endPos, size, amount )
        end
    end
end

local function removeZap( index )
    local zap = zaps[index]

    if zap.ghost then fx.removeGhost( zap.ghost ) end
    if zap.hidTarget and IsValid( zap.target ) then zap.target:SetNoDraw( false ) end

    table_remove( zaps, index )
end

local function drawZaps( isDrawingDepth, isDrawingSkybox, isDrawing3DSkybox )
    if isDrawingDepth or isDrawingSkybox or isDrawing3DSkybox then return end

    local now = CurTime()

    fx.drawShadows( now )

    if #zaps == 0 then return end

    fx.prepareTextures()
    drawWarps( now )

    for _, zap in ipairs( zaps ) do
        if zap.struck then
            drawStrike( zap, now - zap.strikeAt )
        else
            drawLeader( zap, now )
        end
    end
end

local function updateZaps()
    local now = CurTime()

    fx.removeFadedShadows( now )

    for z = #zaps, 1, -1 do
        local zap = zaps[z]
        local age = now - zap.strikeAt

        if age > zap.lifetime then
            removeZap( z )
        elseif age < 0 then
            updateLeader( zap, now )
        else
            updateImpact( zap, now, age )
        end
    end
end

hook.Add( "Think", "TheOrb_UpdateZaps", updateZaps )
hook.Add( "PostDrawTranslucentRenderables", "TheOrb_DrawZaps", drawZaps )

local function playerStrikePoint( ply )
    local head = ply:EyePos() - playerEyeDrop
    local lowest = LerpVector( playerLowestStrikeHeight, ply:GetPos(), head )

    return LerpVector( math_random(), lowest, head )
end

local function strikePoint( target )
    if target.IsOrb then return target:WorldSpaceCenter() end
    if target:IsPlayer() then return playerStrikePoint( target ) end

    local reach = ( target:OBBMaxs() - target:OBBMins() ) * strikeSpread / 2

    local offset = Vector(
        math_Rand( -reach.x, reach.x ),
        math_Rand( -reach.y, reach.y ),
        math_Rand( -reach.z, reach.z )
    )

    return target:LocalToWorld( target:OBBCenter() + offset )
end

local function addZap( orb, target, isDrain )
    local orbPos = orb:GetPos()
    local endPos = strikePoint( target )
    local direction = ( endPos - orbPos ):GetNormalized()
    local startPos = orbPos + direction * orb:GetBallRadius()

    local energy = orb:GetEnergyColor()
    local hotEnergy = ( energy + whiteEnergy ) / 2

    local trunk, branches = fx.buildBolt( orbPos, startPos, endPos, branchChance )
    local strokes, lifetime = buildStrokes()

    local drainAngle = ( orbPos - endPos ):Angle()

    ---@type TheOrbZap.Zap
    local zap = {
        orbPos = orbPos,
        startPos = startPos,
        endPos = endPos,
        direction = direction,
        target = target,
        targetIsOrb = target.IsOrb,
        targetIsPlayer = target:IsPlayer(),
        targetRadius = math_Clamp( target:BoundingRadius(), targetMinRadius, targetMaxRadius ),
        ghost = fx.createGhost( target ),
        isDrain = isDrain,
        drainAngle = drainAngle,
        strikeToLocal = fx.placementMatrix( endPos, drainAngle ):GetInverseTR(),
        color = Color( energy.x, energy.y, energy.z ),
        hotColor = Color( hotEnergy.x, hotEnergy.y, hotEnergy.z ),
        trunk = trunk,
        branches = branches,
        leaderTrunk = {},
        leaderBranches = {},
        nextLeaderStep = 0,
        strokes = strokes,
        lifetime = lifetime,
        leaderDuration = orb.ChargeDuration,
        strikeAt = CurTime() + orb.ChargeDuration,
    }

    table_insert( zaps, zap )
end

net.Receive( "TheOrb_Zap", function()
    local orb = net.ReadEntity()
    local target = net.ReadEntity()
    local isDrain = net.ReadBool()

    if not IsValid( orb ) or not orb.IsOrb then return end
    ---@cast orb TheOrb

    if not IsValid( target ) then return end

    if target:IsPlayer() then target.ZappedByOrbAt = CurTime() end

    local isOwnZap = target == LocalPlayer()
    local isOwnDrain = isDrain and isOwnZap
    local isOwnObliteration = isOwnZap and not isDrain

    if not isOwnDrain then addZap( orb, target, isDrain ) end
    if isOwnObliteration then fx.watchOwnShadow( orb, target ) end

    orb:StartZap( target )
end )

hook.Add( "CreateClientsideRagdoll", "TheOrb_HideZappedRagdoll", function( ent, ragdoll )
    local zappedAt = ent.ZappedByOrbAt
    if not zappedAt then return end

    ent.ZappedByOrbAt = nil

    local diedFromZap = CurTime() - zappedAt <= zapDeathWindow
    if diedFromZap then ragdoll:SetNoDraw( true ) end
end )
