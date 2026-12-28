local L=require("standalone_layout")
local Store=require("standalone_store")
local V=require("standalone_visual")
local M={}
local Classes=require("vehicle_classes")
local function valid(o)return o and o:IsValid()end
function M.layout(s,model)
    assert(Store.models[model],"unsupported part family")
    s.catalogs=s.catalogs or {}
    if not s.catalogs[model] then
        s.catalogs[model]=L.prepare(s.root,assert(loadfile(s.root.."Platforms/"..model..".lua","t",{}))())
    end
    return s.catalogs[model]
end
function M.catalog(s,model)
    local layout=M.layout(s,model)
    local list={}
    for _,k in ipairs(layout.keys)do
        local n=layout.byKey[k]
        if n.part and Store.class(n.item) then list[k]={class=n.item,node=n.node,part=n.part,kind=n.kind} end
    end
    return list
end
function M.update(s)
    for id,r in pairs(s.loot or {})do
        if not valid(r.base) or valid(r.base.ParentCarEquipableV2) then
            V.release(r);s.loot[id]=nil
        end
    end
end
function M.spawn(s,model,key,pos,yaw)
    local layout=M.layout(s,model)
    local q=assert(M.catalog(s,model)[key],"unknown loot slot")
    local def=Classes.enabled(s.root) and Classes.items[model][key]
    local cls
    if def then cls=Classes.load(def) else cls=StaticFindObject(q.class)end
    assert(valid(cls),"part class unavailable")
    assert(math.abs(pos.X)<1e10 and math.abs(pos.Y)<1e10 and math.abs(pos.Z)<1e10 and math.abs(yaw or 0)<3600)
    local a=math.rad(yaw or 0)/2
    local tr={Translation=pos,Rotation={X=0,Y=0,Z=math.sin(a),W=math.cos(a)},Scale3D={X=1,Y=1,Z=1}}
    local stat=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local actor=stat:BeginDeferredActorSpawnFromClass(s.pc,cls,tr,1,nil,1)
    assert(valid(actor),"part spawn")
    local r={model=model,layout=layout,base=actor,parts={},loose=key,origin={X=0,Y=0,Z=0}}
    local ok,e=pcall(function()
        actor.Spawnchild=false
        stat:FinishSpawningActor(actor,tr,1)
        assert(actor.CarPart==q.part and not valid(actor.ParentCarEquipableV2),"unexpected loot class")
        if not Store.guid(actor.GuidUnique) then actor.GuidUnique=StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid() end
        if s.role=="host"then actor:SetReplicates(true);actor:SetReplicateMovement(true)end
        local id=assert(Store.guid(actor.GuidUnique),"loot GUID")
        if key~="CarStarterV2" and key~="CarDashboardV2" then V.start(s.root,r) end
        s.loot=s.loot or {};s.loot[id]=r
        if s.sync then pcall(s.sync.register,s.sync,r) end
    end)
    if not ok then V.release(r);if valid(actor) then actor:K2_DestroyActor() end;error(e)end
    return actor
end
return M
