-- Native donor creation, based on parking.lua. No timers or direct save edits.
local D={}
local Classes=require("vehicle_classes")
local Store=require("standalone_store")
local family={Matiz_game="LadaCarNew",Priora_game="LadaCarNew",LC200_game="Roader"}
local pending={}
local rootPath=debug.getinfo(1,"S").source:match("^@(.+[/\\])Scripts[/\\]donor_build%.lua$")
local function v(o)return (type(o)=="userdata" or type(o)=="table")and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function klass(c)return c:GetClass():GetFName():ToString()end
local function allowed(c,model)
    return v(c) and family[model] and (klass(c)==family[model].."_C" or Classes.vehicle(c)==model)
end
local function record(c,own)
    local key=c:GetAddress()
    local q=pending[key]
    if not q then
        q={actor=c,car=c,ours=own==true,hidden={},owned={},fresh={},attached={},count=0,stable=0}
        pending[key]=q
    end
    return q
end
local function hide(q,o,created)
    if not v(o) then return end
    local k=o:GetAddress()
    if not q.hidden[k] then
        q.hidden[k]={actor=o,was=not created and o.bHidden==true}
    end
    if not o.bHidden then o:SetActorHiddenInGame(true) end
end
local function children(q)
    local out={}
    q.actor:GetAttachedActors(out,true,true)
    local list=out.OutActors or out
    local function child(o)
        if type(o)=="userdata" and tostring(o):find("RemoteUnrealParam",1,true)then o=o:get()end
        if not v(o) or same(o,q.actor) then return end
        local s=o.ParentCarEquipableV2
        if not v(s) or not same(s.AttachedCarEquipableActor,o) or not same(s:GetOwner(),o:GetAttachParentActor()) then return end
        hide(q,o,false)
        if q.ours and o.IsFromSave==false and not v(o.LastPlayerState) and not v(o.LastInventoryComponent) then
            q.attached[o:GetAddress()]=o
        end
    end
    if type(list)=="table" and not list.ForEach then
        for _,o in ipairs(list)do child(o)end
    else list:ForEach(function(_,raw)
        if type(raw)=="userdata" and tostring(raw):find("RemoteUnrealParam",1,true)then child(raw)
        else child(raw:get())end
    end) end
end
function D.hide(c)
    if not v(c) or (klass(c)~="LadaCarNew_C" and klass(c)~="Roader_C" and not Classes.vehicle(c)) then return false,"unexpected donor"end
    local q=record(c)
    hide(q,c,q.ours)
    local ok,err=pcall(children,q)
    if not ok then return false,tostring(err)end
    return true
end
function D.mark(c,model)
    if not allowed(c,model) or not c:HasAuthority() or c.FromSaveVar==true then return nil,"not a fresh authoritative donor" end
    local id=Store.guid(c.GuidGarage)
    if not id then id=assert(Store.guid(StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid()))end
    local marked=Store.tags[model]..id:sub(9)
    c.GuidGarage=Store.struct(marked)
    if Store.guid(c.GuidGarage)~=marked then return nil,"donor ID rejected"end
    return marked
end
function D.create(root,pc,model,pos,yaw,network)
    local name=family[model]
    if not name or not v(pc)or not pc:HasAuthority() then return nil,"server required or model unavailable"end
    local class,parts
    if Classes.enabled(root) then
        local ok,res,plan=pcall(Classes.prepare,model)
        if not ok then return nil,tostring(res)end
        class,parts=res,plan
    else class=StaticFindObject("/Game/BP/CarsV2/"..name.."."..name.."_C") end
    if not v(class)then return nil,"missing class "..name end
    local stat=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local a=math.rad(yaw or 0)*.5
    local tr={Translation=pos,Scale3D={X=1,Y=1,Z=1},Rotation={X=0,Y=0,Z=math.sin(a),W=math.cos(a)}}
    local c=stat:BeginDeferredActorSpawnFromClass(pc,class,tr,1,nil,1)
    if not v(c)then return nil,"spawn failed "..name end
    local q=record(c,true)
    q.root=root;q.model=model;q.network=network==true
    local ok,err=pcall(function()
        hide(q,c,true)
        c.SpawnWithOriginalPart=true
        c.Spawnchild=not parts
        q.classes=parts
        c.GuidGarage=StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid()
        local id=assert(D.mark(c,model))
        stat:FinishSpawningActor(c,tr,1)
        assert(allowed(c,model),"lost donor")
        if parts then
            assert(Classes.vehicle(c)==model,"unexpected vehicle class")
            Classes.defaults(c,parts)
        end
        if Store.guid(c.GuidGarage)~=id then c.GuidGarage=Store.struct(id)end
        assert(Store.guid(c.GuidGarage)==id,"donor identity changed")
        if q.network then c:SetReplicates(true);c:SetReplicateMovement(true)end
        assert(D.hide(c))
    end)
    if not ok then D.cancel(c);return nil,tostring(err) end
    return c
