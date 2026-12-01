DEFINE_BASECLASS( "base_gmodentity" )

---@class TheOrb : ENT
---@field GetRadius fun( self: TheOrb ): number
---@field SetRadius fun( self: TheOrb, radius: number )
---@field GetEnergyColor fun( self: TheOrb ): Vector
---@field SetEnergyColor fun( self: TheOrb, color: Vector )
---@field SetPlayer fun( self: TheOrb, ply: Player )
local ENT = ENT

---@class Entity
---@field IsOrb boolean?
---@field GotZapped boolean?
---@field ZapImmune boolean?
---@field ZapBuzzSound integer?
---@field DiedFromOrb boolean?
---@field CPPIGetOwner ( fun( self: Entity ): Player? )? only present with a prop protection addon
---@field CPPISetOwner ( fun( self: Entity, owner: Player ) )? only present with a prop protection addon

---@class Player
---@field GazeOrb Entity?
---@field GazeLookStart number?
---@field GazeMouseMovedAt number?
---@field OrbLocked boolean?
---@field ScreamLoop integer?

ENT.Type = "anim"
ENT.PrintName = "The Orb"
ENT.Purpose = "???"
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.Spawnable = true
ENT.AdminOnly = true

ENT.Material = "models/XQM/LightLinesRed_tool"
ENT.Model = "models/hunter/misc/sphere1x1.mdl"
ENT.IsOrb = true

OrbManager = {
    orbs = {}
}

function OrbManager.AddOrb( orb )
    OrbManager.orbs[orb] = true
    hook.Run( "TheOrb_OrbAdded", orb )
end

function OrbManager.RemoveOrb( orb )
    OrbManager.orbs[orb] = nil

    hook.Run( "TheOrb_OrbRemoved", orb )
    if next( OrbManager.orbs ) then return end
    hook.Run( "TheOrb_LastOrbRemoved" )
end

function ENT:SetupDataTables()
    self:NetworkVar( "Float", 0, "Radius" )
    self:NetworkVar( "Vector", 0, "EnergyColor" )

    if SERVER then
        self:SetRadius( 750 )
        self:SetEnergyColor( Vector( 255, 0, 0 ) )
    end
end

---@return number
function ENT:GetBallRadius()
    return self:OBBMaxs().x
end

function ENT:Initialize()
    self:SetModel( self.Model )
    self:DrawShadow( false )

    OrbManager.AddOrb( self )
    if CLIENT then return end

    self:PhysicsInit( SOLID_VPHYSICS )
    self:SetMoveType( MOVETYPE_VPHYSICS )
    self:SetSolid( SOLID_VPHYSICS )
    self:Activate()

    self:GetPhysicsObject():EnableMotion( false )
end

function ENT:OnRemove( fullUpdate )
    if CLIENT and fullUpdate then return end
    OrbManager.RemoveOrb( self )
end
