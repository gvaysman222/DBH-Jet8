-- Explicit new-game selection only. No automatic spawns, key hooks or game saves.
local G=require("garage_spawn")
local Store=require("standalone_store")
local L=require("standalone_layout")
local M={}
local types={"empty_fuel","no_oil","rust","loose"}
local valid={empty_fuel=true,no_oil=true,rust=true,loose=true,random=true}
local painted={"Body","CarMovableHood","CarMovableBoot","CarDoorFL","CarDoorFR","CarDoorRL","CarDoorRR","CarEquipableV22","CarEquipableV23"}
local function v(a)return (type(a)=="userdata" or type(a)=="table")and a:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function dist(a,b)return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2 end
local function pos(a)
    local p=a:K2_GetActorLocation()
    return vec(p.X,p.Y,p.Z)
end
local function item(r,key)return assert(L.item(r,key),"missing "..key)end
local function owner(r,key)return key=="Body" and r.base or L.item(r,key)end
local function readRust(a)
    local d=v(a) and a.MaterialDynComponent
    if not v(d)then return end
    local level
    d.ListDynParam:ForEach(function(_,row)
        local val=row:get()
        if val.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()=="Rust and wear"then
            level=math.min(1,math.max(0,val.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81))
        end
    end)
    return level
end
local function rust(a,level)
    if not v(a) or not v(a.MaterialDynComponent) then return false end
    local d=a.MaterialDynComponent
    d:UpdateDynParam({Key_2_9A8C438B4224A6B1657E3997CF43EB5B=FName("Rust and wear"),
        ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81=level,
        IsScalarParameter_11_EA81612E4CFE7ABB1E2351A611997EA1=true},false)
    return math.abs((readRust(a) or -1)-level)<.01
end
local function liquid(r,key,amount)
    local a=item(r,key)
    local tank=a.ItemTankComponent
    assert(v(tank) and tank.MaxQuantity>0 and tank.MaxQuantity<1000,"tank unavailable "..key)
    local goal=math.min(amount or tank.MaxQuantity,tank.MaxQuantity)
    local ty
    if goal>.001 then
        local allowed={}
        tank.FluidAccepted:ForEach(function(_,q)
            local t=q:get()
            allowed[t]=true
            if key~="CarTankGasV2"then ty=ty or t end
        end)
        if key=="CarTankGasV2"then
            local engine=L.item(r,"CarMotorV2")
            if engine and engine.GasType then
                engine.GasType:ForEach(function(_,q)if allowed[q:get()]then ty=ty or q:get()end end)
            elseif allowed[tank.ForceValidFluidType] then ty=tank.ForceValidFluidType end
            if not ty then tank.FluidAccepted:ForEach(function(_,q)ty=ty or q:get()end)end
        end
        assert(ty~=nil,"unsupported fluid "..key)
    end
    tank:EmptyTank()
    if ty~=nil then
        tank:UpdateFluidMap({FluidType_2_3FEF52254C42CACD89BCB090838F9BEB=ty,
            Value_5_22AE2EBC4B5FE6FECBBC58B9FD6C03CC=goal},true,true,nil,true,false,nil,true)
    end
    local q={}
    tank:GetQuantityTotal(q)
    assert(type(q.Output_Get)=="number" and math.abs(q.Output_Get-goal)<.01,"tank readback "..key)
    if math.abs(tank.ActualQuantity-goal)>.01 then tank.ActualQuantity=goal;tank:OnRep_ActualQuantity()end
end
local transparent={R=0,G=0,B=0,A=0}
local function garage(lib,pc,x,y,z)
    local h={}
    if not lib:LineTraceSingle(pc,vec(x,y,z+82),vec(x,y,z-105),0,false,{},0,h,true,transparent,transparent,0) then return end
    local m=h.Component and h.Component:get()
    if not v(m) or h.ImpactNormal.Z<.975 then return end
    local kind=m:GetCollisionObjectType()
    if kind~=0 and not(kind==1 and m:GetFullName():find("L_SpawnHouse",1,true))then return end
    local inside=m:GetFullName():find("L_SpawnHouse",1,true)~=nil
    if not inside then
        local top={}
        if lib:LineTraceSingle(pc,vec(x,y,z+100),vec(x,y,z+650),0,false,{},0,top,true,transparent,transparent,0)then
            local u=top.Component and top.Component:get()
            inside=v(u) and u:GetFullName():find("L_SpawnHouse",1,true)~=nil
        end
    end
    if not inside then return end
    return h.ImpactPoint.Z
