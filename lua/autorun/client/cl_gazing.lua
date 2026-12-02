include( "the_orb/gaze.lua" )
include( "the_orb/draw.lua" )
include( "the_orb/gaze/magnetism.lua" )
include( "the_orb/gaze/lineworld.lua" )
include( "the_orb/gaze/camera.lua" )
include( "the_orb/gaze/rift.lua" )
include( "the_orb/gaze/presence.lua" )
include( "the_orb/gaze/tether.lua" )

local gaze = TheOrbGaze
local rift = gaze.rift
local tether = gaze.tether
local camera = gaze.camera
local presence = gaze.presence
local lineWorld = gaze.lineWorld

local IsValid = IsValid
local LocalPlayer = LocalPlayer
local util_ScreenShake = util.ScreenShake

local peakVolume = 8
local peakNoiseVolume = peakVolume / 4
local loopStartVolume = 0.1
local loopPitch = 100
local screamSoundLevel = 140
local noiseSoundLevel = 120
local screamDelay = 8
local gazeDsp = 16
local noDsp = 0
local droneSound = "ambient/levels/citadel/zapper_ambient_loop1.wav"
local droneStartVolume = 0.01
local droneGrowthPower = 0.7
local droneStartPitch = 90
local droneEndPitch = 60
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

local dullestSaturation = 0.15
local dullestContrast = 0.845
local dullestBrightness = -0.16

local worldDulling = {
    ["$pp_colour_addr"] = 0,
    ["$pp_colour_addg"] = 0,
    ["$pp_colour_addb"] = 0,
    ["$pp_colour_mulr"] = 0,
    ["$pp_colour_mulg"] = 0,
    ["$pp_colour_mulb"] = 0,
    ["$pp_colour_colour"] = 1,
    ["$pp_colour_contrast"] = 1,
    ["$pp_colour_brightness"] = 0,
}

local chantSound
local fadingChant
local screamSound
local passiveNoise
local drone

local isGazing = false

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

    if drone and drone:IsPlaying() then
        drone:ChangeVolume( intensity ^ droneGrowthPower, 0 )
        drone:ChangePitch( Lerp( intensity, droneStartPitch, droneEndPitch ), 0 )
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

    if progress >= gaze.intensifyProgress then
        DrawSharpen( lockedSharpenContrast, lockedSharpenDistance )
    else
        drawGazeBloom( progress )
    end
end

local function dullWorld( progress )
    local dulled = math.min( progress / gaze.lockProgress, 1 )

    worldDulling["$pp_colour_colour"] = Lerp( dulled, 1, dullestSaturation )
    worldDulling["$pp_colour_contrast"] = Lerp( dulled, 1, dullestContrast )
    worldDulling["$pp_colour_brightness"] = dullestBrightness * dulled

    DrawColorModify( worldDulling )
end

local function drawOwnGaze( orb, progress )
    if lineWorld.isDrawingTexture() then return end

    local isPartlyBurned = rift.isBurning() and not rift.hasCollapsed()

    if not rift.hasCollapsed() then dullWorld( progress ) end

    if isPartlyBurned then
        rift.draw( orb, lineWorld.renderToTexture(), camera.verticalTangent() )
    end

    presence.draw( orb, progress )
end

local collapsedView = { drawhud = true, drawviewmodel = false, dopostprocess = true }

local function renderScene( origin, angles, fov )
    if camera.isMerging() then return camera.renderMergedScene( origin, angles, fov ) end
    if not rift.hasCollapsed() then return end

    collapsedView.origin = origin
    collapsedView.angles = angles
    collapsedView.fov = fov

    lineWorld.render( collapsedView )

    return true
end

local function drawGazingPlayer( ply, progress )
    local orb = ply:GetNW2Entity( "TheOrb_GazingAt" )
    if not IsValid( orb ) then return end

    if ply == LocalPlayer() then
        drawOwnGaze( orb, progress )
    else
        tether.draw( orb, ply, progress )
    end
