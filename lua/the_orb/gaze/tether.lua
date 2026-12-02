---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.tether = gaze.tether or {}

local tether = gaze.tether
local orbDraw = TheOrbDraw
local paintVertex = orbDraw.paintVertex

local Lerp = Lerp
local EyePos = EyePos
local CurTime = CurTime
local EyeAngles = EyeAngles

local math_min = math.min
local math_max = math.max
local math_sin = math.sin
local math_cos = math.cos
local math_ceil = math.ceil
local math_sqrt = math.sqrt
local math_Rand = math.Rand
local math_Clamp = math.Clamp

local mesh_Begin = mesh.Begin
local mesh_End = mesh.End

local cam_End3D = cam.End3D
local cam_Start3D = cam.Start3D

local render_SetBlend = render.SetBlend
local render_SetMaterial = render.SetMaterial
local render_MaterialOverride = render.MaterialOverride
local render_ResetModelLighting = render.ResetModelLighting

local tau = math.pi * 2
local fullShade = 255
local overheadLevelLength = 0.03
local reachProgress = 0.16
local extendedAtReach = 0.5
local searchRadius = 26
local searchLowReach = 0.6
local searchSpeed = 9
local searchRateX = 1
local searchRateY = 1.3
local searchRateZ = 0.8

local headBone = "ValveBiped.Bip01_Head1"
local eyeLift = 3

local strandCount = 24
local fewestStrands = 3
local headScatter = 3
local strandSpread = 0.8
local strandFaintestHeat = 0.4
local strandRestShade = 0.35
local strandRestAlpha = 0.55
local dashCount = 3
local dashLength = 0.12
local dashSlowestRate = 0.3
local dashFastestRate = 0.5
local dashFadeSpan = 0.06

local flakeSizePower = 3
local flakeLongest = 5
local flakeSlimmestWaist = 0.2
local flakeFattestWaist = 0.7
local flakeMostLopsided = 0.35
local flakeCount = 90
local flakeGrowthPower = 1.5
local flakeSlowestRate = 0.25
local flakeFastestRate = 0.5
local longestFlight = 1 / flakeSlowestRate
local takenProgress = 0.97
local departureDelay = 0.1
local flakeEasePower = 3
local flakeBendPower = 6
local flakeFadeIn = 0.08
local flakeShortest = 1
local flakeStretchPerSpeed = 0.035
local flakeLongestStreak = 14
local flakeNarrowest = 0.2
local flakeWidest = 1.2
local flakeEmberChance = 0.3
local flakeFaintestHeat = 0.4
local flakeOrbScatter = 0.6
local bodyHalfWidth = 4
local bodyTop = 4
local bodyBottom = -12

local victimMark = 1
local victimDarkest = 0.88
local victimDarkenPower = 0.8
local faintestMark = 0.02
local rimShift = 0.05
local rimBrightness = 0.35
local linesFaintest = 0.5
local linesStartAboveHead = 10

local flatMat = Material( "models/debug/debugwhite" )
local linesMat = Material( "models/XQM/LightLinesRed_tool" )
local emberMat = orbDraw.createPaintMaterial( "TheOrb_TetherEmber" )

local pacDrawTypes = { "opaque", "translucent" }
local strands = {}
local flakes = {}

local worldUp = Vector( 0, 0, 1 )
local tint = Vector()
local noLight = Vector()
local rimLight = Vector()
local axis = Vector()
local rimAngles = Angle()

local now = 0
local arrival = 0
local growth = 0
local reach = 0
local extension = 0
local searching = 0
local claim = 0
local taking = 0
local dashFade = 0

---@type number? when the victim died, while their last pieces are still in flight
local departedAt

---@class TheOrbGaze.DepartedStream
---@field orb TheOrb
---@field head Vector
---@field seenAt number
---@field wasTaken boolean the gaze was nearly complete when the victim was last drawn

---@type table<Player, TheOrbGaze.DepartedStream>
local streams = {}

local sideX, sideY, sideZ = 0, 0, 0
local riseX, riseY, riseZ = 0, 0, 0
local lineStartX, lineStartY, lineStartZ = 0, 0, 0
local lineEndX, lineEndY, lineEndZ = 0, 0, 0

local function buildStrands()
    for i = 1, strandCount do
        local endAngle = math_Rand( 0, tau )
        local endReach = math_Rand( 0, 1 )

        strands[i] = {
            startX = math_Rand( -headScatter, headScatter ),
            startY = math_Rand( -headScatter, headScatter ),
            startZ = math_Rand( -headScatter, headScatter ),
            endSide = math_cos( endAngle ) * endReach,
            endRise = math_sin( endAngle ) * endReach,
            heat = math_Rand( strandFaintestHeat, 1 ),
            rate = math_Rand( dashSlowestRate, dashFastestRate ),
            phase = math_Rand( 0, 1 ),
        }
    end
