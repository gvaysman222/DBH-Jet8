-- AVS may apply a zero-mass configuration shortly after BeginPlay.
-- Defer simulation until that pass completes. Never touch lift data.
local M={}
function M.prepare(r)
    local c=r.base
    local m=c.VehicleMesh
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local t0=clock:GetTimeSeconds(c)
    local reset=false
    m:SetSimulatePhysics(false)
    local kg=assert(r.mass)
    local function settle()
        if not m:IsValid() then r.updates.settle=nil;return end
        local dt=clock:GetTimeSeconds(c)-t0
        if not reset then
            if dt<2.8 then
                if m:IsSimulatingPhysics(FName("None")) then m:SetSimulatePhysics(false)end
                return
            end
            if r.model=="Fielder_game" then require("controls").adjust(r,4.35,8.28)end
            m:SetMassOverrideInKg(FName("None"),kg,true)
            m:SetSimulatePhysics(true)
            local zero={X=0,Y=0,Z=0}
            m:SetPhysicsLinearVelocity(zero,false,FName("None"))
            m:SetPhysicsAngularVelocityInDegrees(zero,false,FName("None"))
            reset=true
        elseif m:GetMass()<150 then
            m:SetMassOverrideInKg(FName("None"),kg,true)
        elseif dt>7 then
            r.updates.settle=nil
        end
    end
    r.updates.settle=settle
end
return M
