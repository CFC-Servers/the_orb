include( "the_orb/gaze.lua" )
include( "the_orb/draw.lua" )
include( "the_orb/gaze/magnetism.lua" )
include( "the_orb/gaze/lineworld.lua" )
include( "the_orb/gaze/camera.lua" )
include( "the_orb/gaze/rift.lua" )
include( "the_orb/gaze/presence.lua" )

local gaze = TheOrbGaze
local rift = gaze.rift
local camera = gaze.camera
local presence = gaze.presence
local lineWorld = gaze.lineWorld

local IsValid = IsValid
local LocalPlayer = LocalPlayer
local util_ScreenShake = util.ScreenShake

local table_insert = table.insert

local math_max = math.max
local math_abs = math.abs
local math_ceil = math.ceil
local math_Rand = math.Rand

local render_AddBeam = render.AddBeam
local render_EndBeam = render.EndBeam
local render_GetBlend = render.GetBlend
local render_SetBlend = render.SetBlend
local render_StartBeam = render.StartBeam
local render_SetMaterial = render.SetMaterial
local render_MaterialOverride = render.MaterialOverride

local peakVolume = 8
local peakNoiseVolume = peakVolume / 4
local loopStartVolume = 0.1
local loopPitch = 100
local screamSoundLevel = 140
local noiseSoundLevel = 120
local screamDelay = 8
local gazeDsp = 16
local noDsp = 0
local chantStartVolume = 0.1
local chantFadeDuration = 0.5
local chantFullVolumeDistance = 3000

local lightShakeStart = 0.3
local peakLightShake = 3
local lightShakeDuration = 0.05
local peakHeavyShake = 2.8
local heavyShakeDuration = 0.1
local shakeFrequencyPerAmplitude = 0.5
local shakeRadius = 0

local bloomPeakDarkening = 0.85
local bloomPeakMultiply = 2
local bloomPeakColorMultiply = 1.75
local bloomPeakPasses = 2
local bloomBlurWidth = 12
local bloomBlurHeight = 9
local bloomGreen = 0.25
local bloomBlue = 0.25
local lockedSharpenContrast = 3
local lockedSharpenDistance = 2

local tranceAnimationStart = 0.1
local tranceMat = Material( "models/XQM/LightLinesRed_tool" )

local beamMat = Material( "effects/tp_eyefx/tpeye" )
local beamPointSpacing = 80
local beamCenterWidth = 32
local beamMinJitter = 2.45
local beamMaxJitter = 7.7
local playerEyeDrop = Vector( 0, 0, 10 )

local chantSound
local fadingChant
local screamSound
local passiveNoise

local isGazing = false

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

local function updateGazeSounds( intensity )
    if chantSound then
        local orb = LocalPlayer():GetNW2Entity( "TheOrb_GazingAt" )
        if IsValid( orb ) then chantSound:SetPos( orb:GetPos() ) end

        chantSound:SetVolume( intensity * peakVolume )
    end

    if screamSound:IsPlaying() then
        screamSound:ChangeVolume( intensity * peakVolume, 0 )
    end

    if passiveNoise:IsPlaying() then
        passiveNoise:ChangeVolume( intensity * peakNoiseVolume, 0 )
    end
end

local function shakeView( amplitude, duration )
    local frequency = amplitude * shakeFrequencyPerAmplitude
    util_ScreenShake( LocalPlayer():GetPos(), amplitude, frequency, duration, shakeRadius )
end

local function shakeForGaze( intensity )
    if intensity >= lightShakeStart then
        shakeView( intensity * peakLightShake, lightShakeDuration )
    end

    if intensity >= gaze.lockProgress then
        shakeView( intensity * peakHeavyShake, heavyShakeDuration )
    end
end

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

local function drawGazeBloom( progress )
    local darken = 1 - bloomPeakDarkening * progress
    local multiply = bloomPeakMultiply * progress
    local passes = bloomPeakPasses * progress
    local colorMultiply = bloomPeakColorMultiply * progress

    DrawBloom(
        darken, multiply, bloomBlurWidth, bloomBlurHeight, passes,
        colorMultiply, progress, bloomGreen, bloomBlue
    )
end

local function screenEffects()
    local progress = gaze.progress( LocalPlayer() )

    if progress >= gaze.lockProgress then
        DrawSharpen( lockedSharpenContrast, lockedSharpenDistance )
    else
        drawGazeBloom( progress )
    end
end

local function drawTrancedPlayer( ply, intensity )
    local blend = render_GetBlend()

    render_SetBlend( intensity )
    render_MaterialOverride( tranceMat )
    ply:DrawModel()
    render_MaterialOverride()
    render_SetBlend( blend )
end

local function drawGazeBeam( orb, ply )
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

local function drawOwnGaze( orb, progress )
    if lineWorld.isDrawing() then return end

    if rift.isBurning() then
        rift.draw( orb, lineWorld.renderToTexture(), camera.verticalTangent() )
    end

    presence.draw( orb, progress )
end

