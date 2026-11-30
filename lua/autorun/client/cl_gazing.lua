local rawget = rawget
local rawset = rawset
local IsValid = IsValid
local EyeAngles = EyeAngles
local LocalPlayer = LocalPlayer
local util_ScreenShake = util.ScreenShake

local table_insert = table.insert

local math_max = math.max
local math_abs = math.abs
local math_ceil = math.ceil
local math_Rand = math.Rand
local math_rad = math.rad
local math_sin = math.sin
local math_cos = math.cos
local math_random = math.random
local math_randomseed = math.randomseed

local render_Clear = render.Clear
local render_AddBeam = render.AddBeam
local render_EndBeam = render.EndBeam
local render_GetBlend = render.GetBlend
local render_SetBlend = render.SetBlend
local render_StartBeam = render.StartBeam
local render_RenderView = render.RenderView
local render_SetMaterial = render.SetMaterial
local render_ClearStencil = render.ClearStencil
local render_PopRenderTarget = render.PopRenderTarget
local render_SetLightingMode = render.SetLightingMode
local render_PushRenderTarget = render.PushRenderTarget
local render_MaterialOverride = render.MaterialOverride
local render_SetStencilEnable = render.SetStencilEnable
local render_SetStencilTestMask = render.SetStencilTestMask
local render_OverrideDepthEnable = render.OverrideDepthEnable
local render_SetStencilWriteMask = render.SetStencilWriteMask
local render_DrawTextureToScreen = render.DrawTextureToScreen
local render_WorldMaterialOverride = render.WorldMaterialOverride
local render_BrushMaterialOverride = render.BrushMaterialOverride
local render_ModelMaterialOverride = render.ModelMaterialOverride
local render_SetStencilFailOperation = render.SetStencilFailOperation
local render_SetStencilPassOperation = render.SetStencilPassOperation
local render_SetStencilReferenceValue = render.SetStencilReferenceValue
local render_SetStencilZFailOperation = render.SetStencilZFailOperation
local render_SetStencilCompareFunction = render.SetStencilCompareFunction

local STENCIL_KEEP = STENCIL_KEEP
local STENCIL_NEVER = STENCIL_NEVER
local STENCIL_REPLACE = STENCIL_REPLACE
local IMAGE_FORMAT_RGBA8888 = IMAGE_FORMAT_RGBA8888
local MATERIAL_RT_DEPTH_SHARED = MATERIAL_RT_DEPTH_SHARED

local surface_SetDrawColor = surface.SetDrawColor
local surface_DrawPoly = surface.DrawPoly

local cam_End3D2D = cam.End3D2D
local cam_Start3D2D = cam.Start3D2D

local colorBlack = Color( 0, 0, 0 )
local vecZero = Vector( 0, 0, 0 )

local peakVolume = 8
local screamSoundPath = "ambient/levels/citadel/citadel_ambient_scream_loop1.wav"
local chantStartVolume = 0.1
local chantFadeDuration = 0.5
local chantFullVolumeDistance = 3000
local peakLightShake = 4.5
local peakHeavyShake = 4

local bloomDarken = 0.6
local bloomMultiply = 0
local bloomColorMultiply = 1
local bloomPasses = 1
local bloomR = 0.25

local beamMat = Material( "effects/tp_eyefx/tpeye" )
local linesMat = Material( "models/XQM/LightLinesRed_tool" )
local lineworldModelMat = Material( "models/shadertest/shader4" )

-- TODO: Make this var shared somehow
local maxGazeDuration = 21.15

local beamPointSpacing = 80
local beamCenterWidth = 32
local beamMinJitter = 2.45
local beamMaxJitter = 7.7
local playerEyeDrop = Vector( 0, 0, 10 )

local chantSound
local screamSound
local passiveNoise

local function gazeBeamPoints( orb, ply )
    local startPos = orb:GetPos()
    local endPos = ply:EyePos() - playerEyeDrop

    local distance = startPos:Distance( endPos )
    local gapCount = math_max( 1, math_ceil( distance / beamPointSpacing ) )
    local points = { startPos }

    for i = 1, gapCount - 1 do
        local onLine = LerpVector( i / gapCount, startPos, endPos )
        local jitter = VectorRand() * math_Rand( beamMinJitter, beamMaxJitter )

        table_insert( points, onLine + jitter )
    end

    table_insert( points, endPos )

    return points
end

