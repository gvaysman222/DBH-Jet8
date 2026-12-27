-- DBH equipment graph. Every nested slot is addressed through the installed
-- parent (door, rim), never a stale actor retained from a previous install.
local M={}
local store=require("standalone_store")
local function v(o)return (type(o)=="table" or type(o)=="userdata") and o.IsValid and o:IsValid()end
function M.prepare(root,def)
    assert(store.models[def.model])
    if def.byKey then return def end
    local prefix=def.model:gsub("_game","")
    local zones=assert(loadfile(root.."Platforms/"..prefix.."Slots.lua","t",{}))()
    def.byKey,def.byNode,def.keys,def.zones={},{},{},zones
    local function include(key,n)
        def.byKey[key]=n
        if key~="CarStarterV2" then def.byNode[n.node]=key end
        table.insert(def.keys,key)
    end
    for _,n in ipairs(def.mounts)do
        if n.part>=0 and n.key~="CarMovableGasHatch" and n.key~="FlightReactor" then
            include(n.key,n)
            if n.node=="Battery" or n.node=="Radiator" or n.node=="Engine" or n.node=="Plate_F" then
                local z=zones[n.node]
                if z then for i=1,3 do n.pos[i]=z[i]+def.origin[i] end end
            end
        end
    end
    local pri=prefix=="Priora"
    for _,tag in ipairs({"FL","FR","RL","RR"})do
        local suffix=pri and ((tag:sub(1,1)=="F" and "Front_" or "Rear_")..tag:sub(2)) or tag
        local function nested(parent,child,node)
            local key=parent.."."..child
            include(key,{key=key,parent=parent,child=child,node=node})
        end
        nested("CarDoor"..tag,"CarEquipableV2",(pri and "DoorGlass_" or "Glass_Door_")..suffix)
        if tag:sub(1,1)=="F" then nested("CarDoor"..tag,"CarEquipableV3","Mirror_"..tag:sub(2)) end
        local rim="CarWheel"..tag:gsub("^R","B")
        nested(rim,"CarWheelyV2","Tire_"..tag)
        if prefix=="LC200" then def.byNode["Rim_"..tag]=rim end
    end
    for _,n in ipairs({"HatchLamp_L","HatchLamp_R","Wiper_R"})do def.byNode[n]="CarMovableBoot" end
    if not def.byNode.Plate_R then def.byNode.Plate_R="CarMovableBoot" end
    def.byNode.FuelTank="CarTankGasV2"
    def.byNode.Dashboard=nil -- fixed dash shell; the instrument is a separate item.
    return def
end
function M.slot(r,key)
    local n=r.layout.byKey[key]
    if not n then return end
    local s=r.sockets[key]
    if not s and n.parent then
        local holder=r.sockets[n.parent]
        local a=holder and holder.AttachedCarEquipableActor
        if v(a) then s=a[n.child] end
    end
    if v(s) or (r.client and type(s)=="table" and not s.IsValid) then return s end
end
function M.item(r,key)
    local slot=M.slot(r,key)
    if slot and v(slot.AttachedCarEquipableActor) then return slot.AttachedCarEquipableActor end
end
function M.class(item)
    local path=item:GetClass():GetFullName():match("%s(/%S+)$")
    assert(store.class(path),"unsupported item "..tostring(path))
    return path
end
function M.attach(s,a)
    assert(v(a) and v(s) and s.CanBeAttached~=false,"slot unavailable")
    assert(not v(s.AttachedCarEquipableActor) and not v(a.ParentCarEquipableV2),"already attached")
    assert(a.CarPart==s.CarPart,"incompatible part")
    assert(not v(a:GetAttachParentActor()),"part held or attached")
    s:PutInside(a)
    local parent=a:GetAttachParentActor()
    assert(v(parent) and parent:GetAddress()==s:GetOwner():GetAddress() and v(s.AttachedCarEquipableActor)
        and s.AttachedCarEquipableActor:GetAddress()==a:GetAddress() and v(a.ParentCarEquipableV2)
        and a.ParentCarEquipableV2:GetAddress()==s:GetAddress(),"DBH refused attachment")
    return a
end
function M.populate(r,saved)
    local P=require("platform_parts")
    if saved then
        for k,a in pairs(saved)do
            local n=assert(r.layout.byKey[k],"unknown slot "..k)
            assert(not n.parent or saved[n.parent],"unmounted nested item")
            assert(store.class(a.class) and store.id(a.id),"invalid saved item")
        end
    end
    local remaining=0
    for _,key in ipairs(r.layout.keys) do
        local n=r.layout.byKey[key]
        local s=M.slot(r,key)
        local record=saved and saved[key]
        if record or (not saved and s)then
            assert(s,"missing "..key)
            local cls
            if record then cls=StaticFindObject(record.class)
            elseif n.item and n.item~="" then cls=StaticFindObject(n.item)
            else
                cls=s.InitialCarEquipableActorClass
                if not v(cls)then cls=s.CarEquipableActorClass end
            end
            if v(cls) then
                local a=P.link(r,s,cls,record)
                assert(a.CarPart==s.CarPart,"part mismatch "..key)
                if record then
                    assert(M.class(a)==record.class,"class mismatch "..key)
                    if record.quantity and v(a.ItemTankComponent) then
                        a.ItemTankComponent.ActualQuantity=math.max(0,math.min(record.quantity,a.ItemTankComponent.MaxQuantity))
                    end
                    if record.charge and key=="CarBatteryV2" then a.CapacityLeft=record.charge end
                end
                if not store.guid(a.GuidUnique) then a.GuidUnique=StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid()end
                if record and n.parent and store.guid(a.GuidUnique)~=record.id then
                    a.GuidUnique=store.struct(record.id)
                end
                if record then assert(store.guid(a.GuidUnique)==record.id,"GUID mismatch "..key)end
                remaining=remaining+1
            elseif record or n.item then error("unloaded DBH class "..key) end
        end
    end
    assert(remaining>0,"empty build")
end
return M
