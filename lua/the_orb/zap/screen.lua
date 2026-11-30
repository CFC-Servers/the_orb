---@class TheOrbZap
local fx = TheOrbZap

local math_max = math.max
local math_min = math.min

local flashRange = 900
local flashDuration = 0.25
local flashMaxAlpha = 0.25
local flashBloomMultiply = 1.5
local flashBloomDarken = 0.5

local leaderMaxDarken = 0.3
local leaderMaxDesaturate = 0.6

local screenFlashEnabled = CreateClientConVar(
    "the_orb_screen_flash", "1", true, false,
    "Flash the screen when The Orb strikes nearby"
)

local flashStrength = 0
local flashStart = 0
local flashColor = Color( 255, 255, 255 )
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

local function currentFlashStrength( now )
    local elapsed = now - flashStart
    local remaining = 1 - elapsed / flashDuration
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

---@param zap TheOrbZap.Zap
---@param now number
function fx.flashScreen( zap, now )
    local strength = proximity( zap )
    if strength <= currentFlashStrength( now ) then return end

    flashStrength = strength
    flashStart = now
    flashColor = zap.hotColor
end

---@param zap TheOrbZap.Zap
---@param leaderProgress number from 0 when the leader starts to 1 at the strike
function fx.darkenScreen( zap, leaderProgress )
    leaderDarkness = math_max( leaderDarkness, proximity( zap ) * leaderProgress )
end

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

hook.Add( "RenderScreenspaceEffects", "TheOrb_ZapFlash", function()
    drawLeaderDarkness()
    drawScreenFlash()
end )
