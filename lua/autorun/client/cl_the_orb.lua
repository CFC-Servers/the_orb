local math_ceil = math.ceil
local math_max = math.max
local math_min = math.min
local math_Rand = math.Rand
local math_random = math.random
local table_insert = table.insert
local table_remove = table.remove
local render_SetMaterial = render.SetMaterial
local render_StartBeam = render.StartBeam
local render_AddBeam = render.AddBeam
local render_EndBeam = render.EndBeam
local render_DrawSprite = render.DrawSprite

local vecZero = Vector( 0, 0, 0 )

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

local minSegmentLength = 35
local maxSegments = 64
local displacementRatio = 0.3
local maxDisplacement = 40

local branchChance = 0.3
local branchSpread = 0.8
local branchMinReach = 0.2
local branchMaxReach = 0.5
local branchWidthScale = 0.5
local branchFlashBrightness = 0.5
local branchFlashDuration = 0.12

local coreWidth = 16
local whiteWidthScale = 3.5
local rimWidthScale = 1.8
local rimGlowWidthScale = 2.1
local rimSharpness = 8
local bodyWidthScale = 2
local haloWidthScale = 5
local haloBrightness = 0.1
local shadowWidthScale = 3.5
local shadowStrength = 0.5
local voidWidthScale = 3.5
local voidStrength = 4
local voidPasses = 2

local minPointWidth = 0.5
local maxPointWidth = 1.4
local minRimStrength = 0.15
local lengthTaper = 0.45
local tipWidth = 0.25

local beamTextureSize = 256
local beamFalloffPower = 4

local ruptureShadowSize = 220
local ruptureMinFlicker = 0.5
local ruptureJitter = 8

local crackCount = 6
local crackSpread = 1.2
local crackMinLength = 30
local crackMaxLength = 90
local crackSegmentLength = 10
local crackWidth = 16
local drainStart = 0.2
local drainEnd = 0.38
local drainSnap = 3
local drainStretch = 1.6
local drainDrift = 0.8
local drainMinScale = 0.02
local drainScale = Vector( 1, 1, 1 )
local ghostMat = Material( "models/XQM/LightLinesRed_tool" )

local targetMinRadius = 30
local targetMaxRadius = 300

local contactFlashDuration = 0.05
local contactFlashScale = 4
local closureFlashDuration = 0.04
local closureFlashScale = 1.5

local dimStart = 0.05
local dimScale = 5
local dimEndScale = 0.6
local dimTextureSize = 64
local dimFalloffPower = 1.5


local flashRange = 900
local flashDuration = 0.25
local flashMaxAlpha = 0.25
local flashBloomMultiply = 1.5
local flashBloomDarken = 0.5

local leaderMaxDarken = 0.3
local leaderMaxDesaturate = 0.6

local scorchReachScale = 1.5
local scorchCount = 5
local scorchSpreadScale = 0.6
local scorchDepth = 16
local scorchDown = Vector( 0, 0, -1 )

local inflow = {
    count = 26,
    minShell = 1.5,
    maxShell = 2,
    minTravel = 0.2,
    maxTravel = 0.33,
    size = 4,
    length = 30,
}

local smoke = {
    count = 5,
    speed = 20,
    lift = Vector( 0, 0, 40 ),
    minLife = 2,
    maxLife = 3,
    startScale = 0.6,
    endScale = 2,
    alpha = 170,
    airResistance = 60,
}

local ash = {
    count = 8,
    speed = 30,
    gravity = Vector( 0, 0, -600 ),
    maxLife = 1.5,
    size = 3,
    alpha = 150,
    bounce = 0.4,
}

local glowMat = Material( "sprites/light_glow02_add" )

local function createTexture( name, size )
    return GetRenderTargetEx(
        name .. "_" .. size, size, size,
        RT_SIZE_NO_CHANGE,
        MATERIAL_RT_DEPTH_NONE,
        0,
        0,
        IMAGE_FORMAT_RGBA8888
    )
end

local function createBeamMaterial( name, texture )
    return CreateMaterial( name, "UnlitGeneric", {
        ["$basetexture"] = texture:GetName(),
        ["$additive"] = "1",
        ["$vertexcolor"] = "1",
        ["$vertexalpha"] = "1",
        ["$nocull"] = "1",
    } )
end

local beamTexture = createTexture( "the_orb_zap_beam", beamTextureSize )
local rimTexture = createTexture( "the_orb_zap_rim", beamTextureSize )
local dimTexture = createTexture( "the_orb_zap_dim", dimTextureSize )
local beamMat = createBeamMaterial( "TheOrb_ZapBeam", beamTexture )
local rimMat = createBeamMaterial( "TheOrb_ZapRim", rimTexture )
local dimMat = createBeamMaterial( "TheOrb_ZapDim", dimTexture )

local beamTexturesDrawn = false

local coreColor = Color( 255, 255, 255 )
local layerColor = Color( 255, 255, 255 )

