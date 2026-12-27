-- Extra loot for explicit sandbox worlds. Observe stock spawns only.
-- Never change the stock table, spawn probability, reactor or owner.
local N=require("network")
local M={}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[Jet8-loot] "..s.."\n")end
local function d2(p,q)return (p.X-q.X)^2+(p.Y-q.Y)^2+(p.Z-q.Z)^2 end
local function validPos(p)return p and math.abs(p.X)<1e10 and math.abs(p.Y)<1e10 and math.abs(p.Z)<1e10 end
local transparent={R=0,G=0,B=0,A=0}
local function ground(lib,pc,x,y,z)
    local hit={}
    if not lib:LineTraceSingle(pc,vec(x,y,z+82),vec(x,y,z-180),0,false,{},0,hit,true,transparent,transparent,0)
        or hit.ImpactNormal.Z<.965 or math.abs(hit.ImpactPoint.Z-z)>115 then return end
    local m=hit.Component:get()
    if not v(m) or m:GetCollisionObjectType()~=0 then return end
    return hit.ImpactPoint.Z
end
-- Jet8.glb x1.5 spans [-128,111] x [-47,47] x [0,108] cm. The
-- receiver is the bottom centre. Use conservative clearances on all sides.
local function place(pc,p,jet)
    local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local a,b,h=jet and 132 or 52,jet and 53 or 50,jet and 114 or 84
    local radius=jet and 196 or 133
    local pawn=pc.Pawn:K2_GetActorLocation()
    for _,xy in ipairs({{0,1},{0,-1},{1,0},{-1,0}})do
        local x,y=p.X+xy[1]*radius,p.Y+xy[2]*radius
        local yaw=xy[1]==0 and 0 or 90
        local u,w=yaw==0 and a or b,yaw==0 and b or a
        local z=ground(lib,pc,x,y,p.Z)
        if z and (pawn.X-x)^2+(pawn.Y-y)^2>(a+100)^2 then
            local good,top=true,z
            for _,s in ipairs({{-1,-1},{-1,1},{1,-1},{1,1}}) do
                local f=ground(lib,pc,x+s[1]*(u-7),y+s[2]*(w-7),p.Z)
                if not f or math.abs(f-z)>9 then good=false;break end
                top=math.max(top,f)
            end
            if good then
                local mid=top+12+h*.5
                local blocked=lib:BoxTraceSingle(pc,vec(x,y,mid),vec(x,y,mid+1),vec(u,w,h*.5+5),
                    {Pitch=0,Yaw=0,Roll=0},0,false,{},0,{},true,transparent,transparent,0)
                if blocked==false then
                    return vec(x,y,top+(jet and 13 or 50)),yaw
                end
            end
        end
    end
end
local function append(s,line)
    local f=assert(io.open(s.path,"a+b"))
    local wrote=f:seek("end")==s.size and f:write(line) and f:flush()
    assert(f:close() and wrote,"loot journal changed")
    s.size=s.size+#line