end

local function buildFlakes()
    for i = 1, flakeCount do
        local endAngle = math_Rand( 0, tau )
        local endReach = math_Rand( 0, flakeOrbScatter )
        local isEmber = math_Rand( 0, 1 ) < flakeEmberChance
        local size = math_Rand( 0, 1 ) ^ flakeSizePower

        flakes[i] = {
            startX = math_Rand( -bodyHalfWidth, bodyHalfWidth ),
            startY = math_Rand( -bodyHalfWidth, bodyHalfWidth ),
            startZ = math_Rand( bodyBottom, bodyTop ),
            endSide = math_cos( endAngle ) * endReach,
            endRise = math_sin( endAngle ) * endReach,
            length = Lerp( size, flakeShortest, flakeLongest ),
            width = Lerp( size, flakeNarrowest, flakeWidest ),
            waist = math_Rand( flakeSlimmestWaist, flakeFattestWaist ),
            lopsided = math_Rand( flakeMostLopsided, 1 ),
            heat = isEmber and math_Rand( flakeFaintestHeat, 1 ) or 0,
            rate = math_Rand( flakeSlowestRate, flakeFastestRate ),
            phase = math_Rand( 0, 1 ),
        }
    end
end

buildStrands()
buildFlakes()

local function startFrame( orb, progress )
    now = CurTime()
    arrival = math_min( progress / gaze.arrivalProgress, 1 )
    growth = math_min( progress / gaze.intensifyProgress, 1 )
    reach = math_min( progress / reachProgress, 1 )
    extension = math_min( reach / extendedAtReach, 1 )
    searching = math_min( ( 1 - reach ) / ( 1 - extendedAtReach ), 1 )
    claim = math_Clamp( ( progress - reachProgress ) / ( gaze.lockProgress - reachProgress ), 0, 1 )
    taking = math_Clamp( ( progress - gaze.lockProgress ) / ( 1 - gaze.lockProgress ), 0, 1 )
    dashFade = math_min( math.abs( progress - gaze.lockProgress ) / dashFadeSpan, 1 )

    tint:Set( orb:GetEnergyColor() )
    tint:Div( fullShade )

    emberMat:SetVector( "$color", tint )
end

local function headPosition( ply )
    local bone = ply:LookupBone( headBone )
    if not bone then return ply:EyePos() end

    local pos = ply:GetBonePosition( bone )
    pos.z = pos.z + eyeLift

    return pos
end

local function applyLook( material, blend, flatLight )
    render_MaterialOverride( material )
    render.ModelMaterialOverride( material )
    render_SetBlend( blend )
    render.SuppressEngineLighting( flatLight ~= nil )

    if flatLight then render_ResetModelLighting( flatLight.x, flatLight.y, flatLight.z ) end
end

local function drawPacOutfit( ply, material, blend, flatLight )
    pac.drawing_motionblur_alpha = blend

    for _, drawType in ipairs( pacDrawTypes ) do
        applyLook( material, blend, flatLight )
        pac.RenderOverride( ply, drawType )
    end

    pac.drawing_motionblur_alpha = false
end

---@param flatLight Vector? one flat light colour for the whole body, or nil for the map's lighting
local function drawBody( ply, material, blend, flatLight )
    applyLook( material, blend, flatLight )
    ply:DrawModel()

    local hasPacOutfit = ply.pac_is_drawing and gaze.drawsPacOutfits:GetBool()
    if hasPacOutfit then drawPacOutfit( ply, material, blend, flatLight ) end

    render.ModelMaterialOverride()
end

local function drawSilhouette( ply )
    local darkness = victimDarkest * claim ^ victimDarkenPower

    render.SetStencilReferenceValue( victimMark )
    render.SetStencilCompareFunction( STENCIL_ALWAYS )
    render.SetStencilPassOperation( STENCIL_REPLACE )

    drawBody( ply, flatMat, math_max( darkness, faintestMark ), noLight )

    render.SetStencilPassOperation( STENCIL_KEEP )
end

local function drawRim( ply )
    render.SetStencilCompareFunction( STENCIL_NOTEQUAL )

    rimLight:Set( tint )
    rimLight:Mul( rimBrightness )

    rimAngles:Set( EyeAngles() )
    rimAngles.p = rimAngles.p + rimShift
    rimAngles.y = rimAngles.y + rimShift

    cam_Start3D( EyePos(), rimAngles )
    drawBody( ply, flatMat, claim, rimLight )
    cam_End3D()
end