local function resetStencils()
    render_SetStencilWriteMask( 0xFF )
    render_SetStencilTestMask( 0xFF )
    render_SetStencilReferenceValue( 0 )
    render_SetStencilCompareFunction( STENCIL_ALWAYS )
    render_SetStencilPassOperation( STENCIL_KEEP )
    render_SetStencilFailOperation( STENCIL_KEEP )
    render_SetStencilZFailOperation( STENCIL_KEEP )
    render_ClearStencil()
end

local function makeRift( radius, seg, existingPoly, shapeSeed, timeFactor )
    local cir = existingPoly or {}
    local minRadMod = 0.8
    local maxRadMod = 1.2
    local radModifiers = {}

    shapeSeed = shapeSeed or math_random( 1, 10000 )

    if not existingPoly then
        table_insert( cir, { x = 0, y = 0, u = 0.5, v = 0.5 } )
    end

    -- Generate random radius modifiers for each segment
    for i = 0, seg do
        math_randomseed( shapeSeed + i )
        radModifiers[i] = minRadMod + math_random() * ( maxRadMod - minRadMod )
    end

    local a, sin_a, cos_a, segRadius
    for i = 0, seg do
        a = math_rad( ( i / seg ) * -360 )
        sin_a = math_sin( a )
        cos_a = math_cos( a )

        -- Smooth the radius by averaging with neighboring segments
        local averageRadius = radModifiers[i]
        local neighborCount = 1

        local prevIndex, nextIndex
        for n = 1, 2 do
            prevIndex = ( i - n ) % ( seg + 1 )
            nextIndex = ( i + n ) % ( seg + 1 )

            averageRadius = averageRadius + radModifiers[prevIndex] + radModifiers[nextIndex]
            neighborCount = neighborCount + 2
        end

        averageRadius = averageRadius / neighborCount
        segRadius = radius * Lerp( 0.6, radModifiers[i], averageRadius )

        -- Apply sine and cosine waves to create a random rift-like shape
        math_randomseed( shapeSeed )
        local frequency1 = math_random( 6, 8 )
        local frequency2 = math_random( 6, 8 )
        local amplitude1 = 0.1 + 0.2 * math_random()
        local amplitude2 = 0.1 + 0.2 * math_random()

        local wave1 = 1 + amplitude1 * math_sin( frequency1 * a + timeFactor )
        local wave2 = 1 + amplitude2 * math_cos( frequency2 * a + timeFactor )

        segRadius = segRadius * wave1 * wave2

        if existingPoly then
            cir[i + 2] = {
                x = sin_a * segRadius,
                y = cos_a * segRadius,
                u = sin_a / 2 + 0.5,
                v = cos_a / 2 + 0.5
            }
        else
            table_insert( cir, {
                x = sin_a * segRadius,
                y = cos_a * segRadius,
                u = sin_a / 2 + 0.5,
                v = cos_a / 2 + 0.5
            } )
        end
    end

    if not existingPoly then
        a = math_rad( 0 )
        table_insert( cir, {
            x = math_sin( a ) * radius,
            y = math_cos( a ) * radius,
            u = math_sin( a ) / 2 + 0.5,
            v = math_cos( a ) / 2 + 0.5
        } )
    end

    return cir, shapeSeed
end

local function scaleRift( existingRift, scaleFactor )
    local scaledRiftPoly = {}

    for i, vertex in ipairs( existingRift ) do
        rawset( scaledRiftPoly, i, {
            x = vertex.x * scaleFactor,
            y = vertex.y * scaleFactor,
            u = vertex.u,
            v = vertex.v
        } )
    end

    return scaledRiftPoly
end

local baseRift
local riftSeed
local lastRiftUpdate = 0
local function getRift( intensity )
  if not baseRift or CurTime() > lastRiftUpdate + engine.TickInterval() then
      baseRift, riftSeed = makeRift( 1500, 200, baseRift, riftSeed, CurTime() / 2.5 )
      lastRiftUpdate = CurTime()
  end

  return scaleRift( baseRift, intensity )
end


local isDrawingLineWorld = false
local renderViewParams = { drawviewmodel = false, drawhud = false, }

local function createLineWorldRT()
    local width = ScrW()
    local height = ScrH()

    return GetRenderTargetEx(
        "the_orb_lineworld_" .. width .. "x" .. height, width, height,
        RT_SIZE_OFFSCREEN,
        MATERIAL_RT_DEPTH_SHARED,
        0,
        0,
        IMAGE_FORMAT_RGBA8888
    )
