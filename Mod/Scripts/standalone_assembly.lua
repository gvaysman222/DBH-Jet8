local A={}
local L=require("standalone_layout")
local store=require("standalone_store")
local V=require("standalone_visual")
local function v(a)return (type(a)=="userdata" or type(a)=="table") and a:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function prepareReceivers(r)
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    for _,n in ipairs(r.layout.mounts)do
        if n.part>=0 and n.key~="CarMovableGasHatch" then
            local s=r.sockets[n.key]
            if not v(s.ShapeComponent) then
                local b=r.base:AddComponentByClass(cls,true,tm,false)
                assert(v(b),"receiver "..n.key)
                b:SetCollisionEnabled(0)
                assert(b:K2_AttachToComponent(s,FName("None"),0,0,0,false))
                local z=r.layout.zones[n.node]
                if z then
                    local o=r.origin
                    local dx,dy,dz=z[1]+o.X-n.pos[1],z[2]+o.Y-n.pos[2],z[3]+o.Z-n.pos[3]
                    if n.part==14 then dx,dy,dz=0,0,0 end
                    b:K2_SetRelativeLocation(vec(dx,dy,dz),false,{},true)
                    b:SetBoxExtent(vec(z[4],z[5],z[6]),false)
                else b:SetBoxExtent(vec(9,9,9),false) end
                b:SetCollisionObjectType(16)
                b:SetCollisionResponseToAllChannels(0)
                b:SetCollisionResponseToChannel(3,2)
                s.ShapeComponent=b;s.Shape=b
                r.receivers[n.key]=b
            end
        end
    end
end
local function occupants(r)
    for key,b in pairs(r.receivers)do
        local s=r.sockets[key]
        if v(b) and v(s)then
            local empty=not v(s.AttachedCarEquipableActor)
            local mode=empty and 1 or 0
            if b:GetCollisionEnabled()~=mode then b:SetCollisionEnabled(mode) end
        end
    end
end
local function axles(r)
    local live=0
    r.wheels={}
    for i,k in ipairs({"FR","FL","BR","BL"}) do
        local wheel="CarWheel"..k
        local w=r.sockets["Vehicle_Wheel_"..(k:sub(2)=="L" and "Driver" or "Passenger")..(i<3 and "Front" or "Back")]
        local tire=L.item(r,wheel..".CarWheelyV2")
        local id=v(tire) and tire:GetAddress() or false
        if id~=r.tireIds[k] then
            w.WheelEnum=i-1
            if tire then
                local l=w.RelativeLocation
                local pos=vec(l.X,l.Y,l.Z)
                w:SetWheelPosition(pos,w.RelativeRotation)
                w.NewTransform.Translation=pos
                w.HasWheel=true;w:UpdateWheelRadius()
            else w.HasWheel=false end
            r.tireIds[k]=id
        end
        if tire then live=live+1 end
        r.wheels[i]=w
    end
    return live
end
function A.sync(r)
    occupants(r)
    local dirty=false
    for _,key in ipairs(r.layout.keys)do
        local a=L.item(r,key)
        local id=v(a) and a:GetAddress() or false
        if id~=r.links[key] then dirty=true end
    end
    if not dirty then return false end
    axles(r)
    r.refresh()
    for _,key in ipairs(r.layout.keys)do
        local a=L.item(r,key)
        r.links[key]=v(a) and a:GetAddress() or false
    end
    local control=require("controls")
    control.driver(r)
    if r.parts.Steering then control.rack(r) end
    return true
end
function A.spawn(root,pc,model,p,yaw,record,network)
    local F=require("factory")
    -- Stable model discriminator + the remaining 96 bits of a UE-generated ID.
    -- The client also verifies the slot layout. This value grants no authority.
    local id=record and record.id
    if not id then
        local token=assert(store.guid(StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid()))
        id=assert(store.tags[model])..token:sub(9)
    end
    local r=require("vehicle_base").build(root,pc,model,p,yaw,{id=id,network=network})
    r.owned={};r.base=r.car;r.receivers={};r.tireIds={};r.links={};r.updates={}
    local ok,err=pcall(function()
        assert(r.base:HasAuthority(),"AVS authority required")
        r.id=assert(store.guid(r.base.GuidGarage),"missing chassis GUID")
        assert(r.id==id,"mismatched chassis GUID")
        L.populate(r,record and record.items)
        if record and record.starter then require("starter_car").restore(r,record) end
        prepareReceivers(r)
        r.car=F.view(r)
        V.start(root,r)
        A.sync(r)
        if not record then
            for k,id in pairs(r.tireIds)do assert(id,"missing tyre "..k)end
        end
        require("platform_mass").prepare(r)
        F.equip(root,r)
        F.show(r)
    end)
    if not ok then V.release(r);F.destroy(r);error(err) end
    return r
end
return A
