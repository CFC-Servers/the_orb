---@class TheOrbZap
local fx = TheOrbZap

local math_min = math.min
local math_Rand = math.Rand
local render_SetMaterial = render.SetMaterial
local render_StartBeam = render.StartBeam
local render_AddBeam = render.AddBeam
local render_EndBeam = render.EndBeam
local render_DrawSprite = render.DrawSprite

local whiteWidthScale = 3.5
local rimWidthScale = 1.8
local rimGlowWidthScale = 2.1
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

local textureCenter = 0.5

local white = Color( 255, 255, 255 )
local layerColor = Color( 255, 255, 255 )
local pointColor = Color( 255, 255, 255 )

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

        render_AddBeam( points[i], pathWidth * widths[i] * thinning, textureCenter, pointShade )
    end

    render_AddBeam( points[pointCount], pathWidth * tipWidth, textureCenter, color )

    render_EndBeam()
end

local function setLayerColor( color, brightness )
    layerColor.r = color.r * brightness
    layerColor.g = color.g * brightness
    layerColor.b = color.b * brightness
end

local function drawLayer( paths, width, color, brightness, isUneven )
    setLayerColor( color, brightness )

    for _, path in ipairs( paths ) do
        drawPath( path, width, layerColor, isUneven )
    end
end

local function startDarkening()
    render.OverrideBlend( true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD )
end

---@param paths TheOrbZap.Path[]
---@param width number
---@param darkness number
function fx.drawVoid( paths, width, darkness )
    if darkness <= 0 then return end

    local shade = math_min( 1, darkness )

    render_SetMaterial( fx.beamMat )
    startDarkening()

    for _ = 1, voidPasses do
        drawLayer( paths, width, white, shade )
    end

    render.OverrideBlend( false )
end

local function drawRim( paths, width, color, brightness )
    render_SetMaterial( fx.rimMat )
    drawLayer( paths, width, color, brightness, true )
end

local function drawHalo( paths, size, color, brightness )
    setLayerColor( color, brightness )
    render_SetMaterial( fx.glowMat )

    for _, path in ipairs( paths ) do
        local haloSize = size * path.widthScale

        for _, point in ipairs( path.points ) do
            render_DrawSprite( point, haloSize, haloSize, layerColor )
        end
    end
end

---@param paths TheOrbZap.Path[]
---@param width number
---@param zap TheOrbZap.Zap
---@param brightness number
---@param whiteness number 1 draws the white stroke, 0 draws the black core with its colored edge
function fx.drawPaths( paths, width, zap, brightness, whiteness )
    local blackness = 1 - whiteness
    local rimBrightness = math.sqrt( brightness ) * blackness

    fx.drawVoid( paths, width * shadowWidthScale, brightness * shadowStrength * blackness )
    drawHalo( paths, width * haloWidthScale, zap.color, brightness * haloBrightness )

    render_SetMaterial( fx.beamMat )
    drawLayer( paths, width * bodyWidthScale, zap.color, brightness )
    fx.drawVoid( paths, width * voidWidthScale, brightness * voidStrength * blackness )

    if rimBrightness > 0 then
        drawRim( paths, width * rimGlowWidthScale, zap.color, rimBrightness )
        drawRim( paths, width * rimWidthScale, zap.hotColor, rimBrightness )
    end

    if whiteness > 0 then
        render_SetMaterial( fx.beamMat )
        drawLayer( paths, width * whiteWidthScale, white, whiteness )
    end
end

---@param pos Vector
---@param size number
---@param elapsed number
---@param duration number
function fx.drawFlashSprite( pos, size, elapsed, duration )
    if elapsed < 0 or elapsed >= duration then return end

    setLayerColor( white, 1 - elapsed / duration )

    render_SetMaterial( fx.glowMat )
    render_DrawSprite( pos, size, size, layerColor )
end

---@param pos Vector
---@param size number
---@param darkness number
function fx.drawDarkSpot( pos, size, darkness )
    local reach = EyeAngles():Up() * size / 2

    setLayerColor( white, darkness )

    -- drawn as a two point beam, because sprites ignore the blend override
    render_SetMaterial( fx.dimMat )
    startDarkening()
    render_StartBeam( 2 )
    render_AddBeam( pos + reach, size, 0, layerColor )
    render_AddBeam( pos - reach, size, 1, layerColor )
    render_EndBeam()
    render.OverrideBlend( false )
end