end
local function journal(s)
    local f=assert(io.open(s.path,"a+b"))
    assert(f:seek("set",0))
    local data=assert(f:read("a"));f:close()
    s.size=0
    for row in data:gmatch("([^\n]*)\n")do
        local id,kind,x,y,z=row:match("^point (%x+) ([JP]) (%-?%d+) (%-?%d+) (%-?%d+)$")
        local src,new=row:match("^created (%x+) (%x+)$")
        if id then
            assert(N.id(id) and not s.seen[id],"duplicate loot point")
            local p=vec(tonumber(x),tonumber(y),tonumber(z))
            assert(validPos(p),"bad loot position")
            s.seen[id]=true;s.spots[#s.spots+1]={p=p,kind=kind}
        else
            assert(N.id(src) and s.seen[src] and N.id(new) and not s.seen[new],"invalid loot record")
            s.seen[new]=true
        end
        s.size=s.size+#row+1
    end
    assert(s.size==#data,"truncated loot journal")
end
local function reserve(s,id,p,kind)
    append(s,("point %s %s %.0f %.0f %.0f\n"):format(id,kind,p.X,p.Y,p.Z))
    s.seen[id]=true
    s.spots[#s.spots+1]={p=p,kind=kind}
end
local function allowed(s)
    return not s.failed and s.runtime:canSpawn() and s.runtime:host()==s.session and s.runtime.world==s.world
        and v(s.pc) and s.pc:HasAuthority() and v(s.pc.Pawn)
end
local function free(s,a)
    return v(a) and a:HasAuthority() and same(a:GetWorld(),s.pc:GetWorld())
        and a.IsFromSave==false and not a.FromInventory and not a.isAttached
        and not v(a.ParentCarEquipableV2) and not v(a:GetAttachParentActor())
        and not v(a.LastParentCarEquipable) and not v(a.LastPlayerState) and not v(a.LastInventoryComponent)
        and not v(a.VehicleAttached) and not v(a.AttachActorOn) and not same(s.pc.ItemBaseInHand,a)
end
-- Only record metadata in the stock Blueprint's post-event callback.
-- Placement and actor creation always run later on the regular scheduler.
local active
local hooks={}
local function bind()
    if not RegisterHook then return end
    for _,cls in ipairs({"LootV2Master","BP_LootV2CarPart"})do
        local path="/Game/BP/Items/Movable/Loots/NewLooters/"..cls.."."..cls.."_C:SpawnLootWithSeed"
        if not hooks[path] and v(StaticFindObject(path)) then
            local ok=pcall(RegisterHook,path,function(ctx)
                local s=active
                if not s or s.failed or #s.events>=128 then return end
                pcall(function()
                    local actor=ctx:get()
                    if not allowed(s) or not v(actor) or not actor:HasAuthority() or not same(s.pc:GetWorld(),actor:GetWorld()) then return end
                    local p=actor:K2_GetActorLocation()
                    if validPos(p) then s.events[#s.events+1]={p=vec(p.X,p.Y,p.Z),untilTick=s.tick+6} end
                end)
            end)
            if ok then hooks[path]=true end
        end
    end
end
local function point(s,a)
    local p=a:K2_GetActorLocation()
    if not validPos(p)then return end
    if a["From Level Spawn"]==true then return vec(p.X,p.Y,p.Z) end
    for _,q in ipairs(s.events)do
        if q.untilTick>=s.tick and d2(p,q.p)<=140^2 then return q.p end
    end
end
local function identify(s,a)
    if not v(a) then return end
    local part=a.CarPart
    if (part~=108 and not s.catalog[part]) or v(a.ParentCarEquipableV2) then return end
    local id=N.guid(a.GuidUnique)
    if not id or s.seen[id] or not free(s,a) then return end
    local isJet=a:GetClass():GetFName():ToString()=="BP_FlightReactor_C"
    if isJet then
        if a.CarPart~=108 or not s.jet or type(s.jet.createAt)~="function" then return end
    elseif not s.catalog[part] then return end
    local p=point(s,a)
    if not p then return end
    local kind=isJet and "J" or "P"
    for _,q in ipairs(s.spots)do
        if q.kind==kind and d2(q.p,p)<160^2 then s.seen[id]=true;return end
    end
    return {a=a,id=id,p=p,kind=kind}
end
local function process(s,t)
    if not allowed(s) or s.seen[t.id] or not free(s,t.a) or N.guid(t.a.GuidUnique)~=t.id then return end
    local p=t.a:K2_GetActorLocation()
    if d2(t.p,p)>150^2 then return end
    local jet=t.kind=="J"
    for _,q in ipairs(s.spots)do if q.kind==t.kind and d2(q.p,t.p)<160^2 then return end end
    -- Reserve before any spawning call. An interrupted operation can omit
    -- a bonus item but must never retry a possibly completed creation.
    local hash=tonumber(t.id:sub(1,8),16) ~ tonumber(s.world:sub(-8),16)
    if not jet and hash%100>=s.chance then reserve(s,t.id,t.p,t.kind);return end
    local pos,yaw=place(s.pc,t.p,jet)
    if not pos then
        s.seen[t.id]=true
        log("no clear grounded space near "..t.id)
        return
    end
    reserve(s,t.id,t.p,t.kind)
    local actor,id,err
    if jet then
        pos.Yaw=yaw
        id,actor=s.jet.createAt(pos)
        assert(v(actor) and N.id(id) and N.guid(actor.GuidUnique)==id,"no registered booster")
    else
        local list=s.catalog[t.a.CarPart]
        local choice=list[(hash//100)%#list+1]
        actor,err=s.session:spawnPart(choice.model,choice.key,pos,yaw)
        assert(v(actor),err or "part unavailable")
        id=assert(N.guid(actor.GuidUnique),"missing part id")
    end
    assert(not s.seen[id],"duplicate result")
    append(s,"created "..t.id.." "..id.."\n")
    s.seen[id]=true
    if jet then assert(s.runtime:registerJet(actor),"booster not registered")end
    s.created=s.created+1
    log(t.kind.." near "..t.id.." created "..id)
end
-- Match by part family. Limit the first rollout to compact detachable parts
-- with a conservative, known clearance. Never generate another loot relay.
local keys={"CarRadioV2","CarSteeringWheelV2","CarLightsV3_HL_TS","CarLightsV3_HL_TS1",
    "CarLightsV3_RL_TS_Rev","CarLightsV3_RL_TS_Rev1","CarGearShifterV2","CarHandbrakeV2"}
local function ready(s)
    if not allowed(s)then return end
    journal(s)
    if s.session.lootCatalog then
        for _,model in ipairs({"Matiz_game","Priora_game","LC200_game"})do
            local list=s.session:lootCatalog(model)
            for _,key in ipairs(keys)do
                local item=list and list[key]
                if item and item.part and item.part>=0 and item.part~=108 then
                    local bag=s.catalog[item.part] or {};s.catalog[item.part]=bag
                    bag[#bag+1]={model=model,key=key}
                end
            end
        end
    end
    bind()
    s.ready=true
    log(("ready hooks=%s reactor=%s reserved=%d"):format(tostring(next(hooks)~=nil),
        tostring(s.jet and type(s.jet.createAt)=="function"),#s.spots))
end
function M.onReady(session,runtime,pc,world,jet,root)
    if not N.id(world) or not runtime:canSpawn() or runtime:host()~=session then return end
    if session.worldLoot then return end
    local s={session=session,runtime=runtime,pc=pc,world=world,jet=jet,path=root.."state/loot-"..world..".txt",
        spots={},seen={},events={},pending={},catalog={},tick=0,created=0,chance=20}
    session.worldLoot=s;active=s
    local ok,err=pcall(ready,s)
    if not ok then s.failed=tostring(err);log("disabled "..s.failed) end
end
local function step(s)
    if not allowed(s) or not s.ready then return end
    s.tick=s.tick+1
    if s.tick%120==0 then bind()end
    for i=#s.events,1,-1 do if s.events[i].untilTick<s.tick then table.remove(s.events,i)end end
    if #s.pending>0 then
        process(s,table.remove(s.pending))
        return
    end
    local broad=s.tick%30==1 or (#s.events>0 and s.tick%4==2)
    if not broad and s.tick%10~=2 then return end
    local cls=broad and "CarItemEquipableActor_C" or "BP_FlightReactor_C"
    for _,a in ipairs(FindAllOf(cls) or {})do
        if #s.pending>=32 then break end
        local good,q=pcall(identify,s,a)
        if good and q then s.pending[#s.pending+1]=q
        elseif not good and s.warning~=q then s.warning=q;log("skipped candidate "..tostring(q))end
    end
end
function M.onTick(session,runtime,pc,world,jet,root)
    local s=session.worldLoot
    if not s or not allowed(s) or s.runtime~=runtime or s.world~=world or not same(s.pc,pc)then return end
    local ok,err=pcall(step,s)
    if not ok then s.failed=tostring(err);log("disabled "..s.failed) end
end
return M