end

local lineWorldRT = createLineWorldRT()

hook.Add( "OnScreenSizeChanged", "TheOrb_ResizeLineWorld", function()
    lineWorldRT = createLineWorldRT()
end )

local function drawOrbOverlay( orb, intensity )
    if isDrawingLineWorld then return end

    local trace = LocalPlayer():GetEyeTrace()
    local orbPos = orb:GetPos()
    local camAngle = EyeAngles()
    camAngle.roll = 0
    camAngle:RotateAroundAxis( camAngle:Up(), -90 )
    camAngle:RotateAroundAxis( camAngle:Forward(), 90 )

    local camPos = orbPos + ( trace.Normal * ( orb:BoundingRadius() - 3 ) )

    -- Create the line world
    render_PushRenderTarget( lineWorldRT )
        render_Clear( 0, 0, 0, 255, true, true )

        -- Setup material overrides
        render.SetShadowsDisabled( true )
        render.SuppressEngineLighting( true )
        render_WorldMaterialOverride( linesMat )
        render_BrushMaterialOverride( linesMat )
        render_MaterialOverride( lineworldModelMat )
        render_ModelMaterialOverride( lineworldModelMat )

        -- Draw the line world
        isDrawingLineWorld = true
        render_RenderView( renderViewParams )
        isDrawingLineWorld = false

        -- Reset overrides
        render.SetShadowsDisabled( false )
        render.SuppressEngineLighting( false )
        render_MaterialOverride( nil )
        render_WorldMaterialOverride( nil )
        render_BrushMaterialOverride( nil )
        render_ModelMaterialOverride( nil )
    render_PopRenderTarget()

    resetStencils()

    -- Prepare outer container poly
    local riftPoly = getRift( intensity )

    cam_Start3D2D( camPos, camAngle, 1 )
        surface_SetDrawColor( 255, 255, 255, 255 )
        render.SetColorMaterialIgnoreZ()
        surface_DrawPoly( scaleRift( riftPoly, 1.0075 ) )
    cam_End3D2D()

    -- Enable stencil
    render_SetStencilEnable( true )
    render_SetStencilWriteMask( 0xFF )
    render_SetStencilTestMask( 0xFF )
    render_SetStencilReferenceValue( 1 )
    render_SetStencilCompareFunction( STENCIL_NEVER )
    render_SetStencilFailOperation( STENCIL_REPLACE )
    render_SetStencilZFailOperation( STENCIL_KEEP )
    render_SetStencilPassOperation( STENCIL_KEEP )

    -- Draw the growing circle
    cam_Start3D2D( camPos, camAngle, 1 )
        surface_SetDrawColor( 255, 255, 255, 255 )
        draw.NoTexture()
        surface_DrawPoly( riftPoly )
    cam_End3D2D()

    -- Set up stencil to punch through real world
    render_SetStencilCompareFunction( STENCIL_EQUAL )
    render_SetStencilFailOperation( STENCIL_KEEP )

    -- Draw the Lines world
    render_DrawTextureToScreen( lineWorldRT )

    -- Let everything render normally again
    render_SetStencilEnable( false )

    -- Draw Center color shape
    cam_Start3D2D( camPos, camAngle, 1 )
        surface_SetDrawColor( 0, 0, 0, 255 )
        render.SetColorMaterialIgnoreZ()
        surface_DrawPoly( scaleRift( riftPoly, 0.1 ) )

        surface_SetDrawColor( 255, 255, 255, 255 )
        render.SetColorMaterialIgnoreZ()
        surface_DrawPoly( scaleRift( riftPoly, 0.09 ) )
    cam_End3D2D()
end

local function updateBloom( intensity )
    local isLocked = intensity > 0.88

    bloomDarken = isLocked and 0.4 or 1 - ( 0.85 * intensity )
    bloomMultiply = isLocked and 2.75 or 2 * intensity
    bloomColorMultiply = 1.75 * intensity
    bloomPasses = isLocked and 3 or 2 * intensity
    bloomR = isLocked and 0.5 or intensity
end