end

local function drawIdleOrbs()
    if camera.isMerging() or lineWorld.isDrawingTexture() then return end

    local viewer = LocalPlayer()
    local viewerIsGazing = viewer:Alive() and gaze.progress( viewer ) > 0
    local gazedOrb = viewerIsGazing and viewer:GetNW2Entity( "TheOrb_GazingAt" )

    for orb in pairs( OrbManager.orbs ) do
        if orb ~= gazedOrb then presence.draw( orb, 0 ) end
    end
end

local function drawGazingPlayers( isDrawingDepth, isDrawingSkybox, isDrawing3DSkybox )
    if isDrawingDepth or isDrawingSkybox or isDrawing3DSkybox then return end

    cam.Start3D()

    drawIdleOrbs()

    for _, ply in player.Iterator() do
        local progress = gaze.progress( ply )
        local plyIsGazing = ply:Alive() and progress > 0

        if plyIsGazing then drawGazingPlayer( ply, progress ) end
    end

    tether.drawDepartedStreams()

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

    drone = drone or CreateSound( LocalPlayer(), droneSound )
    drone:PlayEx( droneStartVolume, droneStartPitch )
    drone:SetSoundLevel( noiseSoundLevel )

    timer.Create( "TheOrb_DelayScreaming", screamDelay, 1, startScreaming )

    LocalPlayer():SetDSP( gazeDsp, false )

    -- ULib runs hooks with this priority before other addons' camera hooks
    hook.Add( "CalcView", "TheOrb_GazeView", camera.calcView, HOOK_HIGH )
    hook.Add( "RenderScene", "TheOrb_GazeLineWorldScene", renderScene )
    hook.Add( "PrePlayerDraw", "TheOrb_GazeHideOwnBody", lineWorld.hidesPlayer )
    hook.Add( "RenderScreenspaceEffects", "TheOrb_GazeScreenEffects", screenEffects )
    hook.Add( "HUDShouldDraw", "TheOrb_GazeHideHud", hideHud )
end

local function startMerge()
    camera.startMerge()

    screamSound:Stop()
    timer.Remove( "TheOrb_DelayScreaming" )
end

local function stopGazeEffects()
    isGazing = false
    camera.stopMerge()

    hook.Remove( "CalcView", "TheOrb_GazeView" )
    hook.Remove( "RenderScene", "TheOrb_GazeLineWorldScene" )
    hook.Remove( "PrePlayerDraw", "TheOrb_GazeHideOwnBody" )
    hook.Remove( "RenderScreenspaceEffects", "TheOrb_GazeScreenEffects" )
    hook.Remove( "HUDShouldDraw", "TheOrb_GazeHideHud" )
    timer.Remove( "TheOrb_DelayScreaming" )

    if chantSound then
        fadeOutChant( chantSound )
        chantSound = nil
    end

    screamSound:Stop()
    passiveNoise:Stop()
    if drone then drone:Stop() end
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

    hook.Add( "Tick", "TheOrb_GazeTick", gazeTick )
    hook.Add( "CalcMainActivity", "TheOrb_GazeTranceAnimation", calcMainActivity )
    hook.Add( "PostDrawTranslucentRenderables", "TheOrb_DrawGazingPlayers", drawGazingPlayers )
    hook.Add( "PostDraw2DSkyBox", "TheOrb_GazeLineWorldSky", lineWorld.clearSky )
end )

hook.Add( "TheOrb_LastOrbRemoved", "TheOrb_StopGazeTick", function()
    if isGazing then stopGazeEffects() end

    hook.Remove( "Tick", "TheOrb_GazeTick" )
    hook.Remove( "CalcMainActivity", "TheOrb_GazeTranceAnimation" )
    hook.Remove( "PostDrawTranslucentRenderables", "TheOrb_DrawGazingPlayers" )
    hook.Remove( "PostDraw2DSkyBox", "TheOrb_GazeLineWorldSky" )
end )