local screenFlashEnabled = CreateClientConVar(
    "the_orb_screen_flash", "1", true, false,
    "Flash the screen when The Orb strikes nearby"
)

local plyNegativeOffset = Vector( 0, 0, 10 )
local zaps = {}

function generateSegments( orb, target, segmentMod, ziggyMod )
    local startPos = orb:GetPos()
    local endPos = target:WorldSpaceCenter()
    if target:IsPlayer() then
        endPos = target:EyePos() - plyNegativeOffset
    end

    segmentMod = segmentMod or 1
    ziggyMod = ziggyMod or 1

    local segments = {}
    local segmentLength = 50
    local segmentCount = math_ceil( startPos:Distance( endPos ) / segmentLength ) + 2
    segmentCount = segmentCount * segmentMod

    for i = 1, segmentCount do
        local t = i / segmentCount

        local lerpedPos = startPos * ( 1 - t ) + endPos * t

        if i == 1 then
            lerpedPos = startPos
        end

        local segmentOffset = vecZero
        if ( i ~= 1 ) and ( i ~= segmentCount ) then
            local ziggy = math_random( 7, 22 )
            ziggy = ziggy * ziggyMod
            segmentOffset = VectorRand() * ziggy
        end

        table_insert( segments, lerpedPos + segmentOffset )
    end

    return segments
end

local worldTrace = { mask = MASK_SOLID_BRUSHONLY, output = {} }

local function hitsWorld( from, to )
    worldTrace.start = from
    worldTrace.endpos = to
    util.TraceLine( worldTrace )

    return worldTrace.output.Hit
end

local function displaceClearOfWorld( middle, displacement )
    local offset = VectorRand() * displacement
    if not hitsWorld( middle, middle + offset ) then return middle + offset end
    if not hitsWorld( middle, middle - offset ) then return middle - offset end

    return middle
end

local function buildPath( points, startPos, endPos, minLength )
    local length = startPos:Distance( endPos )

    if length <= minLength then
        table_insert( points, endPos )
        return
    end

    local middle = ( startPos + endPos ) / 2
    local displacement = math_min( length * displacementRatio, maxDisplacement )
    local displaced = displaceClearOfWorld( middle, displacement )

    buildPath( points, startPos, displaced, minLength )
    buildPath( points, displaced, endPos, minLength )
end

local function buildBranch( origin, endPos, minLength )
    local remaining = endPos - origin
    local direction = remaining:GetNormalized() + VectorRand() * branchSpread
    local reach = remaining:Length() * math_Rand( branchMinReach, branchMaxReach )

    local tip = origin + direction * reach
    if hitsWorld( origin, tip ) then tip = worldTrace.output.HitPos + worldTrace.output.HitNormal * minLength end

    local points = { origin }
    buildPath( points, origin, tip, minLength )

    return { points = points, widthScale = branchWidthScale }
end

local function buildBolt( orbPos, startPos, endPos, chance )
    local minLength = math_max( minSegmentLength, startPos:Distance( endPos ) / maxSegments )

    -- the tapered first segment stays hidden inside the orb
    local trunkPoints = { orbPos, startPos }
    buildPath( trunkPoints, startPos, endPos, minLength )

    local branches = {}

    for i = 2, #trunkPoints - 1 do
        if math_random() < chance then
            table_insert( branches, buildBranch( trunkPoints[i], endPos, minLength ) )
        end
    end

    return { { points = trunkPoints, widthScale = 1 } }, branches
end

local function buildStrokes()
    local strokes = { { at = 0, strength = 1, hold = firstStrokeHold, whiteHold = firstWhiteHold } }
    local at = 0
    local strength = 1

    for _ = 1, math_random( minRestrokes, maxRestrokes ) do
        at = at + math_Rand( restrokeMinInterval, restrokeMaxInterval )
        strength = strength * math_Rand( restrokeMinStrength, restrokeMaxStrength )

        table_insert( strokes, { at = at, strength = strength, hold = restrokeHold, whiteHold = restrokeWhiteHold } )
    end

    return strokes, at + restrokeHold + strokeDecay + afterglowDuration
end

local function pulse( elapsed, hold, decay )
    if elapsed < 0 then return 0 end
    if elapsed <= hold then return 1 end

    local remaining = math_max( 0, 1 - ( elapsed - hold ) / decay )
    return remaining * remaining
end

local function channelBrightness( zap, age )
    local afterglowRemaining = math_max( 0, 1 - age / zap.lifetime )
    local brightness = afterglowBrightness * afterglowRemaining

    for _, stroke in ipairs( zap.strokes ) do
        local strokeBrightness = stroke.strength * pulse( age - stroke.at, stroke.hold, strokeDecay )
        brightness = math_max( brightness, strokeBrightness )
    end

    return brightness
end

local function channelWhiteness( zap, age )
    local whiteness = 0

    for _, stroke in ipairs( zap.strokes ) do
        whiteness = math_max( whiteness, pulse( age - stroke.at, stroke.whiteHold, whiteDecay ) )
    end

    return whiteness
