local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.attach(root,r)
    if r.model~="Matiz_game" or r.deck then return function()end end
    local c=r.car
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    -- A continuous flat support eliminates capsule contacts with all the plate edges.
    local m=c:AddComponentByClass(cls,true,tm,false)
    m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
    assert(m:K2_AttachToComponent(c.VehicleMesh,FName("None"),0,0,0,false))
    m:K2_SetRelativeLocation(vec(-45,0,133.7),false,{},true)
    m:SetBoxExtent(vec(59,46,1.3),false)
    m:SetCollisionObjectType(1);m:SetCollisionResponseToAllChannels(0)
    m:SetCollisionResponseToChannel(2,2);m:SetCollisionEnabled(1)
    r.deck=m
    for _,q in ipairs(r.roofData.layers)do
        if v(q)then
            q:SetCollisionResponseToChannel(2,0)
            if v(r.surfaceMesh)then q:SetCollisionResponseToChannel(3,0)end
        end
    end
    local w=r.parts.Windshield
    if w and v(w.item) and v(w.item.RootMeshComponent)then
        local native=w.item.RootMeshComponent
        local old=native:GetCollisionResponseToChannel(2)
        local function tick()
            if v(native) and v(w.item) then
                local ch=v(w.item:GetAttachParentActor()) and 0 or old
                if native:GetCollisionResponseToChannel(2)~=ch then native:SetCollisionResponseToChannel(2,ch)end
            end
        end
        tick()
        return tick
    end
    return function()end
end
function M.test(root,pc,r)
    if not r.deck then
        local update=M.attach(root,r)
        local prev=r.roofguard
        r.roofguard=function()if prev then prev()end;update()end
    end
    require("body_surface").attach(root,r)
    require("surface_test").run(root,pc,r)
end
return M
