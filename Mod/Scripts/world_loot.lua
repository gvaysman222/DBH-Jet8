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
local function ground(lib,pc,x,y,z,source)
    local hit={}
    if not lib:LineTraceSingle(pc,vec(x,y,z+82),vec(x,y,z-180),0,false,source and {source} or {},0,hit,true,transparent,transparent,0)
        or not hit.ImpactNormal or not hit.ImpactPoint or hit.ImpactNormal.Z<.965 or math.abs(hit.ImpactPoint.Z-z)>115 then return end
    if (hit.Time and hit.Time<=.0001) or (hit.PenetrationDepth or 0)>.01
        or (hit.bStartPenetrating and (hit.Distance or 0)<.1) then return end
    local m=hit.Component and hit.Component:get()
    if not v(m) then return end
    local kind=m:GetCollisionObjectType()
    local house=(source or kind==1) and m:GetFullName():find("L_SpawnHouse",1,true)
    if kind~=0 and not (kind==1 and house) then return end
    return hit.ImpactPoint.Z,house
end
-- Jet8.glb x1.5 spans [-128,111] x [-47,47] x [0,108] cm. The
-- receiver is the bottom centre. Use conservative clearances on all sides.
-- Centimetres about the slot-centred loose visual. Allow for yaw and fall.
-- Columns: X/Y sweep half width, full height, spacing, release height.
local envelopes={
    [1]={91,91,198,239,103},[2]={91,91,198,239,103},
    [3]={91,91,198,239,103},[4]={91,91,198,239,103},
    [5]={115,115,128,260,68},[10]={90,90,144,221,79},
    [12]={48,48,98,145,57},[22]={79,79,114,201,66},
    [24]={86,86,122,214,69}
}
local function place(pc,p,jet,part)
    local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local a,b,h,radius,lift=table.unpack(jet and {132,53,114,196,13} or envelopes[part] or {52,50,84,133,50})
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
                local blocked=require("garage_spawn").occupied(lib,pc,vec(x,y,mid),0,vec(u,w,h*.5+5))
                if blocked==false then
                    return vec(x,y,top+lift),yaw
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
local function attached(a)
    local link=a.AttachActorOn
    if not v(link)then return false end
    -- AttachActorOn is an owned component even on free loot.
    if not link.GetOwner or not same(link:GetOwner(),a) then return true end
    -- AttachedOn is an AttachActorOnStruct, not a UObject.
    local record=link.AttachedOn
    return link.IsFromAContainer==true or (record~=nil and
        (v(record.Actor_2_62DE748F44B7CBBBDC5471B53B1803CE)
         or v(record.ComponentAttached_5_7C2F01C7441B2324C8960C81A55FBB68)))
end
local function free(s,a)
    return v(a) and a:HasAuthority() and same(a:GetWorld(),s.pc:GetWorld())
        and a.IsFromSave==false and not a.FromInventory and not a.isAttached
        and not v(a.ParentCarEquipableV2) and not v(a:GetAttachParentActor())
        and not v(a.LastParentCarEquipable) and not v(a.LastPlayerState) and not v(a.LastInventoryComponent)
        and not v(a.VehicleAttached) and not attached(a) and not same(s.pc.ItemBaseInHand,a)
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
    if a["From Level Spawn"]==true then return vec(p.X,p.Y,p.Z),"level" end
    for _,q in ipairs(s.events)do
        if q.untilTick>=s.tick and d2(p,q.p)<=140^2 then return q.p,"hook" end
    end
    -- Hooks can be installed after the starter garage has populated. Only
    -- admit a pristine item observed in the initial host snapshot. Never
    -- infer loot from a later drop, attachment, save or nearby dynamic prop.
    if s.bootstrap and a["From Level Spawn"]==false and d2(p,s.pc.Pawn:K2_GetActorLocation())<2200^2 then
        local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        local z,house=ground(lib,s.pc,p.X,p.Y,p.Z,a)
        if z and house and p.Z>=z-3 and p.Z-z<=108 then
            return vec(p.X,p.Y,p.Z),"garage"
        end
    end