end
local function station(lib,pc,dada)
    local p=pos(dada)
    local yaw=dada:K2_GetActorRotation().Yaw
    local a=math.rad(yaw)
    local co,si=math.cos(a),math.sin(a)
    local found=false
    for _,dx in ipairs({0,75,-75,145,-145,215,-215})do
        for _,dy in ipairs({185,-185,245,-245})do
            local x,y=p.X+dx*co-dy*si,p.Y+dx*si+dy*co
            local z=garage(lib,pc,x,y,p.Z)
            if z then
                found=true
                if dist(pos(pc.Pawn),vec(x,y,z+90))>108^2 and not G.occupied(lib,pc,vec(x,y,z+45),yaw,vec(32,30,42))then
                    return true,vec(x,y,z+33)
                end
            end
        end
    end
    return found
end
-- Only direct and nested factory equipment of this fresh Dada is removable.
-- Unrecognised attachments (including cargo or a seat occupant) cancel the swap.
local function factoryTree(dada,pc)
    assert(dada:GetClass():GetFullName():match(" /Game/BP/CarsV2/LadaCarNew%.LadaCarNew_C$"),"unexpected base")
    assert(v(dada.VehicleMesh) and not dada.InPontElevateur and not dada:IsActorBeingDestroyed(),"starter unavailable")
    assert(Store.id(Store.guid(dada.GuidGarage)),"missing factory ID")
    local out={}
    dada:GetAttachedActors(out,true,true)
    local list=out.OutActors or out
    local ignored={dada}
    local owners={[dada:GetAddress()]=true}
    local ids={}
    local function collect(a)
        assert(v(a) and same(a:GetWorld(),pc:GetWorld()) and a:HasAuthority(),"unverified attachment")
        assert(a.IsFromSave==false and not a.FromInventory and not v(a.LastPlayerState) and not v(a.LastInventoryComponent),"previously used part")
        assert(not v(a.PlayerOnSeat) and not v(a.PlayerController) and not a:IsActorBeingDestroyed(),"occupied attachment")
        local id=assert(Store.guid(a.GuidUnique),"missing factory part ID")
        assert(not ids[id] and not owners[a:GetAddress()] and Store.class(a:GetClass():GetFullName():match("%s(/%S+)$")),"non-factory attachment")
        assert(a.CarPart~=108 and a.K2_DestroyActor,"unsupported factory item")
        assert(not v(a.LastParentCarEquipable) or same(a.LastParentCarEquipable,a.ParentCarEquipableV2),"previous attachment")
        ids[id]=a:GetAddress()
        owners[a:GetAddress()]=true
        ignored[#ignored+1]=a
    end
    if type(list)=="table" and not list.ForEach then
        for _,a in ipairs(list)do
            if type(a)=="userdata" and tostring(a):find("RemoteUnrealParam",1,true) then a=a:get() end
            collect(a)
        end
    else list:ForEach(function(_,row)collect(row:get())end)end
    assert(#ignored>=3 and #ignored<160,"incomplete factory equipment inventory")
    for i=2,#ignored do
        local child=ignored[i]
        for depth=1,8 do
            local holder=child.ParentCarEquipableV2
            local parent=child:GetAttachParentActor()
            assert(v(holder) and v(parent) and owners[parent:GetAddress()] and same(holder:GetOwner(),parent)
                and same(holder.AttachedCarEquipableActor,child) and holder.CarPart==child.CarPart,"foreign item or loose cargo")
            if same(parent,dada) then break end
            assert(depth<8,"invalid attachment graph")
            child=parent
        end
    end
    return ignored,ids
end
local function verifyTree(a,b)
    for k,id in pairs(a)do assert(b[k]==id,"factory equipment changed")end
    for k,id in pairs(b)do assert(a[k]==id,"unexpected new factory part")end
end
local function context(root,s,pc,inspect)
    assert(s and s.root==root and same(s.pc,pc) and s.firstAccess and not s.starterUsed and (s.newWorld==true or inspect==true),
        "not the first session of this world")
    assert(s.ready and not s.failed and not s.closed and not next(s.records or {}) and not next(s.rigs),"existing garage")
    local lib,_,pawn=G.admit(s)
    local p=pos(pawn)
    local anchor
    for _,a in ipairs(FindAllOf("LadaCarNew_C") or {})do
        if v(a) and same(pc:GetWorld(),a:GetWorld()) and a:HasAuthority() and dist(pos(a),p)<2300^2 then
            assert(a.FromSaveVar==false and not a:IsPlayerControlled(),"loaded or occupied Dada")
            local speed=a:GetVelocity()
            assert(speed.X^2+speed.Y^2+speed.Z^2<16,"Dada is moving")
            local fresh=0
            for _,k in ipairs({"CarSeatDriver","CarWheelFL","CarWheelFR","CarDoorFL","CarDoorFR","CarTankGasV2"})do
                local slot=a[k]
                local part=v(slot) and slot.AttachedCarEquipableActor
                if v(part)then
                    assert(part.IsFromSave~=true,"loaded starter parts")
                    if part.IsFromSave==false then fresh=fresh+1 end
                end
            end
            if fresh>=2 then
                assert(not anchor,"multiple Dadas nearby")
                anchor=a
            end
        end
    end
    assert(anchor,"fresh Dada not identified")
    local housed,battery=station(lib,pc,anchor)
    assert(housed,"starting garage not identified")
    local ignored,ids=factoryTree(anchor,pc)
    return lib,pawn,anchor,battery,ignored,ids
end
function M.isNew(root,s,pc,inspect)
    local ok,msg=pcall(context,root,s,pc,inspect)
    if ok then return true end
    return false,tostring(msg)
end
local function fill(r,defect)
    liquid(r,"CarMotorV2",defect=="no_oil" and 0 or nil)
    liquid(r,"CarRadiatorV2")
    liquid(r,"CarTankGasV2",defect=="empty_fuel" and 0 or 15)
    local wear=defect=="rust" and .82 or .015
    local changed=0
    for _,k in ipairs(painted)do
        if rust(owner(r,k),wear)then changed=changed+1 end
    end
    if defect=="rust" then assert(changed>=1,"no writable rust surface")end
end
local function split(r,target)
    local slot=L.slot(r,"CarBatteryV2")
    local battery=item(r,"CarBatteryV2")
    assert(slot.CanBeRemoved~=false,"battery locked")
    slot:DettachAttachedCarEquipableActor(true)
    assert(not L.item(r,"CarBatteryV2") and not v(battery.ParentCarEquipableV2),"battery did not detach")
    assert(battery:K2_TeleportTo(target,{Pitch=0,Yaw=0,Roll=0}),"unsafe battery position")
    local mesh=battery.RootMeshComponent
    if v(mesh) and mesh:IsSimulatingPhysics(FName("None")) then
        local zero=vec(0,0,0)
        mesh:K2_SetWorldLocation(target,false,{},true)
        mesh:SetPhysicsLinearVelocity(zero,false,FName("None"))
        mesh:SetPhysicsAngularVelocityInDegrees(zero,false,FName("None"))
        assert(dist(mesh:K2_GetComponentLocation(),target)<35^2,"battery physics position")
    end
    assert(dist(pos(battery),target)<35^2,"unexpected battery position")
    r.garagePart={key="CarBatteryV2",id=assert(Store.guid(battery.GuidUnique)),pos=pos(battery)}
    r.garageActor=battery
end
-- For the native car branch the game's own save system owns the donor.
-- Never assign a new fault when a tagged vehicle is loaded.
function M.donorPoint(root,s,pc,model)
    local lib,pawn,anchor,battery,tree,ids=context(root,s,pc,true)
    local at,yaw=G.exact(lib,pc,model,anchor,tree)
    return {car=anchor,at=at,yaw=yaw,drop=battery,tree=tree,ids=ids}
end
function M.donorGarage(pc,actor)
    return station(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"),pc,actor)
end
function M.donorConfigure(s,car,model,battery)
    local layout=require("standalone_loot").layout(s,model)
    local r={base=car,layout=layout,sockets=car}
    local defect=types[tonumber(s.world:sub(-8),16)%(battery and 4 or 3)+1]
    fill(r,defect)
    if defect=="loose" then split(r,battery)end
    return defect
end
function M.retire(point)
    local anchor=point.car
    assert(v(anchor) and anchor.FromSaveVar==false and not anchor:IsPlayerControlled(),"original car changed")
    local _,ids=factoryTree(anchor,anchor)
    verifyTree(point.ids,ids)
    -- K2_DestroyActor is deferred. IsActorBeingDestroyed can be false on
    -- the return frame. Keep the completed replacement after this call.
    anchor:K2_DestroyActor()
    for i=#point.tree,2,-1 do
        local a=point.tree[i]
        pcall(function()if v(a) and not a:IsActorBeingDestroyed() then a:K2_DestroyActor() end end)
    end
end
local function start(root,s,pc,model,defect)
    assert(Store.models[model] and valid[defect],"invalid starter selection")
    local lib,pawn,anchor,drop,ignored,ids=context(root,s,pc)
    local where,yaw=G.exact(lib,pc,model,anchor,ignored)
    if drop then
        local t=math.rad(yaw)
        local lateral=math.abs((drop.Y-where.Y)*math.cos(t)-(drop.X-where.X)*math.sin(t))
        if lateral<165 then drop=nil end
    end
    if defect=="random"then
        local count=drop and 4 or 3
        defect=types[tonumber(s.world:sub(-8),16)%count+1]
    end
    if defect=="loose"then assert(drop,"no clear garage floor for part")end
    local freshId=Store.guid(anchor.GuidGarage)
    local function commit(r)
        -- Same game-thread call. The new graph and registry have already
        -- passed their validation; do not yield during the final checks.
        local disk=Store.load(s.path,s.world)
        local rec=assert(disk[r.id],"missing committed car")
        assert(Store.guid(anchor.GuidGarage)==freshId and same(anchor:GetWorld(),pc:GetWorld()),"changed starter identity")
        assert(rec.starter==defect and rec.model==model and Store.guid(r.base.GuidGarage)==r.id,"checkpoint mismatch")
        assert(dist(pos(r.base),where)<.25 and dist(pos(anchor),where)<.25,"unexpected placement")
        local d=r.base:K2_GetActorRotation().Yaw
        assert(math.abs((d-yaw+180)%360-180)<.25 and math.abs((anchor:K2_GetActorRotation().Yaw-yaw+180)%360-180)<.25,"unexpected heading")
        assert(s.newWorld==true and not anchor:IsPlayerControlled() and anchor.FromSaveVar==false,"starter state changed")
        G.admit(s)
        local _,now=factoryTree(anchor,pc)
        verifyTree(ids,now)
        for _,key in ipairs({"CarMotorV2","CarTankGasV2","CarRadiatorV2","CarSeatDriver","CarWheelFL","CarWheelFR","CarWheelBL","CarWheelBR"}) do
            assert(rec.items[key] and L.item(r,key),"incomplete replacement "..key)
        end
        assert(#r.wheels==4 and r.updates.settle,"missing AVS startup")
        -- Commit point: destroy the verified root first. If refused, no
        -- children have been touched, so the caller can remove our new car.
        anchor:K2_DestroyActor()
        assert(not v(anchor) or anchor:IsActorBeingDestroyed(),"starter retirement rejected")
        -- Never scan the world for cleanup. Only the validated list survives
        -- the commit; UE may already have retired some of those children.
        for i=#ignored,2,-1 do
            local ok,e=pcall(function()
                local child=ignored[i]
                if v(child) and not child:IsActorBeingDestroyed() then
                    child:K2_DestroyActor()
                    assert(not v(child) or child:IsActorBeingDestroyed(),"factory component refused removal")
                end
            end)
            if not ok then print("[Jet8-starter] retirement incomplete "..tostring(e).."\n") end
        end
    end
    local rig,err=s:spawn(model,where,yaw,function(r)
        r.starter=defect
        fill(r,defect)
        if defect=="loose"then split(r,drop)end
    end,commit)
    assert(rig,err)
    s.starterUsed=true
    print(("[Jet8-starter] %s %s %s\n"):format(model,defect,rig.id))
    return rig,defect
end
function M.start(...)
    local ok,rig,reason=pcall(start,...)
    if not ok then return nil,tostring(rig)end
    return rig,reason
end
function M.snapshot(r,rec)
    rec.starter=r.starter
    rec.wear={}
    for _,k in ipairs(painted)do rec.wear[k]=readRust(owner(r,k))end
    if r.garagePart and not L.item(r,r.garagePart.key)then
        local a=r.garageActor
        if v(a) and v(a.ParentCarEquipableV2) then r.garagePart=nil;r.garageActor=nil
        else
            if v(a) then r.garagePart.pos=pos(a) end
            rec.garagePart=r.garagePart
        end
    else r.garagePart=nil;r.garageActor=nil end
end
function M.restore(r,rec)
    r.starter=rec.starter
    r.garagePart=rec.garagePart
    -- Persist actual quantities and subsequent repairs; never re-apply the
    -- original defect. Loose equipment remains the native save system's item.
    for _,k in ipairs({"CarMotorV2","CarRadiatorV2","CarTankGasV2"})do
        local q=rec.items[k]
        if q and q.quantity~=nil then liquid(r,k,q.quantity) end
    end
    for _,k in ipairs(painted)do
        local value=rec.wear and rec.wear[k]
        if value~=nil then rust(owner(r,k),value)end
    end
end
return M
