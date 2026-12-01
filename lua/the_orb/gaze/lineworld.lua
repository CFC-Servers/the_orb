---@class TheOrbGaze
local gaze = TheOrbGaze

gaze.lineWorld = gaze.lineWorld or {}

local lineWorld = gaze.lineWorld

local EyeAngles = EyeAngles
local LocalPlayer = LocalPlayer

local render_Clear = render.Clear
local render_RenderView = render.RenderView
local render_PopRenderTarget = render.PopRenderTarget
local render_SetLightingMode = render.SetLightingMode
local render_PushRenderTarget = render.PushRenderTarget
local render_MaterialOverride = render.MaterialOverride
local render_OverrideDepthEnable = render.OverrideDepthEnable
local render_WorldMaterialOverride = render.WorldMaterialOverride
local render_BrushMaterialOverride = render.BrushMaterialOverride
local render_ModelMaterialOverride = render.ModelMaterialOverride

local textureScale = 0.5
local skyRed = 60
local brightLightingMode = 2
local normalLightingMode = 0

local worldMat = Material( "models/XQM/LightLinesRed_tool" )
local modelMat = Material( "models/shadertest/shader4" )

local vecZero = Vector( 0, 0, 0 )
local textureView = { drawviewmodel = false, drawhud = false }
local isDrawing = false
local isDrawingTexture = false
local texture

local function createTexture()
    local width = math.floor( ScrW() * textureScale )
    local height = math.floor( ScrH() * textureScale )

    textureView.w = width
    textureView.h = height
    textureView.aspect = ScrW() / ScrH()

    return GetRenderTargetEx(
        "the_orb_lineworld_" .. width .. "x" .. height, width, height,
        RT_SIZE_OFFSCREEN,
        MATERIAL_RT_DEPTH_SHARED,
        0,
        0,
        IMAGE_FORMAT_RGBA8888
    )
end

hook.Add( "OnScreenSizeChanged", "TheOrb_ResizeLineWorld", function()
    texture = nil
end )

---@return boolean
function lineWorld.isDrawing()
    return isDrawing
end

---@return boolean
function lineWorld.isDrawingTexture()
    return isDrawingTexture
end

---@param view ViewData
function lineWorld.render( view )
    render.SetShadowsDisabled( true )
    render.SuppressEngineLighting( true )
    render_WorldMaterialOverride( worldMat )
    render_BrushMaterialOverride( worldMat )
    render_MaterialOverride( modelMat )
    render_ModelMaterialOverride( modelMat )

    isDrawing = true
    render_RenderView( view )
    isDrawing = false

    render.SetShadowsDisabled( false )
    render.SuppressEngineLighting( false )
    render_MaterialOverride( nil )
    render_WorldMaterialOverride( nil )
    render_BrushMaterialOverride( nil )
    render_ModelMaterialOverride( nil )
end

---@return ITexture
function lineWorld.renderToTexture()
    texture = texture or createTexture()

    render_PushRenderTarget( texture )
    render_Clear( 0, 0, 0, 255, true, true )

    isDrawingTexture = true
    lineWorld.render( textureView )
    isDrawingTexture = false

    render_PopRenderTarget()

    return texture
end

---@param orb Entity
---@param flags number
function lineWorld.drawOrb( orb, flags )
    if gaze.magnetism.isWarping( orb ) then return end

    if not isDrawing then
        orb:DrawModel( flags )
        return
    end

    render_MaterialOverride( nil )
    render_ModelMaterialOverride( nil )

    orb:DrawModel( flags )

    render_MaterialOverride( modelMat )
    render_ModelMaterialOverride( modelMat )
end

---@param ply Player
---@return boolean? isHidden
function lineWorld.hidesPlayer( ply )
    if ply == LocalPlayer() then return true end
end

function lineWorld.clearSky()
    if not isDrawing then return end

    render_OverrideDepthEnable( true, false )
    render_SetLightingMode( brightLightingMode )

    cam.Start3D( vecZero, EyeAngles() )
    render_Clear( skyRed, 0, 0, 255, true, false )
    cam.End3D()

    render_OverrideDepthEnable( false, false )
    render_SetLightingMode( normalLightingMode )
end
