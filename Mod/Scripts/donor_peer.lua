-- Passive client rendering only. Reuse the GLB renderer, not vehicle.fit:
-- the latter changes wheels, collision, service points and physical sockets.
local Store=require("standalone_store")
local Layout=require("standalone_layout")
local Visual=require("standalone_visual")
local Network=require("network_ue")
local M={}
local Classes=require("vehicle_classes")
local W=require("coop_wire")
local I=require("coop_id")
local donors={Matiz_game="LadaCarNew_C",Priora_game="LadaCarNew_C",LC200_game="Roader_C"}
local function valid(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function same(a,b)return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()end
local function log(s)print("[Jet8-donor-peer] "..s.."\n")end
local Marker=require("donor_marker")
local function eligible(pc,a)
    if not valid(pc) or pc:HasAuthority() or not valid(a) or a:HasAuthority()
        or not same(pc:GetWorld(),a:GetWorld()) or not valid(a.VehicleMesh) then return end
    local class=a:GetClass():GetFName():ToString()
    if Classes.vehicle(a)then return class end
    if class=="LadaCarNew_C" or class=="Roader_C" then return class end
end
function M.identify(pc,a,net)
    local class=eligible(pc,a)
    if not class then return end
    local native=Classes.vehicle(a)
    if native then return native,"class-"..tostring(a:GetAddress()),"class"end
    local num=net and net:id(a)
    local remote=num and net.state.C[num]
    if remote then
        local model=W.models[remote[1]]
        if donors[model]~=class then return nil,nil,"network class conflict" end
        return model,"net-"..num,"network"
    end
    local id=Store.guid(a.GuidGarage)
    if id then
        for model,tag in pairs(Store.tags)do
            if id:sub(1,8)==tag then
                if class==donors[model]then return model,id,"guid"end
                return nil,nil,"class conflict"
            end
        end
    end
    local ok,model,count,err=pcall(Marker.read,a)
    if ok and (err or (model and donors[model]~=class))then return nil,nil,"conflicting marker" end
    if ok and model and donors[model]==class then
        -- UE's address identifies the replica only within this connection.
        return model,"local-"..tostring(a:GetAddress()),"anchors"
    end
    for n,donor in pairs(donors)do
        if donor==class and Marker.geometry(a,n)then
            return n,"local-"..tostring(a:GetAddress()),"geometry"
        end
    end
    if not ok then return nil,nil,"marker read failed "..tostring(model)end
    return nil,nil,(err or (id and "ordinary GUID" or "no GUID")).." scene="..tostring(count)
end
local function item(owner,slot,part)
    if not valid(owner) or not valid(slot) or not same(slot:GetOwner(),owner) then return end
    local a=slot.AttachedCarEquipableActor
    if not valid(a) or a:HasAuthority() or not valid(a.RootMeshComponent) or
        not same(a:GetWorld(),owner:GetWorld()) or not same(a:GetAttachParentActor(),owner) then return end
    if valid(a.ParentCarEquipableV2) and not same(a.ParentCarEquipableV2,slot) then return end
    if part and part>0 and a.CarPart and a.CarPart~=part then return end
    return a
end
local function collect(r)
    -- Empty local stand-ins deliberately prevent the renderer from walking
    -- through a stale parent during out-of-order attachment replication.
    local changed=false
    for _,key in ipairs(r.layout.keys)do
        local spec=r.layout.byKey[key]
        local holder=r.base
        if spec.parent then holder=r.sockets[spec.parent].AttachedCarEquipableActor end
        local slot=valid(holder) and holder[spec.child or key]
        local actor=item(holder,slot,spec.part)
        if actor and r.net then
            local num=r.net:id(actor)
            local record=r.net.state.P[num]
            -- An explicit detach may arrive before DBH clears the old socket.
            -- Never put an actor in a new socket until DBH links it there.
            if record and r.number and (record[3]~=r.number or W.slots[record[4]]~=key)then
                actor=nil
            elseif num then r.net:claim(actor) end
        end
        local prev=r.sockets[key]
        if not prev or (actor and not same(prev.AttachedCarEquipableActor,actor))
            or (not actor and prev.AttachedCarEquipableActor) then
            r.sockets[key]={AttachedCarEquipableActor=actor}
            if key=="CarMotorV2" and prev then
                log(r.model.." engine "..(actor and "attached" or "removed"))
            end
            changed=true
        end
    end
    return changed
end
local function conceal(r,m)
    if not valid(m) then return end
    local id=m:GetAddress()
    if not r.concealed[id] then r.concealed[id]={m,m:IsVisible(),m.bHiddenInGame} end
    if m:IsVisible() then m:SetVisibility(false,false) end
    if not m.bHiddenInGame then m:SetHiddenInGame(true,false) end
end
local function shell(r)
    local body=r.parts.Chassis or r.parts.Body
    assert(body and valid(body.mesh),"missing local body")
    local c=r.base
    conceal(r,c.StaticMesh_0)
    conceal(r,c.VehicleMesh)
    if r.parts.Exhaust or r.model=="Matiz_game" then conceal(r,c.SM_Exhaust) end
    if r.model=="LC200_game" then
        for _,key in ipairs({"SM_WiperFL","SM_WiperFR","SM_WiperRear"})do conceal(r,c[key])end
    end
end
function M.unbind(r)
    if not r or not r.donorPeer then return end
    if r.pool then
        for name,p in pairs(r.parts)do
            if p.slot and valid(p.item) and not valid(p.item.ParentCarEquipableV2)then
                local ok,kept=pcall(r.pool.keep,p,name)
                if ok and kept then r.parts[name]=nil end
            end
        end
    end
    if r.cabin then pcall(r.cabin.close);r.cabin=nil end
    r.donorPeer=false
    pcall(Visual.release,r)
    for _,record in pairs(r.concealed)do
        local m=record[1]
        if valid(m) then
            pcall(function()m:SetHiddenInGame(record[3],false);m:SetVisibility(record[2],false)end)
        end
    end
    r.concealed={};r.refresh=nil
end
function M.bind(root,pc,actor,pool,net)
    local model,id=M.identify(pc,actor,net)
    if not model then return nil,"untagged or incompatible donor" end
    local r={net=net,number=net and net:id(actor),pool=pool,base=actor,car=actor,id=id,model=model,client=true,donorPeer=true,concealed={},parts={},sockets={}}
    local ok,err=pcall(function()
        local def=assert(loadfile(root.."Platforms/"..model..".lua","t",{}))()
        local layout=Layout.prepare(root,def)
        r.layout=layout
        r.origin={X=def.origin[1],Y=def.origin[2],Z=def.origin[3]}
        -- Native Roader has one bench item for both rear seats.
        if model=="LC200_game" then
            if valid(actor.CarBanquetteLadaRear) then
                local bench="CarBanquetteLadaRear"
                layout.byKey[bench]={key=bench}
                layout.keys[#layout.keys+1]=bench
                layout.byNode.Seat_Rear_L=bench
                layout.byNode.Seat_Rear_R=bench
            end
            if not valid(actor.CarEquipableV27)then layout.byNode.Plate_R="CarMovableBoot" end
        end
        collect(r)
        Visual.start(root,r)
        shell(r)
        r.cabin=require("peer_cabin").open(root,r)
    end)
    if not ok then M.unbind(r);return nil,tostring(err) end
    return r
end
local function refresh(pc,r)
    -- Full identity checks are performed on each scan. Never walk the
    -- component array for every individual part or every update tick.
    local class=eligible(pc,r.base)
    if not r.donorPeer or not class or (class~=donors[r.model] and Classes.vehicle(r.base)~=r.model)then return false end
    if r.net then
        r.number=r.net:id(r.car)
        local roof=r.car.FlightReactor
        if valid(roof) and valid(roof.AttachedCarEquipableActor) then r.net:id(roof.AttachedCarEquipableActor)end
    end
    if collect(r)then
        if r.withdraw then r.withdraw()end
        r.dirty=true
    end
    r.audit=(r.audit or 0)+1
    if r.audit%4==1 then r.dirty=true end
    return true
end
function M.open(root,ue,vehicles,jet)
    ue=ue or Network
    local peer={cars={},jets={},tick=0}
    local pool=require("peer_parts").new()
    local net,jetfx
    local function style(r)
        if not net or not net.ready then return end
        for name,p in pairs(r.parts)do
            if p.node and valid(p.mesh)and valid(p.item) then
                local id=net:id(p.item)
                local row=net.state.F[id]
                if row then
                    local source=net.state.P[id]
                    local model=source and W.models[source[1]] or r.model
                    require("finish").peer(p,model,name,row)
                end
            end
        end
    end
    function peer:fast()
        if net and valid(net.pc) and not net.pc:HasAuthority() and same(net.world,net.pc:GetWorld())then
            local now=I.clock(net.pc)
            if net:drain(now)then self.due=true end
            if self.due and now>=(self.nextChange or 0)then
                self.due=false;self.nextChange=now+100
                self:update(net.pc,true)
            end
            if jetfx then jetfx:step(now)end
        end
        for _,record in pairs(self.cars)do
            local r=record.rig
            if net then r.telemetry=net.state.D[r.number]end
            local s=record.rig.cabin
            if s then pcall(s.step)end
        end
    end
    local actors={}
    local lastScan
    local function hide(id)
        local a=peer.jets[id]
        if a then pcall(a.release);peer.jets[id]=nil end
    end
    local function remove(k)
        local car=peer.cars[k]
        if car then M.unbind(car.rig);peer.cars[k]=nil end
    end
    function peer:close()
        for id in pairs(self.jets)do hide(id) end
        for k in pairs(self.cars)do remove(k) end
        if jetfx then jetfx:close();jetfx=nil end
        if net then net:close();net=nil end
        self.due=nil;self.nextChange=nil
        pool.close()
        self.tick=0;actors={};self.world=nil;lastScan=nil
    end
    local function scan(pc)
        local seen,ids,scanned,stats={},{},{},{}
        local function consider(a)
            if not valid(a)then return end
            local key=a:GetAddress()
            if scanned[key]then return end
            scanned[key]=true
            local class=a:GetClass():GetFName():ToString()
            if class~="LadaCarNew_C" and class~="Roader_C" and not Classes.vehicle(a)then return end
            local model,id,why=M.identify(pc,a,net)
            local reason=class.." "..(why or "unready")
            stats[reason]=(stats[reason]or 0)+1
            if model then
                if ids[id]~=nil and ids[id]~=key then
                    seen[ids[id]]=nil;ids[id]=false
                else
                    ids[id]=key;seen[key]={base=a,model=model,id=id,source=why}
                end
            end
        end
        local search={"VehicleSystemBase"}
        for _,name in ipairs(Classes.families)do search[#search+1]=name end
        for _,family in ipairs(search)do
            for _,a in ipairs(FindAllOf(family)or{})do
                local ok,err=pcall(consider,a)
                if not ok then stats["read failed "..tostring(err)]=1 end
            end
        end
        local detail={}
        for k,n in pairs(stats)do detail[#detail+1]=k.." x"..n end
        table.sort(detail)
        local line=#detail>0 and table.concat(detail,", ") or "no donor actors yet"
        if line~=lastScan then lastScan=line;log("scan "..line)end
        for key,old in pairs(peer.cars)do
            local match=seen[key]
            if not match or match.model~=old.model or not same(old.base,match.base)then remove(key)
            else old.id=match.id;old.rig.id=match.id end
        end
        for key,m in pairs(seen) do
            if not peer.cars[key] then
                local r,err=M.bind(root,pc,m.base,pool,net)
                if r then
                    m.rig=r;peer.cars[key]=m
                    local n=0
                    for _ in pairs(r.parts)do n=n+1 end
                    peer.error=nil
                    log(m.model.." local visual bound via "..m.source.." parts="..n)
                elseif peer.error~=err then peer.error=err;log(err)end
            end
        end
        actors=ue.jets(pc)
    end
    local function show(id,a)
        if ue.jet(a,false)~=id or not same(peer.world,a:GetWorld()) then hide(id);actors[id]=nil;return end
        local parent=a:GetAttachParentActor()
        local rig=valid(parent) and peer.cars[parent:GetAddress()]
        local car=rig and rig.base
        -- No guessing roof transforms for unmarked or stale chassis.
        if valid(parent) and not car then hide(id);return end
        if car and (not valid(car.FlightReactor) or not same(car.FlightReactor.AttachedCarEquipableActor,a))then
            hide(id);return
        end
        local old=peer.jets[id]
        if old and (not same(a,old.actor) or old.car~=car or old.model~=(rig and rig.model))then hide(id)end
        if not peer.jets[id] then
            local release=ue.showJet(root,a,car,rig and rig.model)
            if release then peer.jets[id]={actor=a,car=car,model=rig and rig.model,release=release} end
        end
    end
    function peer:update(pc,urgent)
        if not valid(pc) or pc:HasAuthority() or not valid(pc:GetWorld()) then self:close();return end
        if self.world and not same(self.world,pc:GetWorld())then self:close()end
        self.world=pc:GetWorld()
        if not net and jet then
            net=require("coop_client").new(root,pc,pool)
            jetfx=require("coop_jet").new(root,net,jet)
        end
        if net then
            local ok,e=pcall(net.discover,net,I.clock(pc))
            if not ok and self.discoveryError~=e then log(tostring(e));self.discoveryError=e end
        end
        if not urgent then
            if self.tick<5 or self.tick%3==0 then scan(pc) end
            self.tick=self.tick+1
        end
        for key,m in pairs(self.cars)do
            local ok,bound=pcall(refresh,pc,m.rig)
            if not ok or not bound then
                if not ok then self.error=tostring(bound);log(self.error)end
                remove(key)
            end
        end
        for _,m in pairs(self.cars)do
            local r=m.rig
            if r.dirty then
                local ok,e=pcall(r.refresh)
                if ok then r.dirty=nil elseif r.issue~=e then log(tostring(e));r.issue=e end
            end
            local healthy,err=pcall(shell,r)
            if not healthy then
                if r.issue~=err then log(tostring(err));r.issue=err end
                remove(m.base:GetAddress())
            else
                if net then r.telemetry=net.state.D[r.number]end
                local painted,why=pcall(style,r)
                if not painted and r.paintError~=why then log(tostring(why));r.paintError=why end
                if r.cabin then
                    local ok,e=pcall(r.cabin.refresh,pc)
                    if not ok and r.issue~=e then log(tostring(e));r.issue=e end
                end
            end
        end
        pool.sweep(self.world)
        local modded={}
        if jetfx then
            -- Release any GUID-only proxy before binding its marked successor.
            for id,prev in pairs(self.jets)do
                if valid(prev.actor)and net.state.J[net:id(prev.actor)]then hide(id)end
            end
            local ok,result=pcall(jetfx.refresh,jetfx,self.cars)
            if ok then modded=result elseif self.jetError~=result then log(tostring(result));self.jetError=result end
        end
        for id,prev in pairs(self.jets)do
            if not actors[id] or not valid(prev.actor)or modded[prev.actor:GetAddress()] then hide(id)end
        end
        for id,a in pairs(actors)do
            if valid(a)and not modded[a:GetAddress()]then
                local ok,err=pcall(show,id,a)
                if not ok then hide(id);actors[id]=nil;self.error=tostring(err);log(self.error) end
            end
        end
    end
    return peer
end
return M
