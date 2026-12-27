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
    if not v(m) or m:GetCollisionObjectType()~=0 or h.ImpactNormal.Z<.975 then return end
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
        for _,dy in ipairs({138,-138,185,-185,245,-245})do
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
local function context(root,s,pc)
    assert(s and s.root==root and same(s.pc,pc) and s.firstAccess and not s.starterUsed and s.newWorld~=false,
        "not the first session of this world")
    assert(s.ready and not s.failed and not s.closed and not next(s.records) and not next(s.rigs),"existing garage")
    local lib,_,pawn=G.admit(s)
    local p=pos(pawn)
    local anchor
    for _,a in ipairs(FindAllOf("LadaCarNew_C") or {})do
        if v(a) and same(pc:GetWorld(),a:GetWorld()) and a:HasAuthority() and dist(pos(a),p)<2300^2 then
            assert(a.FromSaveVar~=true and not a:IsPlayerControlled(),"loaded or occupied Dada")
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
            if s.newWorld==true or (a.FromSaveVar==false and fresh>=2)then
                assert(not anchor,"multiple Dadas nearby")
                anchor=a
            end
        end
    end
    assert(anchor,"fresh Dada not identified")
    local housed,battery=station(lib,pc,anchor)
    assert(housed or s.newWorld==true,"starting garage not identified")
    return lib,pawn,anchor,battery
end
function M.isNew(root,s,pc)
    local ok,msg=pcall(context,root,s,pc)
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
    assert(dist(pos(battery),target)<35^2,"unexpected battery position")
    r.garagePart={key="CarBatteryV2",id=assert(Store.guid(battery.GuidUnique)),pos=pos(battery)}
    r.garageActor=battery
end
local function start(root,s,pc,model,defect)
    assert(Store.models[model] and valid[defect],"invalid starter selection")
    local lib,pawn,anchor,drop=context(root,s,pc)
    local where,yaw=G.location(lib,pc,pawn,s,model,anchor)
    if defect=="random"then
        local count=drop and dist(drop,where)>342^2 and 4 or 3
        defect=types[tonumber(s.world:sub(-8),16)%count+1]
    end
    if defect=="loose"then assert(drop and dist(drop,where)>342^2,"no clear garage floor for part")end
    local rig,err=s:spawn(model,where,yaw,function(r)
        r.starter=defect
        fill(r,defect)
        if defect=="loose"then split(r,drop)end
    end)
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
