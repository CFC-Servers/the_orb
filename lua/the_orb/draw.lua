---@class TheOrbDraw
TheOrbDraw = TheOrbDraw or {}

---@class TheOrbDraw
local orbDraw = TheOrbDraw

local math_max = math.max
local math_sin = math.sin

local mesh_Color = mesh.Color
local mesh_Position = mesh.Position
local mesh_TexCoord = mesh.TexCoord
local mesh_AdvanceVertex = mesh.AdvanceVertex

local wallGap = 12
local fullShade = 255
local warpSides = 24
local warpSolidShare = 0.55

local vertexPos = Vector()
local warpX, warpY, warpZ = 0, 0, 0
local warpRightX, warpRightY, warpRightZ = 0, 0, 0
local warpUpX, warpUpY, warpUpZ = 0, 0, 0
local warpRimRights = {}
local warpRimUps = {}

for side = 1, warpSides + 1 do
    local angle = side / warpSides * math.pi * 2

    warpRimRights[side] = math.cos( angle )
    warpRimUps[side] = math.sin( angle )
end

local wallTrace = { mask = MASK_SOLID_BRUSHONLY, output = {} }

---@param name string
---@return IMaterial material shows each vertex in its own color and alpha
function orbDraw.createPaintMaterial( name )
    return CreateMaterial( name, "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$vertexalpha"] = "1",
        ["$nocull"] = "1",
    } )
end

---@param name string
---@param texture string path shared by the _normal and _dudv textures
---@return IMaterial material bends what was drawn behind it
function orbDraw.createWarpMaterial( name, texture )
    return CreateMaterial( name, "Refract", {
        ["$normalmap"] = texture .. "_normal",
        ["$dudvmap"] = texture .. "_dudv",
        ["$refractamount"] = "0",
        ["$bluramount"] = "0",
        ["$vertexalpha"] = "1",
        ["$vertexcolor"] = "1",
        ["$translucent"] = "1",
        ["$forcerefract"] = "1",
        ["$nofog"] = "1",
        ["$nocull"] = "1",
    } )
end

local function warpVertex( side, share, alpha )
    local right = warpRimRights[side] * share
    local up = warpRimUps[side] * share

    vertexPos:SetUnpacked(
        warpX + warpRightX * right + warpUpX * up,
        warpY + warpRightY * right + warpUpY * up,
        warpZ + warpRightZ * right + warpUpZ * up
    )

    mesh_Position( vertexPos )
    mesh_TexCoord( 0, 0.5 + right / 2, 0.5 - up / 2 )
    mesh_Color( fullShade, fullShade, fullShade, alpha )
    mesh_AdvanceVertex()
end

local function placeWarp( pos, size )
    local viewAngles = EyeAngles()
    local right = viewAngles:Right()
    local up = viewAngles:Up()

    right:Mul( size / 2 )
    up:Mul( size / 2 )

    warpX, warpY, warpZ = pos:Unpack()
    warpRightX, warpRightY, warpRightZ = right:Unpack()
    warpUpX, warpUpY, warpUpZ = up:Unpack()
end

---@param material IMaterial made by createWarpMaterial
---@param pos Vector
---@param size number
---@param amount number
function orbDraw.drawWarp( material, pos, size, amount )
    if amount <= 0 then return end

    placeWarp( pos, size )

    material:SetFloat( "$refractamount", amount )
    render.SetMaterial( material )

    mesh.Begin( MATERIAL_TRIANGLES, warpSides * 3 )

    for side = 1, warpSides do
        warpVertex( side, 0, fullShade )
        warpVertex( side, warpSolidShare, fullShade )
        warpVertex( side + 1, warpSolidShare, fullShade )

        warpVertex( side, warpSolidShare, fullShade )
        warpVertex( side, 1, 0 )
        warpVertex( side + 1, 1, 0 )

        warpVertex( side, warpSolidShare, fullShade )
        warpVertex( side + 1, 1, 0 )
        warpVertex( side + 1, warpSolidShare, fullShade )
    end

    mesh.End()
end

function orbDraw.startStencil()
    render.SetStencilWriteMask( 0xFF )
    render.SetStencilTestMask( 0xFF )
    render.SetStencilPassOperation( STENCIL_KEEP )
    render.SetStencilFailOperation( STENCIL_KEEP )
    render.SetStencilZFailOperation( STENCIL_KEEP )
    render.ClearStencil()

    render.SetStencilEnable( true )
end

---@param x number
---@param y number
---@param z number
---@param shade number brightness of all three color channels, from 0 to 255
---@param alpha number from 0 to 255
function orbDraw.paintVertex( x, y, z, shade, alpha )
    vertexPos:SetUnpacked( x, y, z )

    mesh_Position( vertexPos )
    mesh_Color( shade, shade, shade, alpha )
    mesh_AdvanceVertex()
end

---@param elapsed number
---@param hold number seconds at full strength
---@param decay number seconds to fade out after the hold
---@return number strength from 1 down to 0
function orbDraw.pulse( elapsed, hold, decay )
    if elapsed < 0 then return 0 end
    if elapsed <= hold then return 1 end

    local decayed = ( elapsed - hold ) / decay
    local remaining = math_max( 0, 1 - decayed )

    return remaining * remaining
end

---@param now number
---@param fastRate number
---@param slowRate number
---@param phase number
---@return number flicker wavers between -1 and 1
function orbDraw.flicker( now, fastRate, slowRate, phase )
    return math_sin( now * fastRate + phase ) * math_sin( now * slowRate + phase )
end

---@param pivot Vector the point the camera circles
---@param angles Angle
---@param distance number
---@return Vector origin behind the pivot along the view direction, stopped short of the world
function orbDraw.orbitOrigin( pivot, angles, distance )
    wallTrace.start = pivot
    wallTrace.endpos = pivot - angles:Forward() * distance

    util.TraceLine( wallTrace )

    local blocked = wallTrace.output

    return blocked.HitPos + blocked.HitNormal * wallGap
end
