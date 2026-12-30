local W=require("coop_wire")
local I=require("coop_id")
local L=require("standalone_layout")
local V=require("standalone_visual")
local v,same=I.valid,I.same
local M={}
local listening,active
local function listen(c)
    active=c
    if listening or type(NotifyOnNewObject)~="function" then return end
    local path="/Game/BP/CarsV2/System/Actors/Master/CarItemEquipableActor.CarItemEquipableActor_C"
    listening=pcall(NotifyOnNewObject,path,function(item)
        -- The marker can arrive after the actor. Resolve it on the existing
        -- game-thread tick and leave the full discovery pass as a fallback.
        local client=active
        if client and #client.pending<48 then
            client.pending[#client.pending+1]={a=item,untilMs=client.now+2200}
        end
    end)
end
-- DBH owns each actor. Only the host creates replicated state markers.
local function vectorChanged(t,key,value)
    if not value then return false end
    local old=t[key]
    if old and old.X==value.X and old.Y==value.Y and old.Z==value.Z then return false end
    t[key]={X=value.X,Y=value.Y,Z=value.Z}
    return true
end
function M.new(root,pc,pool)
    local c={state={C={},P={},D={},J={},F={}},pc=pc,world=pc:GetWorld(),pool=pool,
        byActor={},byId={},loose={},nextScan=0,layouts={},revision=0,now=I.clock(pc)}
    c.pending={}
    listen(c)
    local function ingest(t,row)
        if not row then return end
        local bucket=c.state[row.kind]
        if W.equal(bucket[t.id],row)then return end
        c.revision=c.revision+1
        row.seq=c.revision
        bucket[t.id]=row
        if row.kind~="D"then c.changed=true end
    end
    local function sample(t)
        if vectorChanged(t,"scale",t.marker.RelativeScale3D) then
            local kind=t.meta.kind=="C"and "D"or t.meta.kind
            ingest(t,W.decode(t.meta,kind,t.scale,c.now))
        end
        if t.meta.kind~="J" and vectorChanged(t,"pos",t.marker.RelativeLocation)then
            ingest(t,W.decode(t.meta,"F",t.pos,c.now))
        end
    end
    local function forget(t)
        c.byActor[t.key]=nil
        if c.byId[t.id]==t then
            c.byId[t.id]=nil
            for _,bucket in pairs(c.state)do bucket[t.id]=nil end
            c.changed=true
        end
    end
    function c:drain(now)
        self.now=now
        if now>=(self.nextSample or 0)then
            self.nextSample=now+65
            for i=#self.pending,1,-1 do
                local entry=self.pending[i]
                local a=entry.a
                local expired=now>entry.untilMs or not v(a)
                if not expired then
                    local cls=a:GetClass()
                    if v(cls)then
                        expired=cls:GetFName():ToString()~="CarItemEquipableActor_C" or self:id(a)~=nil
                    end
                end
                if expired then table.remove(self.pending,i)end
            end
            for _,t in pairs(self.byActor)do
                if not v(t.a)or not v(t.marker) or not same(t.marker:GetOwner(),t.a) then forget(t)
                elseif t.meta.kind~="P" or now>=(t.nextRead or 0) then
                    t.nextRead=now+145
                    sample(t)
                end
            end
        end
        local changed=self.changed
        self.changed=nil
        return changed
    end
    function c:id(a)
        if not v(a)or a:HasAuthority()or not same(a:GetWorld(),self.world) then return end
        local key=a:GetAddress()
        local old=self.byActor[key]
        if old and same(old.a,a)and v(old.marker)and same(old.marker:GetOwner(),a)then return old.id end
        if old then forget(old)end
        local id,m,meta=I.marker(a,self.epoch)
        if not id then return end
        local prior=self.byId[id]
        if prior and v(prior.a) and not same(prior.a,a) and v(prior.marker)then return end
        if prior then forget(prior)end
        local item={a=a,id=id,marker=m,key=key,meta=meta,nextRead=self.now+145}
        self.byActor[key]=item;self.byId[id]=item
        if not self.ready then
            self.epoch=meta.epoch;self.ready=true
            print("[J8Sync] replicated state available\n")
        end
        if meta.kind=="C" then ingest(item,W.row("C",id,meta.model))end
        sample(item)
        return id
    end
    function c:actor(id)
        local rec=self.byId[id]
        if rec and self:id(rec.a)==id then return rec.a end
    end
    function c:layout(model)
        local def=self.layouts[model]
        if def then return def end
        def=L.prepare(root,assert(loadfile(root.."Platforms/"..model..".lua","t",{}))())
        if model=="LC200_game"then
            def.byKey.CarBanquetteLadaRear={key="CarBanquetteLadaRear",node="Seat_Rear_L"}
            def.byNode.Seat_Rear_L="CarBanquetteLadaRear";def.byNode.Seat_Rear_R="CarBanquetteLadaRear"
        end
        self.layouts[model]=def
        return def
    end
    function c:origin(a)
        local p=self.state.P[self:id(a)]
        if p then return W.models[p[1]],W.slots[p[2]] end
    end
    function c:claim(a)
        local id=self:id(a)
        local r=self.loose[id]
        if r then
            for name,p in pairs(r.parts)do
                if pool.keep(p,name)then r.parts[name]=nil end
            end
            V.release(r);self.loose[id]=nil
        end
    end
    local function loose(id,row,a)
        if not v(a.RootMeshComponent)or pool.owns(a)or v(a.ParentCarEquipableV2)then return end
        local model,key=W.models[row[1]],W.slots[row[2]]
        local layout=c:layout(model)
        local spec=layout.byKey[key]
        if not spec or spec.part and spec.part>0 and spec.part~=a.CarPart then return end
        local found=false
        for _,slot in pairs(layout.byNode)do if slot==key then found=true;break end end
        if not found or key=="CarStarterV2"then return end
        local r={base=a,model=model,client=true,parts={},layout=layout,loose=key,origin={X=0,Y=0,Z=0}}
        local ok,e=pcall(V.start,root,r)
        if not ok then V.release(r);error(e)end
        c.loose[id]=r
    end
    function c:discover(now)
        if now<self.nextScan then return end
        self.nextScan=now+W.heartbeat
        -- Deferred pickup discovery for a guest who joined after detachment.
        local p=I.position(self.pc)
        if p then
            for _,item in ipairs(FindAllOf("CarItemEquipableActor_C")or{})do
                if v(item)and not self.byActor[item:GetAddress()] and not item:HasAuthority()
                    and same(item:GetWorld(),self.world) and I.near(p,item:K2_GetActorLocation(),80000)then
                    -- A guest may receive the generic Jet8 actor before CarPart 108.
                    if not v(item.ParentCarEquipableV2) or item.CarPart==108 or
                        item:GetClass():GetFName():ToString()=="CarItemEquipableActor_C" then self:id(item)end
                end
            end
        end
        for id,r in pairs(self.loose)do
            if not same(self:actor(id),r.base)then
                V.release(r);self.loose[id]=nil
            elseif self.state.F[id]then
                for name,p in pairs(r.parts)do
                    require("finish").peer(p,r.model,name,self.state.F[id])
                end
            end
        end
        for id,r in pairs(self.state.P)do
            if r[3]==0 and not self.loose[id]then
                local a=self:actor(id)
                if a then loose(id,r,a)end
            end
        end
    end
    function c:close()
        if active==self then active=nil end
        self.pending={}
        for _,r in pairs(self.loose)do V.release(r)end
        self.byActor={};self.byId={};self.loose={}
    end
    return c
end
return M
