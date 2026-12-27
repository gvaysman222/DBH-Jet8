-- One deterministic decision per natural DBH vehicle point. The applicant is
-- the actual stock actor: no spawn, part installation or actor removal here.
local Store=require("standalone_store")
local M={}
local family={LadaCarNew_C={"Matiz_game","Priora_game"},Roader_C={"LC200_game"}}
local function v(a)return (type(a)=="table" or type(a)=="userdata") and a:IsValid() end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function pos(x,y,z)return {X=x,Y=y,Z=z}end
local function finite(p)
    return p and math.abs(p.X)<1e10 and math.abs(p.Y)<1e10 and math.abs(p.Z)<1e10
end
local function distance(a,b)return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2 end
local function log(msg)print("[Jet8-find] "..msg.."\n")end
local function allowed(s)
    return s.ready and not s.failed and not s.closed and (s.role=="host" or s.role=="solo")
        and v(s.pc) and s.pc:HasAuthority() and v(s.pc.Pawn) and same(s.pc:GetWorld(),s.level)
        and Store.id(s.world) and type(s.convertFind)=="function"
end
local function tagged(s,id)
    if s.registry[id] or s.rigs[id] then return true end
    for _,tag in pairs(Store.tags)do if id:sub(1,8)==tag then return true end end
end
local function sample(world,key,p)
    -- Stable over actor reload and changed GuidGarage. A new GUID must
    -- never re-roll an existing location. Signed 32-bit arithmetic.
    local seed=("%s %s %.0f %.0f %.0f"):format(world,key,p.X/100,p.Y/100,p.Z/100)
    local n=2166136261
    for i=1,#seed do n=((n~seed:byte(i))*16777619)&0xffffffff end
    local bag=family[key]
    if n%100<15 then return bag[(n//100)%#bag+1] end
    return "-"
end
local function read(s,a)
    a.path=s.root.."state/body-find-"..s.world..".txt"
    local f=assert(io.open(a.path,"a+b"))
    assert(f:seek("set",0))
    local data=assert(f:read("a"));f:close()
    for line in data:gmatch("([^\n]*)\n")do
        local id,x,y,z,model=line:match("^(%x+) (%-?%d+) (%-?%d+) (%-?%d+) ([%w_%-]+)$")
        assert(Store.id(id) and not a.used[id] and (model=="-" or Store.models[model]),"bad decision record")
        local p=pos(tonumber(x),tonumber(y),tonumber(z))
        assert(finite(p),"bad point")
        a.used[id]=true;a.points[#a.points+1]=p
        a.size=a.size+#line+1
    end
    assert(a.size==#data,"incomplete decision record")
end
local function nearby(a,p)
    for _,point in ipairs(a.points)do if distance(point,p)<160^2 then return true end end
end
local function reserve(a,id,p,model)
    local line=("%s %.0f %.0f %.0f %s\n"):format(id,p.X,p.Y,p.Z,model)
    local f=assert(io.open(a.path,"a+b"))
    local ok=f:seek("end")==a.size and f:write(line) and f:flush()
    assert(f:close()and ok,"decision journal changed")
    a.size=a.size+#line;a.used[id]=true;a.points[#a.points+1]=p
end
local function fresh(s,c)
    return c.FromSaveVar==false and c["From Level Spawn"]==true and c:HasAuthority()
        and not c:IsActorBeingDestroyed() and not c:IsPlayerControlled() and not same(s.pc.Pawn,c)
        and not v(c.Driver) and not v(c.Controller) and not v(c.LastPlayerState)
        and not v(c:GetAttachParentActor()) and not c.IsTow and not c.IsHitch
        and not v(c.LastAttachedTo) and not v(c.LastTrailer) and not c.InPontElevateur
        and not c.bHidden and not s.jobs[c:GetAddress()] and not s.blocked[c:GetAddress()]
end
local function stockParts(s,c)
    -- An empty list is valid for a bare find. Reject attached cargo, players,
    -- previously handled items or an inconsistent native slot graph.
    local result={}
    c:GetAttachedActors(result,true,true)
    local list=result.OutActors or result
    local array={c}
    local function collect(o)
        assert(v(o) and o:HasAuthority() and same(o:GetWorld(),s.level))
        assert(o.IsFromSave==false and not o.FromInventory and not v(o.LastInventoryComponent) and not v(o.LastPlayerState))
        assert(not v(o.PlayerController) and not v(o.PlayerOnSeat) and o.CarPart~=108)
        assert(not same(s.pc.ItemBaseInHand,o) and not o:IsActorBeingDestroyed())
        local slot=o.ParentCarEquipableV2
        assert(v(slot) and same(slot.AttachedCarEquipableActor,o) and slot.CarPart==o.CarPart)
        assert(not v(o.LastParentCarEquipable) or same(o.LastParentCarEquipable,slot))
        assert(same(o:GetAttachParentActor(),slot:GetOwner()))
        assert(#array<160)
        array[#array+1]=o
    end
    if type(list)=="table" and not list.ForEach then
        for _,o in ipairs(list)do
            if type(o)=="userdata" and tostring(o):find("RemoteUnrealParam",1,true)then o=o:get()end
            collect(o)
        end
    else list:ForEach(function(_,q)collect(q:get())end) end
    return array
end
local function outside(s,p,excluded)
    local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local hit={}
    local t={R=0,G=0,B=0,A=0}
    if not lib:LineTraceSingle(s.pc,pos(p.X,p.Y,p.Z+85),pos(p.X,p.Y,p.Z-175),0,false,excluded,0,hit,false,t,t,0)then return false end
    local floor=hit.Component and hit.Component:get()
    if not v(floor) or floor:GetCollisionObjectType()~=0 or floor:GetFullName():find("L_SpawnHouse",1,true)
        or (hit.Time and hit.Time<=.0001) or (hit.PenetrationDepth or 0)>.01 then return false end
    local h={}
    if lib:LineTraceSingle(s.pc,pos(p.X,p.Y,p.Z+55),pos(p.X,p.Y,p.Z+685),0,false,excluded,0,h,false,t,t,0) then
        local roof=h.Component and h.Component:get()
        if not v(roof) or roof:GetFullName():find("L_SpawnHouse",1,true)then return false end
    end
    return true
end
local function candidate(s,a,c)
    if not v(c) or not same(c:GetWorld(),s.level) then return end
    local id=Store.guid(c.GuidGarage)
    if not id or a.used[id] or tagged(s,id) then return end
    local cls=c:GetClass()
    local key=cls:GetFName():ToString()
    if not family[key] then return end
    local stem=key:sub(1,-3)
    if not cls:GetFullName():find(" /Game/BP/CarsV2/"..stem.."."..key,1,true) then return end
    if not fresh(s,c) or c:GetFullName():find("L_SpawnHouse",1,true) then a.used[id]=true;return end
    local p=c:K2_GetActorLocation()
    if not finite(p) then return end
    local initial=c.InitialTransform and c.InitialTransform.Translation
    if finite(initial) and (initial.X~=0 or initial.Y~=0) and
        (initial.X-p.X)^2+(initial.Y-p.Y)^2>95^2 then a.used[id]=true;return end
    if distance(s.pc.Pawn:K2_GetActorLocation(),p)<950^2 then a.used[id]=true;return end
    if nearby(a,p) then a.used[id]=true;return end
    local vel=c:GetVelocity()
    if not v(c.VehicleMesh) or not finite(vel) or vel.X^2+vel.Y^2+vel.Z^2>25^2 then return end
    return {car=c,id=id,key=key,at=pos(p.X,p.Y,p.Z)}
end
local function decide(s,a,q)
    local ok,nextItem=pcall(candidate,s,a,q.car)
    if not ok or not nextItem or nextItem.id~=q.id or nextItem.key~=q.key
        or distance(q.at,nextItem.at)>8^2 then return end
    local clean,parts=pcall(stockParts,s,q.car)
    if not clean or not outside(s,nextItem.at,parts) then a.used[q.id]=true;return end
    if not allowed(s) or not fresh(s,q.car) or tagged(s,q.id) then return end
    local model=sample(s.world,q.key,q.at)
    -- At most once, even if conversion fails, the GUID changes or Lua exits.
    reserve(a,q.id,q.at,model)
    if model=="-" then a.skips=a.skips+1;return end
    local accepted,why=s:convertFind(q.car,model)
    if accepted then
        a.accepted=a.accepted+1;log("queued "..q.key.." -> "..model.." fitted="..(#parts-1))
    else log("declined "..tostring(why))end
end
local function step(s,a)
    if not a.path then read(s,a) end
    a.tick=a.tick+1
    if next(s.jobs) then return end
    if #a.queue>0 then decide(s,a,table.remove(a.queue));return end
    if a.tick%12~=1 then return end
    local total,level=0,0
    for _,c in ipairs(FindAllOf("VehicleSystemBase")or{})do
        if #a.queue>=32 then break end
        total=total+1
        if v(c) and c["From Level Spawn"]==true then level=level+1 end
        local ok,q=pcall(candidate,s,a,c)
        if ok and q then a.queue[#a.queue+1]=q
        elseif not ok and a.error~=q then a.error=tostring(q);log("skipped "..a.error) end
    end
    if a.tick%120==1 or #a.queue>0 then
        log(("stock=%d level=%d candidates=%d decisions=%d queued=%d"):format(total,level,#a.queue,#a.points,a.accepted))
    end
end
function M.update(s)
    if not allowed(s) then return end
    local a=s.bodyLoot
    if not a then a={used={},points={},queue={},tick=0,size=0,accepted=0,skips=0};s.bodyLoot=a end
    if a.failed then return end
    local ok,e=pcall(step,s,a)
    if not ok then a.failed=tostring(e);log("disabled "..a.failed)end
end
return M
