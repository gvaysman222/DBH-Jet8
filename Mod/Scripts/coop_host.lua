-- Server-only adapter. Let DBH replicate the actors and their physical state.
local W=require("coop_wire")
local I=require("coop_id")
local v,same=I.valid,I.same
local M={}
local function quant(n,scale,limit)
    return math.min(limit,math.max(0,math.floor((tonumber(n)or 0)*scale+.5)))
end
local function linked(o,key)
    if not v(o)then return end
    local s=o[key]
    local a=v(s) and s.AttachedCarEquipableActor
    if v(a) and same(s:GetOwner(),o) and same(a:GetAttachParentActor(),o) and a:HasAuthority()then return a end
end
local function gauges(c,id)
    local motor=linked(c,"CarMotorV2")
    local battery=linked(c,"CarBatteryV2")
    local speed,rpm,running=require("dial_motion").read(c,motor,battery)
    local tank=linked(c,"CarTankGasV2")
    local t=v(tank)and tank.ItemTankComponent
    local fuel=v(t) and t.ActualQuantity/math.max(.01,t.MaxQuantity)or 0
    local wheel=linked(c,"CarSteeringWheelV2")
    local mesh=v(wheel)and wheel.RootMeshComponent
    local yaw=v(mesh)and mesh.RelativeRotation.Yaw or 0
    local l,r=require("blink").read(c)
    local d=linked(c,"CarDashboardV2")
    local flags=(running and 1 or 0)+(c.HandbrakeApplied and 2 or 0)
        +((tonumber(c["Light Beam"])or 0)>0 and 4 or 0)+(l and 8 or 0)+(r and 16 or 0)
        +((v(motor)and motor.IsHeatLimit or v(d)and d["Is Motor Warning On"])and 32 or 0)
    return W.row("D",id,quant((yaw+180)%360,10,3600),quant(speed,10,3000),
        quant(rpm,1,16000),quant(fuel,1000,1000),quant(v(motor)and motor.Heat,1,300),flags)
end
local paths={}
for n,key in ipairs(W.slots)do
    local first,second=key:match("^([^.]+)%.(.+)$")
    paths[n]={first or key,second}
end
local function warn(s,k,e)
    if s.errors[k]~=tostring(e)then
        s.errors[k]=tostring(e)
        print("[J8Sync] "..k.." "..tostring(e).."\n")
    end
