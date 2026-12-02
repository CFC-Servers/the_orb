---@class TheOrbZap
local fx = TheOrbZap

--- A clientside copy of a zap target, frozen in the pose the target had when the bolt struck.
---@class TheOrbZap.Ghost
---@field model CSEnt
---@field pose table<integer, VMatrix>? world space bone matrices, for models with more than one bone
---@field boneTransform VMatrix?
---@field toWorld VMatrix? placement of the whole model, for models with a single bone
---@field toLocal VMatrix?

local identity = Matrix()

---@param pos Vector
---@param angles Angle
---@return VMatrix
function fx.placementMatrix( pos, angles )
    local matrix = Matrix()
    matrix:Translate( pos )
    matrix:Rotate( angles )

    return matrix
end

---@param ghost TheOrbZap.Ghost
---@param boneCount integer
local function applyPose( ghost, boneCount )
    local pose = ghost.pose
    local transform = ghost.boneTransform
    if not pose or not transform then return end

    local model = ghost.model

    for bone = 0, boneCount - 1 do
        local matrix = pose[bone]

        local isWritable = model:GetBoneMatrix( bone ) ~= nil

        if matrix and isWritable then
            model:SetBoneMatrix( bone, transform * matrix )
        end
    end
end

---@param target Entity
---@return TheOrbZap.Ghost?
function fx.createGhost( target )
    if target.IsOrb then return end

    local modelName = target:GetModel()
    if not modelName or not util.IsValidModel( modelName ) then return end

    local model = ClientsideModel( modelName, RENDERGROUP_TRANSLUCENT )
    if not model then return end

    ---@type TheOrbZap.Ghost
    local ghost = { model = model }

    model:SetNoDraw( true )
    model:SetSkin( target:GetSkin() )

    model:AddCallback( "BuildBonePositions", function( _, boneCount )
        applyPose( ghost, boneCount )
    end )

    for i = 0, target:GetNumBodyGroups() - 1 do
        model:SetBodygroup( i, target:GetBodygroup( i ) )
    end

    return ghost
end

---@param ghost TheOrbZap.Ghost
function fx.removeGhost( ghost )
    if IsValid( ghost.model ) then ghost.model:Remove() end
end

--- Applies a world space transform to the ghost's frozen pose.
---@param ghost TheOrbZap.Ghost
---@param transform VMatrix
function fx.transformGhost( ghost, transform )
    local model = ghost.model
    if not IsValid( model ) then return end

    if ghost.pose then
        ghost.boneTransform = transform
        model:InvalidateBoneCache()
        model:SetupBones()
    else
        model:EnableMatrix( "RenderMultiply", ghost.toLocal * transform * ghost.toWorld )
    end
end

---@param ghost TheOrbZap.Ghost
function fx.drawGhost( ghost )
    if IsValid( ghost.model ) then ghost.model:DrawModel() end
end

---@param target Entity
---@return table<integer, VMatrix>
local function copyPose( target )
    local pose = {}

    target:SetupBones()

    for bone = 0, target:GetBoneCount() - 1 do
        pose[bone] = target:GetBoneMatrix( bone )
    end

    return pose
end

---@param zap TheOrbZap.Zap
function fx.replaceTargetWithGhost( zap )
    local target = zap.target
    local ghost = zap.ghost
    if not ghost then return end

    if not IsValid( target ) then
        fx.removeGhost( ghost )
        zap.ghost = nil

        return
    end

    local pos = target:GetPos()
    local angles = target:GetAngles()

    ghost.model:SetPos( pos )
    ghost.model:SetAngles( angles )

    -- the engine never rebuilds the bones of a single bone model, so those are transformed as a whole
    if target:GetBoneCount() > 1 then
        ghost.pose = copyPose( target )
    else
        ghost.toWorld = fx.placementMatrix( pos, angles )
        ghost.toLocal = ghost.toWorld:GetInverseTR()
    end

    fx.transformGhost( ghost, identity )

    target:SetNoDraw( true )
    zap.hidTarget = true
end
