-- Passive client rendering only. Reuse the GLB renderer, not vehicle.fit:
-- the latter changes wheels, collision, service points and physical sockets.
local Store=require("standalone_store")
local Layout=require("standalone_layout")
local Visual=require("standalone_visual")
local Network=require("network_ue")
local M={}
local donors={Matiz_game="LadaCarNew_C",Priora_game="LadaCarNew_C",LC200_game="Roader_C"}
local function valid(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function same(a,b)return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()end
local function log(s)print("[Jet8-donor-peer] "..s.."\n")end
local Marker=require("donor_marker")
local function eligible(pc,a)
    if not valid(pc) or pc:HasAuthority() or not valid(a) or a:HasAuthority()
        or not same(pc:GetWorld(),a:GetWorld()) or not valid(a.VehicleMesh) then return end
    local class=a:GetClass():GetFName():ToString()
    if class=="LadaCarNew_C" or class=="Roader_C" then return class end
end
function M.identify(pc,a)
    local class=eligible(pc,a)
    if not class then return end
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
        local prev=r.sockets[key]
        if not prev or (actor and not same(prev.AttachedCarEquipableActor,actor))
            or (not actor and prev.AttachedCarEquipableActor) then
            r.sockets[key]={AttachedCarEquipableActor=actor}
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
function M.bind(root,pc,actor)
    local model,id=M.identify(pc,actor)
    if not model then return nil,"untagged or incompatible donor" end
    local r={base=actor,car=actor,id=id,model=model,client=true,donorPeer=true,concealed={},parts={},sockets={}}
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
    end)
    if not ok then M.unbind(r);return nil,tostring(err) end
    return r
end
local function refresh(pc,r)
    -- Full identity checks are performed on each scan. Never walk the
    -- component array for every individual part or every update tick.
    if not r.donorPeer or eligible(pc,r.base)~=donors[r.model] then return false end
    if collect(r) then r.refresh() end
    shell(r)
    return true
end
function M.open(root,ue)
    ue=ue or Network
    local peer={cars={},jets={},tick=0}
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
            if class~="LadaCarNew_C" and class~="Roader_C"then return end
            local model,id,why=M.identify(pc,a)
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
        for _,family in ipairs({"Roader_C","LadaCarNew_C","VehicleSystemBase"})do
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
            if not match or match.id~=old.id or not same(old.base,match.base)then remove(key) end
        end
        for key,m in pairs(seen) do
            if not peer.cars[key] then
                local r,err=M.bind(root,pc,m.base)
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
        for id in pairs(peer.jets)do if not actors[id]then hide(id)end end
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
    function peer:update(pc)
        if not valid(pc) or pc:HasAuthority() or not valid(pc:GetWorld()) then self:close();return end
        if self.world and not same(self.world,pc:GetWorld())then self:close()end
        self.world=pc:GetWorld()
        if self.tick<5 or self.tick%3==0 then scan(pc) end
        self.tick=self.tick+1
        for key,m in pairs(self.cars)do
            local ok,bound=pcall(refresh,pc,m.rig)
            if not ok or not bound then
                if not ok then self.error=tostring(bound);log(self.error)end
                remove(key)
            end
        end
        for id,a in pairs(actors)do
            local ok,err=pcall(show,id,a)
            if not ok then hide(id);actors[id]=nil;self.error=tostring(err);log(self.error) end
        end
    end
    return peer
end
return M