end

local function peakedProfile( closeness )
    return closeness ^ beamFalloffPower
end

local function ringProfile( closeness )
    return math.sin( math.pi * closeness ) ^ rimSharpness
end

local function drawBeamTexture( texture, profile )
    local half = beamTextureSize / 2

    render.PushRenderTarget( texture )
    cam.Start2D()
        render.Clear( 0, 0, 0, 255 )

        for ring = 0, half - 1 do
            local value = 255 * profile( ring / half )
            local size = beamTextureSize - ring * 2

            surface.SetDrawColor( value, value, value, 255 )
            surface.DrawRect( ring, ring, size, size )
        end
    cam.End2D()
    render.PopRenderTarget()
end

local function drawRadialTexture( texture, size, falloffPower )
    local half = size / 2

    render.PushRenderTarget( texture )
    cam.Start2D()
        render.Clear( 0, 0, 0, 255 )

        for x = 0, size - 1 do
            for y = 0, size - 1 do
                local offsetX = ( x + 0.5 - half ) / half
                local offsetY = ( y + 0.5 - half ) / half
                local closeness = math_max( 0, 1 - math.sqrt( offsetX * offsetX + offsetY * offsetY ) )
                local value = 255 * closeness ^ falloffPower

                surface.SetDrawColor( value, value, value, 255 )
                surface.DrawRect( x, y, 1, 1 )
            end
        end
    cam.End2D()
    render.PopRenderTarget()
end

local function drawBeamTextures()
    drawBeamTexture( beamTexture, peakedProfile )
    drawBeamTexture( rimTexture, ringProfile )
    drawRadialTexture( dimTexture, dimTextureSize, dimFalloffPower )

    beamTexturesDrawn = true
end

hook.Add( "OnScreenSizeChanged", "TheOrb_RedrawBeamTextures", function()
    beamTexturesDrawn = false
end )

local glowTextureCenter = 0.5

local function randomPerPoint( path, key, low, high )
    local values = path[key]
    if values then return values end

    values = {}

    for i = 1, #path.points do
        values[i] = math_Rand( low, high )
    end

    path[key] = values

    return values
end

local pointColor = Color( 255, 255, 255 )

local function drawPath( path, width, color, isUneven )
    local points = path.points
    local pointCount = #points
    local pathWidth = width * path.widthScale
    local widths = randomPerPoint( path, "widths", minPointWidth, maxPointWidth )
    local strengths = isUneven and randomPerPoint( path, "strengths", minRimStrength, 1 )
    local pointShade = color

    render_StartBeam( pointCount )

    for i = 1, pointCount - 1 do
        local thinning = 1 - lengthTaper * i / pointCount

        if strengths then
            local strength = strengths[i]

            pointColor.r = color.r * strength
            pointColor.g = color.g * strength
            pointColor.b = color.b * strength
            pointShade = pointColor
        end

        render_AddBeam( points[i], pathWidth * widths[i] * thinning, glowTextureCenter, pointShade )
    end

    render_AddBeam( points[pointCount], pathWidth * tipWidth, glowTextureCenter, color )

    render_EndBeam()
end

local function drawLayer( paths, width, color, brightness, isUneven )
    layerColor.r = color.r * brightness
    layerColor.g = color.g * brightness
    layerColor.b = color.b * brightness

    for _, path in ipairs( paths ) do
        drawPath( path, width, layerColor, isUneven )
    end
end

local function drawVoid( paths, width, darkness )
    -- multiplies the frame by the inverse of the glow texture
    render.OverrideBlend( true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD )

    for _ = 1, voidPasses do
        drawLayer( paths, width, coreColor, math_min( 1, darkness ) )
    end

    render.OverrideBlend( false )
end

local function drawHalo( paths, size, color, brightness )
    layerColor.r = color.r * brightness
    layerColor.g = color.g * brightness
    layerColor.b = color.b * brightness

    render_SetMaterial( glowMat )

    for _, path in ipairs( paths ) do
        local haloSize = size * path.widthScale

        for _, point in ipairs( path.points ) do
            render_DrawSprite( point, haloSize, haloSize, layerColor )
        end
    end
end

local function drawPaths( paths, width, zap, brightness, whiteness )
    local blackness = 1 - whiteness
    local rimBrightness = math.sqrt( brightness ) * blackness

    render_SetMaterial( beamMat )
    drawVoid( paths, width * shadowWidthScale, brightness * shadowStrength * blackness )

    drawHalo( paths, width * haloWidthScale, zap.color, brightness * haloBrightness )

    render_SetMaterial( beamMat )
    drawLayer( paths, width * bodyWidthScale, zap.color, brightness )
    drawVoid( paths, width * voidWidthScale, brightness * voidStrength * blackness )

    render_SetMaterial( rimMat )
    drawLayer( paths, width * rimGlowWidthScale, zap.color, rimBrightness, true )
    drawLayer( paths, width * rimWidthScale, zap.hotColor, rimBrightness, true )

    if whiteness > 0 then
        render_SetMaterial( beamMat )
        drawLayer( paths, width * whiteWidthScale, coreColor, whiteness )
    end
