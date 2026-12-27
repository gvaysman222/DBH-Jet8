local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.attach(root,r)
    local c=r.car
    local hatch=c.CarMovableGasHatch
    local tank=c.CarTankGasV2
    local n=r.parts and r.parts.FuelNeck and r.parts.FuelNeck.node
    if not n then
        local cfg=assert(loadfile(root.."Cars/"..r.model..".lua","t",{}))()
        local org=assert(loadfile(root.."Platforms/"..r.model..".lua","t",{}))().origin
        for _,k in ipairs(cfg.nodes)do
            if k.name=="FuelNeck" then n={x=k.x+org[1],y=k.y+org[2],z=k.z+org[3]} end
        end
    end
    local count=0
    local last
    local function hide(o)
        if v(o) then o:SetVisibility(false,false);o:SetHiddenInGame(true,false);o:SetCollisionEnabled(0) end
    end
    return function()
        count=count+1
        if count%7~=1 then return end
        if v(hatch) then
            local item=hatch.AttachedCarEquipableActor
            hatch.CanBeAttached=false;hatch.CanBeRemoved=false
            hide(hatch.ShapeComponent)
            if v(item) then
                item:SetActorHiddenInGame(true)
                item:SetActorEnableCollision(false)
            end
        end
        if not v(tank) or not n then return end
        local a=tank.AttachedCarEquipableActor
        if not v(a) then last=nil;return end
        local p=tank.RelativeLocation
        if math.abs(p.X-n.x)+math.abs(p.Y-n.y)+math.abs(p.Z-n.z)>.1 then
            tank:K2_SetRelativeLocation(vec(n.x,n.y,n.z),false,{},true)
            tank.BaseRelativeTransform.Translation=vec(n.x,n.y,n.z)
        end
        if last~=a:GetAddress() then
            last=a:GetAddress()
            local cap=a.Caps
            if v(cap) then cap:SetHiddenInGame(false,false);cap:SetVisibility(true,false) end
            print(("[DBH-cap] %s cover=%s cap=%s trigger=%s\n"):format(r.model,tostring(v(hatch) and v(hatch.AttachedCarEquipableActor) and not hatch.AttachedCarEquipableActor.bHidden),tostring(v(cap) and cap:IsVisible()),tostring(v(a.CapsTriggerBox) and a.CapsTriggerBox:GetCollisionEnabled())))
        end
    end
end
return M
