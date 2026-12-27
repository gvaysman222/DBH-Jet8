local P={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function log(s)print("[DBH-parts] "..s.."\n")end
function P.dispose(r)
    for i=#r.owned,1,-1 do
        local o=r.owned[i];if v(o) then o:K2_DestroyActor() end
    end
    if v(r.car) then r.car:K2_DestroyActor() end
end
function P.link(r,s,cls,record)
    if v(s.AttachedCarEquipableActor) then return s.AttachedCarEquipableActor end
    local stat=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local t={Translation=s:K2_GetComponentLocation(),Scale3D=vec(1,1,1),Rotation={X=0,Y=0,Z=0,W=1}}
    local item=stat:BeginDeferredActorSpawnFromClass(r.car,cls,t,1,nil,1)
    assert(v(item),"part rejected")
    table.insert(r.owned,item)
    item.Spawnchild=false
    if record then item.GuidUnique=require("standalone_store").struct(record.id) end
    stat:FinishSpawningActor(item,t,1)
    if record then item.GuidUnique=require("standalone_store").struct(record.id) end
    if r.network then item:SetReplicates(true);item:SetReplicateMovement(true) end
    item:SetActorHiddenInGame(true)
    assert(v(item) and v(s),"missing object")
    s:PutInside(item)
    if not v(s.AttachedCarEquipableActor) and not v(item.ParentCarEquipableV2) then
        item.ParentCarEquipableV2=s
        s.AttachedCarEquipableActor=item
        item:OnRepParentCarEquipableV2(true)
        s:OnRepAttachedCarEquipableActor()
    end
    assert(same(item,s.AttachedCarEquipableActor) and same(item.ParentCarEquipableV2,s) and same(item:GetAttachParentActor(),s:GetOwner()),"part parent mismatch "..item:GetFullName())
    return item
end
function P.populate(root,r,select)
    r.owned=r.owned or {}
    local def=assert(loadfile(root.."Platforms/"..r.model..".lua","t",{}))()
    local total,attached=0,0
    for _,n in ipairs(def.mounts) do
        local s=r.sockets[n.key]
        if n.part>=0 and n.key~="CarMovableGasHatch" and n.item~="" and (not select or select[n.key]) then
            total=total+1
            local cls=StaticFindObject(n.item)
            local ok,item=pcall(P.link,r,s,cls)
            if ok then attached=attached+1
            else log(n.key.." "..tostring(item)) end
        end
    end
    log(("%s native parts=%d/%d"):format(r.model,attached,total))
    return attached,total
end
return P