end
function M.new(session)
    local seed=StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid()
    local epoch=1+((seed.A&0x7fffffff)%2147483646)
    local s={peers={},records={},errors={},epoch=epoch,nextId=0,refresh=0,scan=0,paint=0}
    local world=session.level
    local originals={}
    local function rememberSource(a,model,slot)
        -- Save GUIDs are local to the server, never used as a peer key.
        local id=require("network").guid(a.GuidUnique)
        if not id then return model,slot end
        local prev=originals[id]
        if prev and (not v(prev.actor)or same(prev.actor,a))then
            prev.actor=a
            return prev.model,prev.slot
        end
        if not prev then originals[id]={actor=a,model=model,slot=slot}end
        return model,slot
    end
    local function remember(a,kind,model,slot)
        if not v(a) or not a:HasAuthority()or not same(a:GetWorld(),world)then return end
        local key=a:GetAddress()
        local q=s.records[key]
        if q and same(a,q.a)then return q end
        if kind=="P"then model,slot=rememberSource(a,model,slot) end
        s.nextId=s.nextId+1
        q={a=a,id=s.nextId,kind=kind,model=model,slot=slot}
        s.records[key]=q
        return q
    end
    -- Seed original appearance before the first guest joins or any player
    -- moves the item. The receiving socket must not redefine its origin.
    function s:register(r)
        if not r or not W.model[r.model]then return end
        if r.loose and W.slot[r.loose]then
            remember(r.base,"P",W.model[r.model],W.slot[r.loose])
            return
        end
        for _,p in pairs(r.parts or {})do
            local slot=W.slot[p.slot]
            if slot and v(p.item)and not same(p.item,r.car)then
                remember(p.item,"P",W.model[r.model],slot)
            end
        end
    end
    local function publish(q,now)
        if not q or v(q.marker)or s.budget<=0 or (q.retry and now<q.retry)then return end
        s.budget=s.budget-1
        local ok,m=pcall(I.publish,q.a,epoch,q)
        if ok and m then
            q.marker=m;q.last=nil;q.lastColor=nil;q.check=0;q.retry=nil
        else
            q.retry=now+W.heartbeat
            warn(s,"marker",m or "waiting for root component")
        end
    end
    local function viewers(now)
        if now<s.refresh then return end
        s.refresh=now+500
        local current={}
        for _,pc in ipairs(FindAllOf("PlayerController")or{})do
            if v(pc) and pc:HasAuthority() and not pc:IsLocalPlayerController() and same(pc:GetWorld(),world)then
                local k=pc:GetAddress()
                local old=s.peers[k]
                current[k]=(old and same(old.pc,pc))and old or {pc=pc}
            end
        end
        if not next(s.peers)and next(current)then s.scan=0 end
        s.peers=current
    end
    local function readCar(r,scan)
        local c=r.car
        local q=remember(c,"C",W.model[r.model])
        if not q then return end
        q.live=true;q.position=c:K2_GetActorLocation()
        q.finish=r.finishGroups and r.finishGroups[c:GetAddress()]
        if not scan then return end
        local nodes={}
        for n,path in ipairs(paths)do
            local parent=path[2] and nodes[path[1]] or c
            if not path[2] or nodes[path[1]]then
                local a=linked(parent,path[2] or path[1])
                if a then
                    nodes[W.slots[n]]=a
                    local p=remember(a,"P",q.model,n)
                    if p then
                        p.owner=q;p.current=n
                        p.finish=p.finish or (r.finishGroups and r.finishGroups[a:GetAddress()])
                    end
                end
            end
        end
    end
    local function finish(q)
        local a=q.finish
        if a and a.tint and (a.tint~=q.lastTint or a.r~=q.lastWear or a.p~=q.lastPolish)then
            q.lastTint,q.lastWear,q.lastPolish=a.tint,a.r,a.p
            local c=a.tint
            q.color=W.row("F",q.id,quant(c.R,1024,4095),quant(c.G,1024,4095),quant(c.B,1024,4095),
                quant(a.r,255,255),quant(a.p,255,255))
        end
    end
    local function transmit(q,now,close)
        publish(q,now)
        if not v(q.marker)then return end
        local heartbeat=now>=(q.check or 0)
        local data=q.row
        if q.kind=="C" then
            data=nil
            if close then data=gauges(q.a,q.id)end
        end
        local changed=false
        if data and (heartbeat or not W.equal(data,q.last))then
            changed=not W.equal(data,q.last)
            q.pulse=not q.pulse
            q.marker:SetRelativeScale3D(W.encode(data,q.pulse,now))
            q.last=data
        end
        if q.color and (heartbeat or not W.equal(q.color,q.lastColor))then
            changed=changed or not W.equal(q.color,q.lastColor)
            q.tintPulse=not q.tintPulse
            q.marker:K2_SetRelativeLocation(W.encode(q.color,q.tintPulse,now),false,{},true)
            q.lastColor=q.color
        end
        if heartbeat then q.check=now+W.heartbeat end
        if changed then
            if q.kind~="C" or heartbeat then q.a:FlushNetDormancy()end
            q.a:ForceNetUpdate()
        end
    end
    function s:step(now,jet)
        if session.closed or not v(session.pc)or not session.pc:HasAuthority()or not same(session.pc:GetWorld(),world)then return end
        viewers(now)
        if not next(self.peers)then
            if now>=self.scan then
                for k,q in pairs(self.records)do if not v(q.a)then self.records[k]=nil end end
                self.scan=now+500
            end
            return
        end
        self.budget=8
        local scan=now>=self.scan
        if scan then self.scan=now+145 end
        for k,q in pairs(self.records)do
            if not v(q.a)or not same(q.a:GetWorld(),world)then self.records[k]=nil
            elseif q.kind=="C" or q.kind=="J" then q.live=false
            elseif scan then q.owner=nil;q.current=0 end
        end
        if jet and jet.each then
            jet.each(function(actor,phase,start)
                local q=remember(actor,"J")
                if q then
                    q.live=true;q.position=actor:K2_GetActorLocation()
                    q.phase=phase;q.start=start
                end
            end)
        end
        for _,r in pairs(session.rigs)do
            if v(r.car) and W.model[r.model]then
                local ok,e=pcall(readCar,r,scan)
                if not ok then warn(self,"car",e)end
            end
        end
        for _,r in pairs(session.loot or {})do
            if W.model[r.model]and W.slot[r.loose]then remember(r.base,"P",W.model[r.model],W.slot[r.loose])end
        end
        for _,q in pairs(self.records)do
            if q.kind=="P" then
                q.position=q.owner and q.owner.position or q.a:K2_GetActorLocation()
                q.live=true
            end
            if q.kind=="J" and q.live then
                local a=q.a:GetAttachParentActor()
                local c=v(a) and self.records[a:GetAddress()]
                local parent=c and c.kind=="C" and c.id or 0
                if q.lastParent~=parent or q.lastPhase~=q.phase or q.lastStart~=q.start then
                    q.row=W.row("J",q.id,parent,q.phase,q.start)
                    q.lastParent,q.lastPhase,q.lastStart=parent,q.phase,q.start
                end
            elseif q.kind=="P"then
                local parent=q.owner and q.owner.id or 0
                local slot=q.current or 0
                if q.lastParent~=parent or q.lastSlot~=slot then
                    q.row=W.row("P",q.id,q.model,q.slot,parent,slot)
                    q.lastParent,q.lastSlot=parent,slot
                end
            elseif q.kind=="C" then
                q.row=q.row or W.row("C",q.id,q.model)
                q.dial=nil
            end
            if now>=self.paint then finish(q)end
        end
        if now>=self.paint then self.paint=now+250 end
        local eyes={}
        for _,peer in pairs(self.peers)do
            local pc=peer.pc
            if v(pc) and same(pc:GetWorld(),world)then eyes[#eyes+1]=I.position(pc)end
        end
        -- One write regardless of viewer count. UE handles per-connection
        -- relevancy, retries, late join and ownership of the native object.
        local function send(q)
            if q.live then
                local near,close=false,false
                for _,eye in ipairs(eyes)do
                    if I.near(eye,q.position,80000)then near=true end
                    if I.near(eye,q.position,6000)then close=true;break end
                end
                if near then
                    local ok,e=pcall(transmit,q,now,close)
                    if not ok then warn(self,"publish",e)end
                end
            end
        end
        -- A burst of parts on a newly visible car must not delay an ignition.
        for _,q in pairs(self.records)do if q.kind~="P"then send(q)end end
        for _,q in pairs(self.records)do if q.kind=="P"then send(q)end end
    end
    function s:close()
        for _,q in pairs(self.records)do
            if v(q.marker)then pcall(function()q.marker:K2_DestroyComponent(q.marker)end)end
        end
        self.records={};self.peers={}
    end
    for _,r in pairs(session.rigs)do s:register(r)end
    return s
end
return M