local function drawClimbingLines( ply, headZ, feetZ )
    local clipHeight = Lerp( claim, headZ + linesStartAboveHead, feetZ )
    local wasClipping = render.EnableClipping( true )

    render.PushCustomClipPlane( worldUp, clipHeight )
    drawBody( ply, linesMat, Lerp( claim, linesFaintest, 1 ) )

    render.PopCustomClipPlane()
    render.EnableClipping( wasClipping )
end

local function drawVictim( ply, headZ, feetZ )
    local blend = render.GetBlend()

    orbDraw.startStencil()

    drawSilhouette( ply )
    drawRim( ply )

    render.SetStencilEnable( false )

    drawClimbingLines( ply, headZ, feetZ )

    render_MaterialOverride()
    render_SetBlend( blend )
end

local function aimAcrossOrb( orbPos, head )
    axis:Set( orbPos )
    axis:Sub( head )
    axis:Normalize()

    local axisX, axisY, axisZ = axis:Unpack()
    local levelLength = math_sqrt( axisX * axisX + axisY * axisY )
    local isOrbOverhead = levelLength < overheadLevelLength

    sideX, sideY, sideZ = 1, 0, 0
    if not isOrbOverhead then sideX, sideY = axisY / levelLength, -axisX / levelLength end

    riseX = axisY * sideZ - axisZ * sideY
    riseY = axisZ * sideX - axisX * sideZ
    riseZ = axisX * sideY - axisY * sideX
end

local function setPath( path, head, orbPos, spread )
    local endSide = path.endSide * spread
    local endRise = path.endRise * spread

    lineStartX = head.x + path.startX
    lineStartY = head.y + path.startY
    lineStartZ = head.z + path.startZ

    lineEndX = orbPos.x + sideX * endSide + riseX * endRise
    lineEndY = orbPos.y + sideY * endSide + riseY * endRise
    lineEndZ = orbPos.z + sideZ * endSide + riseZ * endRise
end

local function lineVertex( along, shade, alpha )
    local x = lineStartX + ( lineEndX - lineStartX ) * along
    local y = lineStartY + ( lineEndY - lineStartY ) * along
    local z = lineStartZ + ( lineEndZ - lineStartZ ) * along

    paintVertex( x, y, z, shade, alpha )
end

local function dashPoint( travelled )
    local towardOrb = math_Clamp( travelled, 0, 1 )
    local along = taking > 0 and towardOrb or 1 - towardOrb

    return math_max( along, 1 - extension )
end

local function searchAroundVictim( strand )
    if searching <= 0 then return end

    local radius = searchRadius * searching
    local angle = now * strand.rate * searchSpeed + strand.phase * tau

    lineStartX = lineStartX + math_sin( angle * searchRateX ) * radius
    lineStartY = lineStartY + math_sin( angle * searchRateY + strand.phase ) * radius
    lineStartZ = lineStartZ + math_cos( angle * searchRateZ ) * radius * searchLowReach
end

local function drawStrand( strand, fade )
    local slide = ( now * strand.rate + strand.phase ) % 1
    local glow = fullShade * strand.heat
    local alpha = fullShade * fade

    lineVertex( 1 - extension, glow * strandRestShade, alpha * strandRestAlpha )
    lineVertex( 1, glow * strandRestShade, alpha * strandRestAlpha )

    for dash = 0, dashCount do
        local front = ( dash + slide ) / dashCount
        local tail = front - dashLength

        lineVertex( dashPoint( tail ), glow * strandRestShade, 0 )
        lineVertex( dashPoint( front ), glow, alpha * dashFade )
    end
end

local function drawStrands( head, orbPos, spread, shown )
    local shownCount = math_ceil( shown )

    mesh_Begin( MATERIAL_LINES, shownCount * ( dashCount + 2 ) )

    for i = 1, shownCount do
        setPath( strands[i], head, orbPos, spread )
        searchAroundVictim( strands[i] )
        drawStrand( strands[i], math_min( shown - i + 1, 1 ) )
    end

    mesh_End()
end

local function flakeAge( flake )
    if not departedAt then return ( now * flake.rate + flake.phase ) % 1 end

    local ageAtDeparture = ( departedAt * flake.rate + flake.phase ) % 1

    return math_min( ageAtDeparture + ( now - departedAt ) * flake.rate, 1 )
end

