---@class TheOrb : ENT
---@field GetRadius fun( self: TheOrb ): number
---@field SetRadius fun( self: TheOrb, radius: number )
---@field GetEnergyColor fun( self: TheOrb ): Vector
---@field SetEnergyColor fun( self: TheOrb, color: Vector )
---@field GetPullDistance fun( self: TheOrb ): number
---@field SetPullDistance fun( self: TheOrb, distance: number )
---@field GetZapsProps fun( self: TheOrb ): boolean
---@field SetZapsProps fun( self: TheOrb, zapsProps: boolean )
---@field GetTakesRevenge fun( self: TheOrb ): boolean
---@field SetTakesRevenge fun( self: TheOrb, takesRevenge: boolean )
---@field GetPullsViews fun( self: TheOrb ): boolean
---@field SetPullsViews fun( self: TheOrb, pullsViews: boolean )
---@field GetZapsPlayers fun( self: TheOrb ): boolean
---@field SetZapsPlayers fun( self: TheOrb, zapsPlayers: boolean )
---@field GetZapsNPCs fun( self: TheOrb ): boolean
---@field SetZapsNPCs fun( self: TheOrb, zapsNPCs: boolean )
---@field GetGazesPlayers fun( self: TheOrb ): boolean
---@field SetGazesPlayers fun( self: TheOrb, gazesPlayers: boolean )
---@field GetMergeChance fun( self: TheOrb ): number
---@field SetMergeChance fun( self: TheOrb, chance: number )
---@field SetPlayer fun( self: TheOrb, ply: Player )
local ENT = ENT

---@class Entity
---@field IsOrb boolean?
---@field GotZapped boolean?
---@field ZapImmune boolean?
---@field ZapBuzzSound integer?
---@field ZappedByOrbAt number? when this client saw an orb start zapping the player
---@field CPPIGetOwner ( fun( self: Entity ): Player? )? only present with a prop protection addon
---@field CPPISetOwner ( fun( self: Entity, owner: Player ) )? only present with a prop protection addon

---@class Player
---@field GazeOrb Entity?
---@field GazeLookStart number?
---@field GazeMouseMovedAt number?
---@field OrbLocked boolean?
---@field ScreamLoop integer?

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "The Orb"
ENT.Purpose = "???"
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.Editable = true

ENT.Material = "models/XQM/LightLinesRed_tool"
ENT.Model = "models/hunter/misc/sphere1x1.mdl"
ENT.IsOrb = true

ENT.DefaultZapRange = 750
ENT.DefaultPullDistance = 3000
ENT.DefaultMergeChance = 0.0025
ENT.DefaultEnergyColor = Vector( 255, 0, 0 )

OrbManager = OrbManager or { orbs = {} }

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

local zapRangeSetting = { type = "Float", title = "Zap range", order = 1, min = 100, max = 3000 }
local zapsPlayersSetting = { type = "Boolean", title = "Zaps players", order = 2 }
local zapsNPCsSetting = { type = "Boolean", title = "Zaps NPCs", order = 3 }
local zapsPropsSetting = { type = "Boolean", title = "Zaps props", order = 4 }
local revengeSetting = { type = "Boolean", title = "Zaps whatever damages it", order = 5 }
local gazesSetting = { type = "Boolean", title = "Kills players who stare", category = "Gaze", order = 6 }
local mergeChanceSetting = { type = "Float", title = "Merge chance", category = "Gaze", order = 7, min = 0, max = 1 }
local pullsViewsSetting = { type = "Boolean", title = "Pulls views toward it", category = "Gaze", order = 8 }
local pullDistanceSetting = {
    type = "Float", title = "View pull distance", category = "Gaze", order = 9, min = 0, max = 10000
}

function ENT:SetupDataTables()
    self:NetworkVar( "Float", 0, "Radius", { KeyName = "radius", Edit = zapRangeSetting } )
    self:NetworkVar( "Float", 1, "PullDistance", { KeyName = "pulldistance", Edit = pullDistanceSetting } )
    self:NetworkVar( "Bool", 0, "ZapsProps", { KeyName = "zapsprops", Edit = zapsPropsSetting } )
    self:NetworkVar( "Bool", 1, "TakesRevenge", { KeyName = "takesrevenge", Edit = revengeSetting } )
    self:NetworkVar( "Bool", 2, "PullsViews", { KeyName = "pullsviews", Edit = pullsViewsSetting } )
    self:NetworkVar( "Bool", 3, "ZapsPlayers", { KeyName = "zapsplayers", Edit = zapsPlayersSetting } )
    self:NetworkVar( "Bool", 4, "ZapsNPCs", { KeyName = "zapsnpcs", Edit = zapsNPCsSetting } )
    self:NetworkVar( "Bool", 5, "GazesPlayers", { KeyName = "gazesplayers", Edit = gazesSetting } )
    self:NetworkVar( "Float", 2, "MergeChance", { KeyName = "mergechance", Edit = mergeChanceSetting } )
    self:NetworkVar( "Vector", 0, "EnergyColor" )

    if SERVER then
        self:SetRadius( self.DefaultZapRange )
        self:SetPullDistance( self.DefaultPullDistance )
        self:SetZapsProps( true )
        self:SetTakesRevenge( true )
        self:SetPullsViews( true )
        self:SetZapsPlayers( true )
        self:SetZapsNPCs( true )
        self:SetGazesPlayers( true )
        self:SetMergeChance( self.DefaultMergeChance )
        self:SetEnergyColor( self.DefaultEnergyColor )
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