local function adjustForGaze( intensity )
    if chantSound then
        local orb = LocalPlayer():GetNW2Entity( "TheOrb_GazingAt" )
        if IsValid( orb ) then chantSound:SetPos( orb:GetPos() ) end

        chantSound:SetVolume( intensity * peakVolume )
    end

    if screamSound:IsPlaying() then
        screamSound:ChangeVolume( intensity * peakVolume, 0 )
    end

    if passiveNoise:IsPlaying() then
        passiveNoise:ChangeVolume( intensity * ( peakVolume / 4 ), 0 )
    end

    local myPos = LocalPlayer():GetPos()

    if intensity >= 0.3 then
        local shakeStrength = intensity * peakLightShake
        util_ScreenShake( myPos, shakeStrength, shakeStrength / 2, 0.05, 0 )
    end

    if intensity >= 0.89 then
        local shakeStrength = intensity * peakHeavyShake
        util_ScreenShake( myPos, shakeStrength, shakeStrength / 2, 0.1, 0 )
    end
end

local isGazing = false
local fadingChant

local function fadeOutChant( audio )
    if IsValid( fadingChant ) then fadingChant:Stop() end
    fadingChant = audio

    local startVolume = audio:GetVolume()
    local startTime = RealTime()

    timer.Create( "TheOrb_ChantFade", 0, 0, function()
        local remaining = 1 - ( RealTime() - startTime ) / chantFadeDuration

        if remaining > 0 and IsValid( audio ) then
            audio:SetVolume( startVolume * remaining )
            return
        end

        if IsValid( audio ) then audio:Stop() end
        timer.Remove( "TheOrb_ChantFade" )
    end )
end

local function playChant( audio )
    if not IsValid( audio ) then return end

    if not isGazing then
        audio:Stop()
        return
    end

    if chantSound then chantSound:Stop() end
    chantSound = audio

    local orb = LocalPlayer():GetNW2Entity( "TheOrb_GazingAt" )
    if IsValid( orb ) then audio:SetPos( orb:GetPos() ) end

    audio:Set3DFadeDistance( chantFullVolumeDistance, 0 )
    audio:SetVolume( chantStartVolume )
    audio:Play()
end

local function checkIsGazing()
    if not IsValid( LocalPlayer() ) then return end
    local hasFlag = LocalPlayer():GetNW2Bool( "TheOrb_IsGazing" )
    local target = LocalPlayer():GetEyeTrace().Entity
    local isLooking = target and target.IsOrb

    return hasFlag and isLooking
end

local function gazeIntensity( ply )
    ply = ply or LocalPlayer()
    local started = ply:GetNW2Float( "TheOrb_StartedGazing", CurTime() )
    if started == 0 then return 0 end

    local diff = CurTime() - started
    local intensity = diff / maxGazeDuration

    return intensity
end

local function calcView( _, pos, angles, fov )
    if not isGazing then
        hook.Remove( "CalcView", "TheOrb_Gazing" )
        return
    end

    local intensity = gazeIntensity()

    local newFov = fov * ( 1 - intensity )
    newFov = math_max( 10, newFov )

    local view = {
        origin = pos,
        angles = angles,
        fov = newFov,
        drawviewer = false
    }

    return view
end

local function screenEffects()
    if not isGazing then
        hook.Remove( "RenderScreenspaceEffects", "TheOrb_Gazing" )
        return
    end

    local intensity = gazeIntensity()

    if intensity > 0.88 then
        DrawSharpen( 3, 2 )
    else
        DrawBloom( bloomDarken, bloomMultiply, 12, 9, bloomPasses, bloomColorMultiply, bloomR, 0.25, 0.25 )
    end
end

local function drawGazingPlayer( ply )
    local intensity = gazeIntensity( ply )
    local blend = render_GetBlend()

    render_SetBlend( intensity )
    render_MaterialOverride( linesMat )
    ply:DrawModel()
    render_MaterialOverride()
    render_SetBlend( blend )

    local orb = ply:GetNW2Entity( "TheOrb_GazingAt" )
    if IsValid( orb ) then
        if ply == LocalPlayer() then
            drawOrbOverlay( orb, intensity )
        else
            local points = gazeBeamPoints( orb, ply )
            local pointCount = #points
            local middle = pointCount / 2

            render_StartBeam( pointCount )
            render_SetMaterial( beamMat )

            for i = 1, pointCount do
                local offsetFromMiddle = i - middle
                local beamWidth = beamCenterWidth - math_abs( offsetFromMiddle )

                render_AddBeam( points[i], beamWidth, i / pointCount, color_white )
            end

            render_EndBeam()
        end
    end
end