end

local flashStrength = 0
local flashStart = 0
local flashColor = coreColor

local function currentFlashStrength( now )
    local remaining = 1 - ( now - flashStart ) / flashDuration
    if remaining <= 0 then return 0 end

    return flashStrength * remaining * remaining
end

local function proximity( zap )
    if zap.targetIsOrb then return 0 end
    if not screenFlashEnabled:GetBool() then return 0 end

    local eyePos = EyePos()
    local distance = math_min( eyePos:Distance( zap.startPos ), eyePos:Distance( zap.endPos ) )

    return math_max( 0, 1 - distance / flashRange )
end

local function flashScreen( zap, now )
    local strength = proximity( zap )
    if strength <= currentFlashStrength( now ) then return end

    flashStrength = strength
    flashStart = now
    flashColor = zap.hotColor
end

local leaderDarkness = 0

local darkenModify = {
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

local function drawLeaderDarkness()
    if leaderDarkness <= 0 then return end

    darkenModify["$pp_colour_brightness"] = -leaderMaxDarken * leaderDarkness
    darkenModify["$pp_colour_colour"] = 1 - leaderMaxDesaturate * leaderDarkness

    DrawColorModify( darkenModify )
    leaderDarkness = 0
end

local function drawScreenFlash()
    local strength = currentFlashStrength( CurTime() )
    if strength <= 0 then return end

    cam.Start2D()
        surface.SetDrawColor( flashColor.r, flashColor.g, flashColor.b, 255 * flashMaxAlpha * strength )
        surface.DrawRect( 0, 0, ScrW(), ScrH() )
    cam.End2D()

    DrawBloom( flashBloomDarken, flashBloomMultiply * strength, 9, 9, 2, 1, 1, 1, 1 )
end

local function drawScreenEffects()
    drawLeaderDarkness()
    drawScreenFlash()
end

hook.Add( "RenderScreenspaceEffects", "TheOrb_ZapFlash", drawScreenEffects )

local function scorchSurface( origin, direction, radius )
    local tr = util.TraceLine( {
        start = origin,
        endpos = origin + direction * radius * scorchReachScale,
        mask = MASK_SOLID_BRUSHONLY,
    } )

    if not tr.Hit then return end

    local normal = tr.HitNormal
    local inset = normal * scorchDepth

    for _ = 1, scorchCount do
        local offset = VectorRand() * radius * scorchSpreadScale
        local alongSurface = offset - normal * offset:Dot( normal )
        local center = tr.HitPos + alongSurface

        util.Decal( "Scorch", center + inset, center - inset )
    end
end

local function emitInflow( zap )
    local strikePoint = zap.endPos
    local radius = zap.targetRadius
    local color = zap.hotColor
    local emitter = ParticleEmitter( strikePoint )

    for _ = 1, inflow.count do
        local outward = VectorRand():GetNormalized()
        local distance = radius * math_Rand( inflow.minShell, inflow.maxShell )
        local travel = math_Rand( inflow.minTravel, inflow.maxTravel )
        local ember = emitter:Add( "effects/spark", strikePoint + outward * distance )

        if ember then
            ember:SetVelocity( outward * -distance / travel )
            ember:SetDieTime( travel )

            ember:SetColor( color.r, color.g, color.b )
            ember:SetStartAlpha( 255 )
            ember:SetEndAlpha( 255 )
            ember:SetStartSize( inflow.size )
            ember:SetEndSize( 0 )
            ember:SetStartLength( inflow.length )
            ember:SetEndLength( 0 )
        end
    end

    emitter:Finish()
end

local function emitSmoke( zap )
    local origin = zap.endPos
    local radius = zap.targetRadius
    local emitter = ParticleEmitter( origin )

    for _ = 1, smoke.count do
        local puff = emitter:Add( "particle/particle_smokegrenade", origin )

        if puff then
            puff:SetVelocity( VectorRand() * smoke.speed + smoke.lift )
            puff:SetAirResistance( smoke.airResistance )
            puff:SetRoll( math_Rand( 0, 360 ) )
            puff:SetRollDelta( math_Rand( -1, 1 ) )

            puff:SetDieTime( math_Rand( smoke.minLife, smoke.maxLife ) )
            puff:SetColor( 0, 0, 0 )
            puff:SetStartAlpha( smoke.alpha )
            puff:SetEndAlpha( 0 )
            puff:SetStartSize( radius * smoke.startScale )
            puff:SetEndSize( radius * smoke.endScale )
        end
    end

    emitter:Finish()
end

local function emitAsh( zap )
    local origin = zap.endPos
    local color = zap.color
    local emitter = ParticleEmitter( origin )

    for _ = 1, ash.count do
        local fleck = emitter:Add( "effects/spark", origin )

        if fleck then
            fleck:SetVelocity( VectorRand() * ash.speed )
            fleck:SetGravity( ash.gravity )
            fleck:SetCollide( true )
            fleck:SetBounce( ash.bounce )

            fleck:SetDieTime( math_Rand( ash.maxLife / 2, ash.maxLife ) )
            fleck:SetColor( color.r, color.g, color.b )
            fleck:SetStartAlpha( ash.alpha )
            fleck:SetEndAlpha( 0 )
            fleck:SetStartSize( ash.size )
            fleck:SetEndSize( 0 )
        end
    end

    emitter:Finish()
end

local function drainedFraction( age )
    local progress = math.Clamp( ( age - drainStart ) / ( drainEnd - drainStart ), 0, 1 )
    return progress ^ drainSnap
end

local function drawFlashSprite( pos, size, elapsed, duration )
    if elapsed < 0 or elapsed >= duration then return end

    local brightness = 255 * ( 1 - elapsed / duration )

    layerColor.r = brightness
    layerColor.g = brightness
    layerColor.b = brightness

    render_SetMaterial( glowMat )
    render_DrawSprite( pos, size, size, layerColor )
end

local function drawDarkSpot( pos, size, darkness )
    local reach = EyeAngles():Up() * size / 2

    layerColor.r = 255 * darkness
    layerColor.g = 255 * darkness
    layerColor.b = 255 * darkness

    -- a two point beam, because sprites ignore the blend override
    render_SetMaterial( dimMat )
    render.OverrideBlend( true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD )
    render_StartBeam( 2 )
    render_AddBeam( pos + reach, size, 0, layerColor )
    render_AddBeam( pos - reach, size, 1, layerColor )
    render_EndBeam()
    render.OverrideBlend( false )
end

local function drawDim( zap, age )
    if age < dimStart or age >= drainEnd then return end

    local fadeIn = math_min( 1, ( age - dimStart ) / ( drainStart - dimStart ) )
    local easedIn = 1 - ( 1 - fadeIn ) ^ 2
    local scale = Lerp( drainedFraction( age ), dimScale, dimEndScale )

    drawDarkSpot( zap.endPos, zap.targetRadius * scale * easedIn, easedIn )
end

local function transformGhost( ghost, transform )
    if ghost.OrbPose then
        ghost.OrbTransform = transform
        ghost:InvalidateBoneCache()
        ghost:SetupBones()
    else
        ghost:EnableMatrix( "RenderMultiply", ghost.OrbToLocal * transform * ghost.OrbToWorld )
    end
end

local function drawGhost( zap, age )
    local ghost = zap.ghost
    if not IsValid( ghost ) then return end
    if age >= drainEnd then return end

    local drained = drainedFraction( age )
    local thickness = math_max( drainMinScale, 1 - drained )
    local drift = zap.drainAxis * zap.targetRadius * drainDrift * drained

    drainScale.x = 1 + ( drainStretch - 1 ) * drained
    drainScale.y = thickness
    drainScale.z = thickness

    -- squeezes the ghost toward the bolt and stretches it up the channel, in world space
    local squeeze = Matrix()
    squeeze:Translate( zap.endPos + drift )
    squeeze:Rotate( zap.drainAngle )
    squeeze:Scale( drainScale )

    transformGhost( ghost, squeeze * zap.strikeToLocal )

    render.SuppressEngineLighting( true )
    render.MaterialOverride( ghostMat )
    ghost:DrawModel()
    render.MaterialOverride()
    render.SuppressEngineLighting( false )
end

local function drawDrain( zap, age )
    if zap.targetIsOrb then return end

    local flashSize = zap.targetRadius * contactFlashScale
    local closureSize = zap.targetRadius * closureFlashScale

    drawDim( zap, age )
    drawGhost( zap, age )
    drawFlashSprite( zap.endPos, flashSize, age, contactFlashDuration )
    drawFlashSprite( zap.endPos, closureSize, age - drainEnd, closureFlashDuration )
end

local function placementMatrix( pos, angles )
    local matrix = Matrix()
    matrix:Translate( pos )
    matrix:Rotate( angles )

    return matrix
end

local function copyPose( target )
    local pose = {}

    target:SetupBones()

    for bone = 0, target:GetBoneCount() - 1 do
        pose[bone] = target:GetBoneMatrix( bone )
    end

    return pose
end

local function replaceTargetWithGhost( zap )
    local target = zap.target
    local ghost = zap.ghost
    if not IsValid( ghost ) then return end

    if not IsValid( target ) then
        ghost:Remove()
        return
    end

    local pos = target:GetPos()
    local angles = target:GetAngles()

    ghost:SetPos( pos )
    ghost:SetAngles( angles )

    -- models with a single bone never rebuild it, so they are squeezed as a whole
    if target:GetBoneCount() > 1 then
        ghost.OrbPose = copyPose( target )
    else
        ghost.OrbToWorld = placementMatrix( pos, angles )
        ghost.OrbToLocal = ghost.OrbToWorld:GetInverseTR()
    end

    target:SetNoDraw( true )
end

local obliteration = {
    whiteDuration = 0.09,
    duration = 0.35,
    flatMat = Material( "models/debug/debugwhite" ),
    identity = Matrix(),
}

local dust = {
    count = 70,
    spawnScale = 0.6,
    minSpeed = 60,
    maxSpeed = 300,
    scatter = 90,
    gravity = Vector( 0, 0, -60 ),
    airResistance = 80,
    minLife = 1.2,
    maxLife = 3,
    minSize = 14,
    maxSize = 40,
    growth = 2.5,
    alpha = 235,
}

local shadow = {
    reachScale = 2.5,
    maxStretch = 0.8,
    lift = 0.5,
    alpha = 1,
    holdDuration = 12,
    fadeDuration = 6,
    maxCount = 16,
}

local shadows = {}

local function emitDust( zap )
    local origin = zap.endPos
    local spawnRadius = zap.targetRadius * dust.spawnScale
    local emitter = ParticleEmitter( origin )

    for _ = 1, dust.count do
        local mote = emitter:Add( "particle/particle_smokegrenade", origin + VectorRand() * spawnRadius )

        if mote then
            local speed = math_Rand( dust.minSpeed, dust.maxSpeed )

            mote:SetVelocity( zap.direction * speed + VectorRand() * dust.scatter )
            mote:SetGravity( dust.gravity )
            mote:SetAirResistance( dust.airResistance )
            mote:SetRoll( math_Rand( 0, 360 ) )

            mote:SetDieTime( math_Rand( dust.minLife, dust.maxLife ) )
            mote:SetColor( 0, 0, 0 )
            mote:SetStartAlpha( dust.alpha )
            mote:SetEndAlpha( 0 )
            local size = math_Rand( dust.minSize, dust.maxSize )

            mote:SetStartSize( size )
            mote:SetEndSize( size * dust.growth )
        end
    end

    emitter:Finish()
end

local function drawFlatGhost( ghost, shade, opacity )
    render.SuppressEngineLighting( true )
    render.ResetModelLighting( shade, shade, shade )
    render.MaterialOverride( obliteration.flatMat )
    render.SetBlend( opacity )

    ghost:DrawModel()

    render.SetBlend( 1 )
    render.MaterialOverride()
    render.SuppressEngineLighting( false )
end

local function drawObliteration( zap, age )
    if zap.targetIsOrb then return end

    drawFlashSprite( zap.endPos, zap.targetRadius * contactFlashScale, age, contactFlashDuration )

    local ghost = zap.ghost
    if not IsValid( ghost ) or age >= obliteration.duration then return end

    local isWhiteHot = age < obliteration.whiteDuration
    local charDuration = obliteration.duration - obliteration.whiteDuration
    local charred = math.Clamp( ( age - obliteration.whiteDuration ) / charDuration, 0, 1 )

    transformGhost( ghost, obliteration.identity )
    drawFlatGhost( ghost, isWhiteHot and 1 or 0, 1 - charred )
end

-- shortcut: assumes flat ground at the height of the trace hit, project per surface if shadows on slopes look wrong
local function groundProjection( groundHeight, lightDirection )
    local slideX = lightDirection.x / lightDirection.z
    local slideY = lightDirection.y / lightDirection.z
    local projection = Matrix()

    projection:SetField( 1, 3, -slideX )
    projection:SetField( 1, 4, slideX * groundHeight )
    projection:SetField( 2, 3, -slideY )
    projection:SetField( 2, 4, slideY * groundHeight )
    projection:SetField( 3, 3, 0 )
    projection:SetField( 3, 4, groundHeight )

    return projection
end

local function leaveShadow( zap, now )
    zap.closed = true

    local ghost = zap.ghost
    if not IsValid( ghost ) or not zap.targetIsPlayer then return end

    local tr = util.TraceLine( {
        start = zap.endPos,
        endpos = zap.endPos + scorchDown * zap.targetRadius * shadow.reachScale,
        mask = MASK_SOLID_BRUSHONLY,
    } )

    if not tr.Hit then return end

    local direction = zap.direction
    local away = Vector( direction.x, direction.y, 0 )
    local stretch = math_min( away:Length() / math_max( -direction.z, 0.01 ), shadow.maxStretch )

    away:Normalize()

    local lightDirection = Vector( away.x * stretch, away.y * stretch, -1 )

    transformGhost( ghost, groundProjection( tr.HitPos.z + shadow.lift, lightDirection ) )

    zap.ghost = nil
    table_insert( shadows, { ghost = ghost, created = now } )

    if #shadows > shadow.maxCount then
        table_remove( shadows, 1 ).ghost:Remove()
    end
end

local function drawShadows( now )
    for index = #shadows, 1, -1 do
        local entry = shadows[index]
        local fading = ( now - entry.created - shadow.holdDuration ) / shadow.fadeDuration

        if fading >= 1 or not IsValid( entry.ghost ) then
            if IsValid( entry.ghost ) then entry.ghost:Remove() end
            table_remove( shadows, index )
        else
            drawFlatGhost( entry.ghost, 0, shadow.alpha * ( 1 - math_max( 0, fading ) ) )
        end
    end
end

local function strike( zap, now )
    zap.struck = true
    if zap.targetIsOrb then return end

    replaceTargetWithGhost( zap )
    flashScreen( zap, now )

    if zap.isDrain then
        emitInflow( zap )
    else
        emitDust( zap )
    end
end

local function closeDrain( zap )
    zap.closed = true
    if zap.targetIsOrb then return end

    scorchSurface( zap.endPos, scorchDown, zap.targetRadius )
    emitSmoke( zap )
    emitAsh( zap )
end

local function buildCracks( origin, direction )
    local cracks = {}

    for i = 1, crackCount do
        local heading = ( direction + VectorRand() * crackSpread ):GetNormalized()
        local length = math_Rand( crackMinLength, crackMaxLength )

        local points = { origin }
        buildPath( points, origin, origin + heading * length, crackSegmentLength )

        cracks[i] = { points = points, widthScale = 1 }
    end

    return cracks
end

local function drawRupture( zap, strength )
    local darkness = math_min( 1, strength )
    local flicker = math_Rand( ruptureMinFlicker, 1 )
    local origin = zap.startPos + VectorRand() * ruptureJitter

    drawDarkSpot( origin, ruptureShadowSize * flicker, darkness )

    render_SetMaterial( beamMat )
    drawVoid( buildCracks( zap.startPos, zap.direction ), crackWidth, darkness )
end

local function stepLeader( zap, now, progress )
    local span = zap.endPos - zap.startPos
    local reach = Lerp( progress, leaderMinReach, 1 ) * math_Rand( leaderReachJitter, 1 )
    local scatter = VectorRand() * span:Length() * leaderScatter * ( 1 - progress )
    local tip = zap.startPos + span * reach + scatter

    zap.leaderTrunk, zap.leaderBranches = buildBolt( zap.orbPos, zap.startPos, tip, leaderBranchChance )
    zap.nextLeaderStep = now + leaderStepInterval
end

local function drawLeader( zap, now )
    local progress = 1 - ( zap.strikeAt - now ) / zap.leaderDuration
    local brightness = leaderBrightness * math_Rand( leaderMinFlicker, 1 )

    if now >= zap.nextLeaderStep then stepLeader( zap, now, progress ) end
    leaderDarkness = math_max( leaderDarkness, proximity( zap ) * progress )

    drawRupture( zap, progress )
    drawPaths( zap.leaderTrunk, leaderCoreWidth, zap, brightness, 0 )
    drawPaths( zap.leaderBranches, leaderCoreWidth, zap, brightness, 0 )
end

local function poseGhost( ghost, boneCount )
    local pose = ghost.OrbPose
    local transform = ghost.OrbTransform
    if not pose or not transform then return end

    for bone = 0, boneCount - 1 do
        local matrix = pose[bone]

        if matrix then
            ghost:SetBoneMatrix( bone, transform * matrix )
        end
    end
end

local function createGhost( target )
    if target.IsOrb then return end

    local model = target:GetModel()
    if not model or not util.IsValidModel( model ) then return end

    local ghost = ClientsideModel( model, RENDERGROUP_TRANSLUCENT )
    if not IsValid( ghost ) then return end

    ghost:SetNoDraw( true )
    ghost:SetSkin( target:GetSkin() )
    ghost:AddCallback( "BuildBonePositions", poseGhost )

    for i = 0, target:GetNumBodyGroups() - 1 do
        ghost:SetBodygroup( i, target:GetBodygroup( i ) )
    end

    return ghost
end

local function removeZap( index )
    local zap = zaps[index]

    if IsValid( zap.ghost ) then zap.ghost:Remove() end
    if IsValid( zap.target ) then zap.target:SetNoDraw( false ) end

    table_remove( zaps, index )
end

local function drawStrike( zap, now, age )
    if not zap.struck then strike( zap, now ) end

    local brightness = channelBrightness( zap, age )
    local whiteness = channelWhiteness( zap, age )
    local widthScale = afterglowWidthScale + ( 1 - afterglowWidthScale ) * brightness
    local branchBrightness = branchFlashBrightness * ( 1 - age / branchFlashDuration )

    if zap.isDrain then
        if not zap.closed and age >= drainEnd then closeDrain( zap ) end
        drawDrain( zap, age )
    else
        if not zap.closed and age >= obliteration.duration then leaveShadow( zap, now ) end
        drawObliteration( zap, age )
    end

    drawRupture( zap, brightness )
    drawPaths( zap.trunk, coreWidth * widthScale, zap, brightness, whiteness )

    if branchBrightness > 0 then
        drawPaths( zap.branches, coreWidth, zap, branchBrightness, whiteness )
    end
end

local warp = {
    emergeSize = 34,
    emergeAmount = 0.06,
    rippleDuration = 0.25,
    rippleStartScale = 0.8,
    rippleEndScale = 2.2,
    rippleAmount = 0.04,    color = Color( 255, 255, 255 ),
    mat = CreateMaterial( "TheOrb_ZapDistortion", "Refract", {
        ["$normalmap"] = "particle/warp1_normal",
        ["$dudvmap"] = "particle/warp1_dudv",
        ["$refractamount"] = "0",
        ["$bluramount"] = "0",
        ["$vertexalpha"] = "1",
        ["$vertexcolor"] = "1",
        ["$translucent"] = "1",
        ["$forcerefract"] = "1",
        ["$nofog"] = "1",
        ["$nocull"] = "1",
    } ),
}

local function drawWarp( pos, size, amount )
    if amount <= 0 then return end

    warp.mat:SetFloat( "$refractamount", amount )
    render.SetMaterial( warp.mat )
    render.DrawSprite( pos, size, size, warp.color )
end

local function drawWarps( now )
    -- the distortion samples this copy of the frame
    render.UpdateRefractTexture()

    for _, zap in ipairs( zaps ) do
        local age = now - zap.strikeAt

        if age >= 0 then
            drawWarp( zap.startPos, warp.emergeSize, warp.emergeAmount * channelBrightness( zap, age ) )
        end

        if age >= 0 and age < warp.rippleDuration and not zap.targetIsOrb then
            local spread = age / warp.rippleDuration
            local scale = warp.rippleStartScale + ( warp.rippleEndScale - warp.rippleStartScale ) * spread

            drawWarp( zap.endPos, zap.targetRadius * scale, warp.rippleAmount * ( 1 - spread ) )
        end
    end
end

local function drawZaps( _, isDrawingSkybox, isDrawing3DSkybox )
    if isDrawingSkybox or isDrawing3DSkybox then return end

    local now = CurTime()

    drawShadows( now )

    if #zaps == 0 then return end
    if not beamTexturesDrawn then drawBeamTextures() end

    drawWarps( now )

    for z = #zaps, 1, -1 do
        local zap = zaps[z]
        local age = now - zap.strikeAt

        if age > zap.lifetime then
            removeZap( z )
        elseif age < 0 then
            drawLeader( zap, now )
        else
            drawStrike( zap, now, age )
        end
    end
end

hook.Add( "PostDrawTranslucentRenderables", "TheOrb_DrawZaps", drawZaps )

local function addZap( orb, target, isDrain )
    local endPos = target:WorldSpaceCenter()
    if target:IsPlayer() then
        endPos = target:EyePos() - plyNegativeOffset
    end

    local orbPos = orb:GetPos()
    local direction = ( endPos - orbPos ):GetNormalized()
    local startPos = orbPos + direction * orb:OBBMaxs().x

    local energy = orb:GetEnergyColor()
    local hotColor = Color( ( energy.x + 255 ) / 2, ( energy.y + 255 ) / 2, ( energy.z + 255 ) / 2 )

    local trunk, branches = buildBolt( orbPos, startPos, endPos, branchChance )
    local strokes, lifetime = buildStrokes()

    local ghost = createGhost( target )
    local drainAngle = ( -direction ):Angle()

    table_insert( zaps, {
        startPos = startPos,
        endPos = endPos,
        orbPos = orbPos,
        target = target,
        targetIsOrb = target.IsOrb,
        targetIsPlayer = target:IsPlayer(),
        isDrain = isDrain,
        targetRadius = math.Clamp( target:BoundingRadius(), targetMinRadius, targetMaxRadius ),
        ghost = ghost,
        drainAxis = -direction,
        drainAngle = drainAngle,
        strikeToLocal = placementMatrix( endPos, drainAngle ):GetInverseTR(),
        direction = direction,
        color = Color( energy.x, energy.y, energy.z ),
        hotColor = hotColor,
        trunk = trunk,
        branches = branches,
        strokes = strokes,
        lifetime = math_max( lifetime, drainEnd + closureFlashDuration ),
        leaderDuration = orb.ChargeDuration,
        strikeAt = CurTime() + orb.ChargeDuration,
        nextLeaderStep = 0,
    } )
end

net.Receive( "TheOrb_Zap", function()
    local orb = net.ReadEntity()
    if not IsValid( orb ) then return end
    if not orb.StartZap then return end

    local target = net.ReadEntity()
    if not IsValid( target ) then return end

    if target:IsPlayer() then
        target.DiedFromOrb = true
    end

    addZap( orb, target, net.ReadBool() )
    orb:StartZap( target )
end )

hook.Add( "CreateClientsideRagdoll", "TheOrb_ZapRagdoll", function( ent, ragdoll )
    if not ent.DiedFromOrb then return end

    ragdoll:SetNoDraw( true )
    ent.DiedFromOrb = false
end )
