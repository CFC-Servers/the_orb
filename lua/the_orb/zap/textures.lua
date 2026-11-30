---@class TheOrbZap
local fx = TheOrbZap

local math_max = math.max

local beamTextureSize = 256
local beamFalloffPower = 4
local rimSharpness = 8

local dimTextureSize = 64
local dimFalloffPower = 1.5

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

fx.glowMat = Material( "sprites/light_glow02_add" )
fx.beamMat = createBeamMaterial( "TheOrb_ZapBeam", beamTexture )
fx.rimMat = createBeamMaterial( "TheOrb_ZapRim", rimTexture )
fx.dimMat = createBeamMaterial( "TheOrb_ZapDim", dimTexture )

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
                local distanceFromCenter = math.sqrt( offsetX * offsetX + offsetY * offsetY )
                local closeness = math_max( 0, 1 - distanceFromCenter )
                local value = 255 * closeness ^ falloffPower

                surface.SetDrawColor( value, value, value, 255 )
                surface.DrawRect( x, y, 1, 1 )
            end
        end
    cam.End2D()
    render.PopRenderTarget()
end

local texturesDrawn = false

function fx.prepareTextures()
    if texturesDrawn then return end

    drawBeamTexture( beamTexture, peakedProfile )
    drawBeamTexture( rimTexture, ringProfile )
    drawRadialTexture( dimTexture, dimTextureSize, dimFalloffPower )

    texturesDrawn = true
end

-- render targets lose their contents when the resolution changes
hook.Add( "OnScreenSizeChanged", "TheOrb_RedrawBeamTextures", function()
    texturesDrawn = false
end )