local function drawLineWorld()
    -- Draw black over the skybox if we're drawing LineWorld
    if not isDrawingLineWorld then return end
    render_OverrideDepthEnable( true, false )
    render_SetLightingMode( 2 )

    -- Start 3D cam centered at the origin
    cam.Start3D( vecZero, EyeAngles() )
        render_Clear( 60, 0, 0, 255, true, false )
    cam.End3D()

    render_OverrideDepthEnable( false, false )
    render_SetLightingMode( 0 )
end

local function drawGazingPlayers( _, skybox, skybox3d )
    if skybox then return end
    if skybox3d then return end
    local plys = player.GetAll()
    local plyCount = #plys

    cam.Start3D()
    for i = 1, plyCount do
        local ply = rawget( plys, i )
        local plyIsGazing = ply:GetNW2Bool( "TheOrb_IsGazing" )

        if plyIsGazing then
            drawGazingPlayer( ply )
        end
    end
    cam.End3D()
end

local function calcMainActivity( ply )
    local plyIsGazing = ply:GetNW2Bool( "TheOrb_IsGazing", false )
    if not plyIsGazing then return end

    local intensity = gazeIntensity( ply )
    if intensity >= 0.1 then
        return ACT_HL2MP_IDLE_ZOMBIE, -1
    end
end

local function gazeTick()
    local wasGazing = isGazing
    local isNowGazing = checkIsGazing()

    if not wasGazing and not isNowGazing then return end

    if wasGazing and isNowGazing then
        local intensity = gazeIntensity()
        adjustForGaze( intensity )
        updateBloom( intensity )
        return
    end

    if isNowGazing then
        -- just started looking
        isGazing = true
        sound.PlayFile( "sound/the_orb/chant.mp3", "3d mono", playChant )

        screamSound = screamSound or CreateSound( LocalPlayer(), screamSoundPath )
        screamSound:Stop()

        passiveNoise = passiveNoise or CreateSound(
            LocalPlayer(),
            "synth/brown_noise.wav"
        )
        passiveNoise:PlayEx( 0.1, 100 )
        passiveNoise:SetSoundLevel( 120 )

        timer.Create( "TheOrb_DelayScreaming", 8, 1, function()
            screamSound:PlayEx( 0.1, 100 )
            screamSound:SetSoundLevel( 140 )
        end )

        LocalPlayer():SetDSP( 16, false )

        hook.Add( "CalcView", "TheOrb_Gazing", calcView )
        hook.Add( "RenderScreenspaceEffects", "TheOrb_Gazing", screenEffects )
        hook.Add( "PreDrawHalos", "TheOrb_Gazing", function()
            halo.Add( { LocalPlayer():GetNW2Entity( "TheOrb_GazingAt" ) }, colorBlack, 2, 2, 8, false, true )
        end )
        hook.Add( "HUDShouldDraw", "TheOrb_Gazing", function()
            return false
        end )

    else
        -- just looked away
        isGazing = false
        hook.Remove( "CalcView", "TheOrb_Gazing" )
        hook.Remove( "RenderScreenspaceEffects", "TheOrb_Gazing" )
        hook.Remove( "HUDShouldDraw", "TheOrb_Gazing" )
        hook.Remove( "PreDrawHalos", "TheOrb_Gazing" )
        timer.Remove( "TheOrb_DelayScreaming" )

        if chantSound then
            fadeOutChant( chantSound )
            chantSound = nil
        end

        screamSound:Stop()
        passiveNoise:Stop()
        LocalPlayer():SetDSP( 0, true )

        baseRift = nil
        riftSeed = nil
        lastRiftUpdate = 0
    end
end

hook.Add( "TheOrb_OrbAdded", "TheOrb_OrbAdded", function()
    hook.Add( "Tick", "TheOrb_Gazing", gazeTick )
    hook.Add( "CalcMainActivity", "TheOrb_Gazing", calcMainActivity )
    hook.Add( "PostDrawTranslucentRenderables", "TheOrb_Gazing", drawGazingPlayers )
    hook.Add( "PostDraw2DSkyBox", "TheOrb_LineWorld", drawLineWorld )
end )

hook.Add( "TheOrb_LastOrbRemoved", "TheOrb_LastOrbRemoved", function()
    timer.Simple( 0, function() -- Delay so the tick hook can finish
        hook.Remove( "Tick", "TheOrb_Gazing" )
    end )

    hook.Remove( "CalcMainActivity", "TheOrb_Gazing" )
    hook.Remove( "PostDrawTranslucentRenderables", "TheOrb_Gazing" )
    hook.Remove( "PostDraw2DSkyBox", "TheOrb_LineWorld" )
end )
