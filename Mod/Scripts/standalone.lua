-- DBH standalone vehicle session: only use from the approved world runtime.
local S={}
local Store=require("standalone_store")
local L=require("standalone_layout")
local V=require("standalone_visual")
local A=require("standalone_assembly")
local F=require("factory")
local loot=require("standalone_loot")
local function valid(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function same(a,b)return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()end
local function guard(fn,...)
    local ok,res,detail=pcall(fn,...)
    if not ok then return nil,tostring(res) end
    return res,detail
end
local function isBase(o)return valid(o) and o:GetClass():GetFName():ToString()=="AVS_Template_Vehicle_C"end
local function bind(root,base,model,sockets,id,verifiedLayout)
    assert(Store.models[model] and isBase(base) and not base:HasAuthority(),"not a mirrored AVS actor")
    local guid=Store.guid(base.GuidGarage)
    if guid then
        assert(not id or guid==id,"client GUID mismatch")
        for name,prefix in pairs(Store.tags)do
            if guid:sub(1,8)==prefix then assert(name==model,"model mismatch") end
        end
    else
        -- Connection-local key only. Never trust this to spawn/save anything.
        assert(verifiedLayout==true and id and next(sockets),"unidentified AVS actor")
        guid=id
    end
    local layout=L.prepare(root,assert(loadfile(root.."Platforms/"..model..".lua","t",{}))())
    local o=layout.origin
    local rig={id=guid,base=base,parts={},model=model,layout=layout,sockets=sockets,client=true,
        origin={X=o[1],Y=o[2],Z=o[3]}}
    rig.car=base
    rig.car=F.view(rig)
    local ok,e=pcall(V.start,root,rig)
    if not ok then V.release(rig);error(e) end
    return rig
end
function S.bind(...)return guard(bind,...)end
function S.unbind(r)
    if not r or not r.client then return end
    V.release(r);r.refresh=nil
end
local function pose(c)
    local p=c:K2_GetActorLocation()
    return {X=p.X,Y=p.Y,Z=p.Z},c:K2_GetActorRotation().Yaw
end
local function snapshot(r)
    local pos,yaw=pose(r.base)
    local rec={id=r.id,model=r.model,pos=pos,yaw=yaw,items={}}
    for _,key in ipairs(r.layout.keys)do
        local a=L.item(r,key)
        if a then
            local slot=L.slot(r,key)
            assert(same(a.ParentCarEquipableV2,slot) and same(a:GetAttachParentActor(),slot:GetOwner()),"unstable link "..key)
            local q={class=L.class(a),id=assert(Store.guid(a.GuidUnique),"part missing GUID "..key)}
            if key=="CarBatteryV2" then q.charge=a.CapacityLeft end
            if (key=="CarTankGasV2" or key=="CarRadiatorV2" or key=="CarMotorV2") and valid(a.ItemTankComponent) then
                q.quantity=a.ItemTankComponent.ActualQuantity
            end
            rec.items[key]=q
        end
    end
    if r.starter then require("starter_car").snapshot(r,rec)end
    assert(next(rec.items),"empty frame, preserving previous checkpoint")
    return rec
end
local function authority(s)
    assert(not s.closed and valid(s.pc) and s.pc:HasAuthority(),"server authority required")
    assert(s.role=="solo" or s.role=="host","wrong role")
    assert(s.ready and not s.failed,"restore incomplete")
end
local function save(s)
    authority(s)
    local records={}
    for k,rec in pairs(s.records)do records[k]=rec end
    for k,r in pairs(s.rigs)do
        if valid(r.base) then records[k]=snapshot(r) end
    end
    Store.save(s.path,s.world,records)
    s.records=records;s.dirty=false;s.savedAt=os.time()
    return true
end
local function register(s,r)
    assert(not s.rigs[r.id],"duplicate vehicle")
    s.rigs[r.id]=r
    return r
end
local function restore(s)
    assert(not s.closed and s.pc:HasAuthority() and s.role~="client","authority required")
    if s.ready then return 0,s.failures end
    s.ready=true;s.failed=true
    local count=0
    if next(s.records)then
        local cars,items={},{}
        for _,c in ipairs(FindAllOf("VehicleSystemBase") or {})do
            if valid(c) and same(c:GetWorld(),s.pc:GetWorld())then
                local id=Store.guid(c.GuidGarage)
                if id then cars[id]=c end
            end
        end
        for _,a in ipairs(FindAllOf("CarItemEquipableActor_C")or {})do
            if valid(a) and same(a:GetWorld(),s.pc:GetWorld())then
                local id=Store.guid(a.GuidUnique)
                if id then items[id]=a end
            end
        end
        for k,q in pairs(s.records)do
            local ok,e=pcall(function()
                local old=cars[k]
                if old and F.active[old:GetAddress()] then
                    local r=F.active[old:GetAddress()]
                    assert(r.id==k and r.model==q.model and r.standalone,"existing frame conflict")
                    return register(s,r)
                end
                if old then
                    assert(isBase(old) and not old:IsPlayerControlled() and old:HasAuthority(),"existing frame conflict")
                    local list={}
                    old:GetAttachedActors(list,true,false)
                    assert(#list==0,"saved chassis has attached actors")
                end
                for _,a in pairs(q.items)do assert(not items[a.id],"part already exists in world "..a.id)end
                local r=A.spawn(s.root,s.pc,q.model,q.pos,q.yaw,q,s.role=="host")
                register(s,r)
                -- A native reload can leave just our empty AVS frame. The new
                -- complete car must exist before retiring that exact old frame.
                if old then old:K2_DestroyActor()end
            end)
            if ok then count=count+1 else s.failures[k]=tostring(e) end
        end
    end
    s.failed=next(s.failures)~=nil
    return count,s.failures
end
local function spawn(s,model,pos,yaw,initialize,commit)
    authority(s)
    assert(Store.models[model],"unknown standalone vehicle")
    assert(math.abs(pos.X)<1e10 and math.abs(pos.Y)<1e10 and math.abs(pos.Z)<1e10 and math.abs(yaw or 0)<=3600)
    local r=register(s,A.spawn(s.root,s.pc,model,pos,yaw or 0,nil,s.role=="host"))
    local ok,e=pcall(function()
        if initialize then initialize(r);A.sync(r)end
        save(s)
        if commit then commit(r) end
    end)
    if not ok then
        s.rigs[r.id]=nil
        if s.records[r.id] then
            s.records[r.id]=nil
            local clean,problem=pcall(Store.save,s.path,s.world,s.records)
            if not clean then
                s.failed=true
                e=tostring(e).."; rollback registry: "..tostring(problem)
            end
        end
        F.active[r.base:GetAddress()]=nil
        V.release(r);F.destroy(r);error(e)
    end
    return r
end
local function edit(s,id,key,item)
    authority(s)
    local r=assert(s.rigs[id],"unknown vehicle")
    assert(valid(r.base) and r.base:HasAuthority() and not r.base:IsPlayerControlled(),"park and exit")
    local slot=assert(L.slot(r,key),"unknown slot")
    local a=slot.AttachedCarEquipableActor
    if item then
        assert(item:HasAuthority() and same(item:GetWorld(),r.base:GetWorld()) and Store.guid(item.GuidUnique),"invalid item")
        L.class(item)
        a=L.attach(slot,item)
    else
        assert(valid(a) and slot.CanBeRemoved~=false,"cannot detach")
        assert(not valid(a.PlayerOnSeat),"seat occupied")
        slot:DettachAttachedCarEquipableActor(true)
        assert(not valid(slot.AttachedCarEquipableActor) and not valid(a.ParentCarEquipableV2),"detach refused")
    end
    s.dirty=true;loot.update(s);A.sync(r)
    save(s)
    return a
end
local function remove(s,id)
    authority(s)
    local r=assert(s.rigs[id],"unknown vehicle")
    assert(valid(r.base) and r.base:HasAuthority() and not r.base:IsPlayerControlled(),"car occupied")
    local owned={}
    for _,a in ipairs(r.owned)do if valid(a)then owned[a:GetAddress()]=true end end
    local attached={}
    for _,key in ipairs(r.layout.keys)do
        local a=L.item(r,key)
        if a then
            assert(owned[a:GetAddress()] and not valid(a.PlayerOnSeat),"remove borrowed part or passenger first")
            attached[#attached+1]=a
        end
    end
    assert(not valid(r.sockets.FlightReactor.AttachedCarEquipableActor),"remove booster first")
    local old=s.records[id]
    s.rigs[id]=nil;s.records[id]=nil
    local ok,e=pcall(save,s)
    if not ok then s.rigs[id]=r;s.records[id]=old;error(e)end
    F.active[r.base:GetAddress()]=nil
    V.release(r);r.owned=attached;F.destroy(r)
    return true
end
local function update(s)
    authority(s)
    loot.update(s)
    for _,r in pairs(s.rigs)do
        if valid(r.base) and A.sync(r) then s.dirty=true end
    end
    if s.dirty or os.time()-s.savedAt>=s.autosave then return save(s)end
    return true
end
local function lootAction(s,op,...)
    authority(s);return op(s,...)
end
local Session={}
function Session:lootCatalog(...)return guard(lootAction,self,loot.catalog,...)end
function Session:spawnPart(...)return guard(lootAction,self,loot.spawn,...)end
function Session:spawn(...)return guard(spawn,self,...)end
function Session:restore()return guard(restore,self)end
function Session:save()return guard(save,self)end
function Session:update()return guard(update,self)end
function Session:detach(id,key)return guard(edit,self,id,key,nil)end
function Session:attach(id,key,item)
    if not valid(item)then return nil,"invalid item"end
    return guard(edit,self,id,key,item)
end
function Session:remove(id)return guard(remove,self,id)end
function Session:close()
    if self.closed then return true end
    local ok,e=true,nil
    if self.ready and not self.failed and valid(self.pc) then ok,e=self:save()end
    self.closed=true
    return ok,e
end
local function open(root,pc,world,opt)
    opt=opt or {}
    assert(valid(pc) and pc:HasAuthority(),"server required")
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local role=sys:IsStandalone(pc) and "solo" or "host"
    assert(not opt.role or opt.role==role,"network role mismatch")
    assert(Store.id(world),"invalid world")
    local path=root.."state/standalone-"..world..".txt"
    local records,firstAccess=Store.load(path,world)
    return setmetatable({root=root,pc=pc,role=role,world=world,rigs={},records=records,firstAccess=firstAccess,
        savedAt=os.time(),autosave=opt.autosave or 20,path=path,failures={}},{__index=Session})
end
function S.open(...)return guard(open,...)end
return S