end
local function identify(s,a)
    if not v(a) then return end
    local part=a.CarPart
    if part~=108 and not s.catalog[part] then return end
    local id=N.guid(a.GuidUnique)
    if not id or s.seen[id] then return end
    if not free(s,a) then
        if same(a,s.pc.ItemBaseInHand) or v(a:GetAttachParentActor()) or v(a.ParentCarEquipableV2)
            or v(a.LastPlayerState) or v(a.LastInventoryComponent) or v(a.LastParentCarEquipable)
            or a.FromInventory or a.IsFromSave then s.seen[id]=true end
        return
    end
    s.stats.free=s.stats.free+1
    local isJet=a:GetClass():GetFName():ToString()=="BP_FlightReactor_C"
    if isJet then
        if a.CarPart~=108 or not s.jet or type(s.jet.createAt)~="function" then return end
    elseif not s.catalog[part] then return end
    local p,source=point(s,a)
    if not p then s.stats.notag=s.stats.notag+1;return end
    s.stats[source]=s.stats[source]+1
    local kind=isJet and "J" or "P"
    for _,q in ipairs(s.spots)do
        if q.kind==kind and d2(q.p,p)<160^2 then s.seen[id]=true;return end
    end
    return {a=a,id=id,p=p,kind=kind,part=part,source=source}