end
local function config(q,model)
    if q.plan then return q.plan end
    local root=q.root or rootPath or ""
    local layout=assert(loadfile(root.."Platforms/"..model..".lua","t",{}))()
    local plan={}
    for _,n in ipairs(layout.mounts)do
        if n.part>=0 and n.item~="" and n.key~="CarMovableGasHatch" then plan[#plan+1]=n end
    end
    if model=="LC200_game" then
        plan[#plan+1]={key="CarBanquetteLadaRear",item="/Game/BP/CarsV2/System/Actors/Roader/RoderBanquette.RoderBanquette_C"}
    end
    q.plan=plan
    return plan
end
local function check(c,model,complete)
    if not allowed(c,model)then return false,"invalid donor class" end
    local q=record(c)
    if q.model and q.model~=model then return false,"donor model mismatch"end
    q.model=model
    local ok,why=D.hide(c)
    if not ok then return false,why end
    if c:IsPlayerControlled() or not v(c.VehicleMesh) or not v(c.VehicleMesh.StaticMesh)then return false,"wait chassis"end
    q.count=q.count+1
    local full=complete~=false and (q.ours or c.FromSaveVar==false) and c:HasAuthority()
    -- Wait for DBH's staggered native assembly, including nested door and
    -- wheel slots. In particular, never populate an empty slot on tick 3.
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local now=clock:GetTimeSeconds(c)
    q.began=q.began or now
    q.changed=q.changed or now
    local settled=now-q.changed>=1.25 and now-q.began>= (full and 5 or 2)
    q.parents=q.parents or {}
    local identities={}
    local missing,added,live={},0,0
    local function slot(owner,key,path)
        local s=owner[key]
        if not v(s) then
            if full then missing[#missing+1]=key..":slot"end
            return
        end
        local item=s.AttachedCarEquipableActor
        local nested=not same(owner,c)
        local parentId=owner:GetAddress()
        if nested and not q.parents[parentId]then q.parents[parentId]=now end
        -- Doors and rims queue their own children. Never fill those child
        -- slots in the same frame as the parent, even if the car is settled.
        local mature=not nested or (now-q.parents[parentId]>=3.5 and now-q.changed>=2.5)
        if not v(item) and full and settled and mature and added<8 then
            -- InitialCarEquipableActorClass can be randomized independently
            -- on each hub. Use the model's matching rim on fresh builds.
            local class=(not nested and q.classes and q.classes[key]) or key:match("^CarWheel[FB][LR]$") and path and StaticFindObject(path)
            if not v(class)then class=s.InitialCarEquipableActorClass end
            if not v(class)then class=s.CarEquipableActorClass end
            if not v(class) and path then class=StaticFindObject(path)end
            if v(class) and not q.fresh[s:GetAddress()] then
                q.fresh[s:GetAddress()]=true
                local success,a=pcall(require("platform_parts").link,q,s,class)
                if not success then error(key..": "..tostring(a))end
                item=a;added=added+1
                hide(q,item,true)
            end
        end
        if v(item) then
            if full and not nested and q.classes and q.classes[key] then
                assert(same(item:GetClass(),q.classes[key]),"unexpected factory class "..key)
            end
            hide(q,item,false)
            if same(item:GetAttachParentActor(),owner) and same(item.ParentCarEquipableV2,s) and v(item.RootMeshComponent)then
                identities[#identities+1]=tostring(item:GetAddress())
                live=live+1
                return item
            end
        end
        if full then missing[#missing+1]=key end
    end
    for _,n in ipairs(config(q,model))do
        local item=slot(c,n.key,n.item)
        if item and n.key:match("^CarDoor[FR][LR]$")then
            slot(item,"CarEquipableV2")
            if n.key:match("^CarDoorF")then slot(item,"CarEquipableV3") end
        elseif item and n.key:match("^CarWheel[FB][LR]$")then slot(item,"CarWheelyV2") end
    end
    local signature=table.concat(identities,",")
    if signature~=q.signature or added>0 then
        q.signature=signature;q.changed=now;q.stable=0
        return false,"assembling "..live
    end
    if not settled then return false,"native assembly"end
    if #missing>0 then q.stable=0;return false,"waiting "..table.concat(missing,",")end
    if added>0 or live~=q.live then q.stable=0 end
    q.live=live
    if not c.VehicleMesh:IsSimulatingPhysics(FName("None")) then return false,"waiting physics"end
    local vel=c:GetVelocity()
    if vel.X^2+vel.Y^2+vel.Z^2>=625 then q.stable=0;return false,"moving"end
    q.stable=q.stable+1
    if q.stable<3 then return false,"settling"end
    if full and not q.checkedTires then
        local all,standard={},nil
        local wanted=model=="LC200_game" and "RoderRim_C" or "Rim15_C"
        for key,part in pairs({FL="DriverFront",FR="PassengerFront",BL="DriverBack",BR="PassengerBack"})do
            local rim=c["CarWheel"..key].AttachedCarEquipableActor
            local tire=v(rim) and v(rim.CarWheelyV2) and rim.CarWheelyV2.AttachedCarEquipableActor
            if v(tire)and type(tire.Radius)=="number" and tire.Radius>10 then
                all[#all+1]={t=tire,w=c["Vehicle_Wheel_"..part],r=tire.Radius}
                if klass(rim)==wanted then standard=standard or tire.Radius end
            end
        end
        if #all==4 then
            table.sort(all,function(a,b)return a.r<b.r end)
            standard=standard or all[2].r
            for _,x in ipairs(all)do
                if math.abs(x.r-standard)>.25 and v(x.w) and not v(x.t.LastPlayerState) and not x.t.IsFromSave then
                    x.t.Radius=standard
                    x.w:UpdateWheelRadius()
                    print(("[Jet8-wheel] %s radius %.1f -> %.1f\n"):format(model,x.r,standard))
                end
            end
        end
        q.checkedTires=true
    end
    -- A native late child can supersede one we created. Only discard an
    -- untouched item recorded by this pending build if DBH now owns its slot.
    for _,o in ipairs(q.owned)do
        if v(o) and not o:IsActorBeingDestroyed() and o.IsFromSave==false and
           not v(o.LastPlayerState) and not v(o.LastInventoryComponent) and not v(o.PlayerOnSeat) then
            local slot=o.ParentCarEquipableV2
            local actual=v(slot) and slot.AttachedCarEquipableActor
            if v(actual) and not same(actual,o) and same(actual.ParentCarEquipableV2,slot)
               and same(o:GetAttachParentActor(),slot:GetOwner()) and
               same(actual:GetAttachParentActor(),slot:GetOwner()) and actual.CarPart==o.CarPart
               and q.fresh[slot:GetAddress()] then
                q.hidden[o:GetAddress()]=nil
                o:K2_DestroyActor()
            end
        end
    end
    return true,"ready "..live
end
function D.ready(c,model,complete)
    local ok,result,why=pcall(check,c,model,complete)
    if not ok then return false,tostring(result)end
    return result,why
end
function D.reveal(c)
    if not v(c)then return false end
    local q=pending[c:GetAddress()]
    if not q or not same(c,q.actor) then return false end
    pending[c:GetAddress()]=nil
    for _,t in pairs(q.hidden)do
        if v(t.actor) and not t.was and not same(t.actor,c) then t.actor:SetActorHiddenInGame(false)end
    end
    if q.ours or not q.hidden[c:GetAddress()].was then c:SetActorHiddenInGame(false)end
    return true
end
function D.cancel(c)
    if not v(c)then return false end
    local q=pending[c:GetAddress()]
    if not q or not q.ours or not same(c,q.actor) or not c:HasAuthority() or c:IsPlayerControlled() then return false end
    pcall(children,q)
    pending[c:GetAddress()]=nil
    for _,o in ipairs(q.owned)do
        if v(o) then q.attached[o:GetAddress()]=o end
    end
    local function belongs(o)
        for depth=1,6 do
            if same(o,c)then return true end
            if not v(o)then return false end
            local s=o.ParentCarEquipableV2
            local parent=o:GetAttachParentActor()
            if not v(s) or not same(s.AttachedCarEquipableActor,o) or not same(parent,s:GetOwner()) then return false end
            o=parent
        end
        return false
    end
    local dispose={}
    for _,o in pairs(q.attached)do if belongs(o) then dispose[#dispose+1]=o end end
    for _,o in ipairs(dispose)do if v(o) then o:K2_DestroyActor()end end
    if v(c)then c:K2_DestroyActor() end
    return true
end
return D