local function drawGazingPlayer( ply )
    local intensity = gaze.progress( ply )
    local orb = ply:GetNW2Entity( "TheOrb_GazingAt" )
    local isOtherPlayer = ply ~= LocalPlayer()

    if isOtherPlayer then drawTrancedPlayer( ply, intensity ) end
    if not IsValid( orb ) then return end

    if isOtherPlayer then
        drawGazeBeam( orb, ply )
    else
        drawOwnGaze( orb, intensity )
    end
end

local function drawGazingPlayers( _, isDrawingSkybox, isDrawing3DSkybox )
    if isDrawingSkybox or isDrawing3DSkybox then return end

    cam.Start3D()

    for _, ply in ipairs( player.GetAll() ) do
        local plyIsGazing = ply:Alive() and gaze.progress( ply ) > 0

        if plyIsGazing then drawGazingPlayer( ply ) end
    end

    cam.End3D()
end

local function calcMainActivity( ply )
    if not ply:Alive() then return end

    if gaze.progress( ply ) >= tranceAnimationStart then
        return ACT_HL2MP_IDLE_ZOMBIE, -1
    end
end

local function hideHud()
    if LocalPlayer():Alive() then return false end
end

local function startScreaming()
    screamSound:PlayEx( loopStartVolume, loopPitch )
    screamSound:SetSoundLevel( screamSoundLevel )
end

local function startGazeEffects()
    isGazing = true
    sound.PlayFile( "sound/the_orb/chant.mp3", "3d mono", playChant )

    screamSound = screamSound or CreateSound( LocalPlayer(), gaze.screamSound )
    screamSound:Stop()

    passiveNoise = passiveNoise or CreateSound( LocalPlayer(), "synth/brown_noise.wav" )
    passiveNoise:PlayEx( loopStartVolume, loopPitch )
    passiveNoise:SetSoundLevel( noiseSoundLevel )

    timer.Create( "TheOrb_DelayScreaming", screamDelay, 1, startScreaming )

    LocalPlayer():SetDSP( gazeDsp, false )

    hook.Add( "CalcView", "TheOrb_Gazing", camera.calcView )
    hook.Add( "RenderScene", "TheOrb_Gazing", camera.renderMergedScene )
    hook.Add( "PrePlayerDraw", "TheOrb_Gazing", lineWorld.hidesPlayer )
    hook.Add( "RenderScreenspaceEffects", "TheOrb_Gazing", screenEffects )
    hook.Add( "HUDShouldDraw", "TheOrb_Gazing", hideHud )
end

local function startMerge()
    camera.startMerge()

    screamSound:Stop()
    timer.Remove( "TheOrb_DelayScreaming" )
end

local function stopGazeEffects()
    isGazing = false
    camera.stopMerge()

    hook.Remove( "CalcView", "TheOrb_Gazing" )
    hook.Remove( "RenderScene", "TheOrb_Gazing" )
    hook.Remove( "PrePlayerDraw", "TheOrb_Gazing" )
    hook.Remove( "RenderScreenspaceEffects", "TheOrb_Gazing" )
    hook.Remove( "HUDShouldDraw", "TheOrb_Gazing" )
    timer.Remove( "TheOrb_DelayScreaming" )

    if chantSound then
        fadeOutChant( chantSound )
        chantSound = nil
    end

    screamSound:Stop()
    passiveNoise:Stop()
    LocalPlayer():SetDSP( noDsp, true )

    rift.close()
    presence.close()
end

local function gazeTick()
    local ply = LocalPlayer()
    if not IsValid( ply ) then return end

    local progress = gaze.progress( ply )
    local isNowGazing = progress > 0

    if isNowGazing and not isGazing then startGazeEffects() end
    if isGazing and not isNowGazing then stopGazeEffects() end
    if not isGazing then return end

    local isMerging = progress >= 1 and ply:GetNW2Bool( "TheOrb_IsMerging" )

    if isMerging and not camera.isMerging() then startMerge() end
    if not isMerging then camera.stopMerge() end
    if not camera.isMerging() then shakeForGaze( progress ) end

    updateGazeSounds( progress )
    rift.update( progress )
end

hook.Add( "TheOrb_OrbAdded", "TheOrb_StartGazeTick", function( orb )
    orb.RenderOverride = lineWorld.drawOrb

    hook.Add( "Tick", "TheOrb_Gazing", gazeTick )
    hook.Add( "CalcMainActivity", "TheOrb_Gazing", calcMainActivity )
    hook.Add( "PostDrawTranslucentRenderables", "TheOrb_Gazing", drawGazingPlayers )
    hook.Add( "PostDraw2DSkyBox", "TheOrb_LineWorld", lineWorld.clearSky )
end )

hook.Add( "TheOrb_LastOrbRemoved", "TheOrb_StopGazeTick", function()
    if isGazing then stopGazeEffects() end

    hook.Remove( "Tick", "TheOrb_Gazing" )
    hook.Remove( "CalcMainActivity", "TheOrb_Gazing" )
    hook.Remove( "PostDrawTranslucentRenderables", "TheOrb_Gazing" )
    hook.Remove( "PostDraw2DSkyBox", "TheOrb_LineWorld" )
end )