local function drawFlake( flake, fade, eyeX, eyeY, eyeZ )
    local pathX = lineEndX - lineStartX
    local pathY = lineEndY - lineStartY
    local pathZ = lineEndZ - lineStartZ
    local pathLength = math_sqrt( pathX * pathX + pathY * pathY + pathZ * pathZ )
    local aimX, aimY, aimZ = pathX / pathLength, pathY / pathLength, pathZ / pathLength

    local age = flakeAge( flake )
    local along = age ^ flakeEasePower
    local speed = flakeEasePower * age ^ ( flakeEasePower - 1 ) * flake.rate * pathLength
    local length = math_min( flake.length + speed * flakeStretchPerSpeed, flakeLongestStreak )

    local straightOffset = 1 - along
    local bend = straightOffset ^ flakeBendPower - straightOffset
    local tipX = lineStartX + pathX * along + flake.startX * bend
    local tipY = lineStartY + pathY * along + flake.startY * bend
    local tipZ = lineStartZ + pathZ * along + flake.startZ * bend

    local toEyeX, toEyeY, toEyeZ = eyeX - tipX, eyeY - tipY, eyeZ - tipZ
    local acrossX = aimY * toEyeZ - aimZ * toEyeY
    local acrossY = aimZ * toEyeX - aimX * toEyeZ
    local acrossZ = aimX * toEyeY - aimY * toEyeX
    local acrossLength = math_sqrt( acrossX * acrossX + acrossY * acrossY + acrossZ * acrossZ )
    local halfWidth = flake.width / math_max( acrossLength, 0.001 )

    local waist = length * flake.waist
    local waistX, waistY, waistZ = tipX - aimX * waist, tipY - aimY * waist, tipZ - aimZ * waist
    local narrowHalf = halfWidth * flake.lopsided
    local hasArrived = age >= 1
    local alpha = hasArrived and 0 or fullShade * fade * math_min( age / flakeFadeIn, 1 )
    local glow = fullShade * flake.heat

    local wideX, wideY, wideZ = acrossX * halfWidth, acrossY * halfWidth, acrossZ * halfWidth
    local narrowX, narrowY, narrowZ = acrossX * narrowHalf, acrossY * narrowHalf, acrossZ * narrowHalf

    paintVertex( tipX, tipY, tipZ, glow, alpha )
    paintVertex( waistX + wideX, waistY + wideY, waistZ + wideZ, 0, alpha )
    paintVertex( tipX - aimX * length, tipY - aimY * length, tipZ - aimZ * length, 0, 0 )
    paintVertex( waistX - narrowX, waistY - narrowY, waistZ - narrowZ, 0, alpha )
end

local function drawFlakes( head, orbPos, spread, shown )
    local shownCount = math_ceil( shown )
    if shownCount == 0 then return end

    local eyeX, eyeY, eyeZ = EyePos():Unpack()

    mesh_Begin( MATERIAL_QUADS, shownCount )

    for i = 1, shownCount do
        setPath( flakes[i], head, orbPos, spread )
        drawFlake( flakes[i], math_min( shown - i + 1, 1 ), eyeX, eyeY, eyeZ )
    end

    mesh_End()
end

local function drawStream( orb, head )
    local orbPos = orb:GetPos()
    local spread = orb:GetBallRadius() * growth
    local shownStrands = Lerp( growth, fewestStrands, strandCount ) * arrival
    local shownFlakes = flakeCount * taking ^ flakeGrowthPower

    aimAcrossOrb( orbPos, head )

    render_SetMaterial( emberMat )

    drawStrands( head, orbPos, spread * strandSpread, shownStrands )
    drawFlakes( head, orbPos, orb:GetBallRadius(), shownFlakes )
end

local function rememberStream( ply, orb, head, progress )
    local stream = streams[ply] or { head = Vector() }

    stream.orb = orb
    stream.seenAt = now
    stream.wasTaken = progress >= takenProgress
    stream.head:Set( head )

    streams[ply] = stream
end

local function drawLastPieces( stream )
    local orb = stream.orb

    departedAt = stream.seenAt

    tint:Set( orb:GetEnergyColor() )
    tint:Div( fullShade )
    emberMat:SetVector( "$color", tint )

    aimAcrossOrb( orb:GetPos(), stream.head )

    render_SetMaterial( emberMat )
    drawFlakes( stream.head, orb:GetPos(), orb:GetBallRadius(), flakeCount )

    departedAt = nil
end

---@param orb TheOrb
---@param ply Player the gazing player, as seen by someone else
---@param progress number
function tether.draw( orb, ply, progress )
    if ply:IsDormant() then return end

    local feet = ply:GetPos()
    local head = headPosition( ply )

    startFrame( orb, progress )
    rememberStream( ply, orb, head, progress )

    drawVictim( ply, head.z, feet.z )
    drawStream( orb, head )
end

function tether.drawDepartedStreams()
    now = CurTime()

    for ply, stream in pairs( streams ) do
        local sinceSeen = now - stream.seenAt
        local isStillGazing = sinceSeen < departureDelay
        local isFinished = sinceSeen > longestFlight or not IsValid( stream.orb )

        if isFinished or not ( isStillGazing or stream.wasTaken ) then
            streams[ply] = nil
        elseif not isStillGazing then
            drawLastPieces( stream )
        end
    end
end