end
local function process(s,t)
    if not allowed(s) or s.seen[t.id] or not free(s,t.a) or N.guid(t.a.GuidUnique)~=t.id then return end
    if t.a.CarPart~=t.part then return end
    local p=t.a:K2_GetActorLocation()
    if d2(t.p,p)>150^2 then return end
    local jet=t.kind=="J"
    for _,q in ipairs(s.spots)do if q.kind==t.kind and d2(q.p,t.p)<160^2 then return end end
    -- Reserve before any spawning call. An interrupted operation can omit
    -- a bonus item but must never retry a possibly completed creation.
    local hash=tonumber(t.id:sub(1,8),16) ~ tonumber(s.world:sub(-8),16)
    if not jet and hash%100>=s.chance then reserve(s,t.id,t.p,t.kind);return end
    local choice
    if not jet then
        local list=s.catalog[t.part]
        for j=0,#list-1 do
            local q=list[(hash//100+j)%#list+1]
            if v(StaticFindObject(q.class)) then choice=q;break end
        end
        if not choice then
            s.stats.unloaded=s.stats.unloaded+1
            log("no loaded item class part="..t.part)
            return
        end
    end
    local pos,yaw=place(s.pc,t.p,jet,t.part)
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
        actor,err=s.session:spawnPart(choice.model,choice.key,pos,yaw)
        assert(v(actor),err or "part unavailable")
        id=assert(N.guid(actor.GuidUnique),"missing part id")
    end
    assert(not s.seen[id],"duplicate result")
    append(s,"created "..t.id.." "..id.."\n")
    s.seen[id]=true
    if jet then assert(s.runtime:registerJet(actor),"booster not registered")end
    s.created=s.created+1
    log(t.kind.." "..t.source.." "..(choice and choice.model.."/"..choice.key or "Jet8").." near "..t.id.." created "..id)
end
-- Slot and geometry must both be available in this release.
local keys={"CarMotorV2","CarBatteryV2","CarRadiatorV2","CarDoorFL","CarDoorFR","CarDoorRL","CarDoorRR","CarMovableHood",
    "CarRadioV2","CarSteeringWheelV2","CarLightsV3_HL_TS","CarLightsV3_HL_TS1",
    "CarLightsV3_RL_TS_Rev","CarLightsV3_RL_TS_Rev1","CarGearShifterV2","CarHandbrakeV2"}
local function metadata(root,model)
    local def=assert(loadfile(root.."Platforms/"..model..".lua","t",{}))()
    local layout=require("standalone_layout").prepare(root,def)
    local files={model,(model:gsub("_game","_trim"))}
    if model=="LC200_game" then
        files[3],files[4],files[5]="LC200_wheels","LC200LOD","LC200RimLOD"
    elseif model=="Matiz_game" then
        files[3],files[4],files[5]="MatizBody","MatizBay","MatizMotor"
    else files[3]="PrioraBay" end
    local nodes={}
    for _,key in ipairs(files) do
        local spec=assert(loadfile(root.."Cars/"..key..".lua","t",{}))()
        assert(spec.file==key..".glb","bad source "..key)
        local f=assert(io.open(root.."Cars/"..spec.file,"rb"))
        local magic=f:read(4);f:close()
        assert(magic=="glTF","bad geometry "..key)
        for _,n in ipairs(spec.nodes)do nodes[n.name]=n.mesh~=nil and #n.slots>0 end
    end
    return layout,nodes
end
local function ready(s)
    if not allowed(s)then return end
    journal(s)
    if s.session.lootCatalog then
        for _,model in ipairs({"Matiz_game","Priora_game","LC200_game"})do
            local ok,layout,nodes=pcall(metadata,s.root,model)
            local list,err
            if ok then list,err=s.session:lootCatalog(model) end
            if not list then log("catalog "..model.." "..tostring(err or layout)) end
            for _,key in ipairs(list and keys or {})do
                local item=list and list[key]
                local n=layout.byKey[key]
                local zone=n and layout.zones[n.node]
                if item and n and n.part and item.part==n.part and item.class==n.item
                    and item.node==n.node and layout.byNode[n.node]==key and nodes[n.node] and zone and #zone==6
                    and not (model=="Priora_game" and key=="CarBatteryV2") then
                    local bag=s.catalog[item.part] or {};s.catalog[item.part]=bag
                    bag[#bag+1]={model=model,key=key,class=n.item};s.count=s.count+1
                end
            end
        end
    end
    bind()
    s.ready=true
    s.bootstrap=s.session.firstAccess==true and #s.spots==0
    log("catalog="..s.count.." garage-snapshot="..tostring(s.bootstrap))
    log(("ready hooks=%s reactor=%s reserved=%d"):format(tostring(next(hooks)~=nil),
        tostring(s.jet and type(s.jet.createAt)=="function"),#s.spots))
end
function M.onReady(session,runtime,pc,world,jet,root)
    if not N.id(world) or not runtime:canSpawn() or runtime:host()~=session then return end
    if session.worldLoot then return end
    local s={root=root,count=0,stats={free=0,level=0,hook=0,garage=0,notag=0,unloaded=0},session=session,runtime=runtime,pc=pc,world=world,jet=jet,path=root.."state/loot-"..world..".txt",
        spots={},seen={},events={},pending={},catalog={},tick=0,created=0,chance=20}
    session.worldLoot=s;active=s
    local ok,err=pcall(ready,s)
    if not ok then s.failed=tostring(err);log("disabled "..s.failed) end
end
local function step(s)
    if not allowed(s) or not s.ready then return end
    s.tick=s.tick+1
    if s.tick%120==0 then bind()end
    local held=s.pc.ItemBaseInHand
    if v(held) and held.GuidUnique then local id=N.guid(held.GuidUnique);if id then s.seen[id]=true end end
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
    if broad then
        if s.stats.free>0 or s.tick>=121 then s.bootstrap=false end
        if s.tick==1 or s.tick%120==1 then
            local a=s.stats
            log(("scan tick=%d free=%d level=%d hook=%d garage=%d unknown=%d unloaded=%d pending=%d reserved=%d created=%d"):format(
                s.tick,a.free,a.level,a.hook,a.garage,a.notag,a.unloaded,#s.pending,#s.spots,s.created))
        end
    end
end
function M.onTick(session,runtime,pc,world,jet,root)
    local s=session.worldLoot
    if not s or not allowed(s) or s.runtime~=runtime or s.world~=world or not same(s.pc,pc)then return end
    local ok,err=pcall(step,s)
    if not ok then s.failed=tostring(err);log("disabled "..s.failed) end
end
return M


