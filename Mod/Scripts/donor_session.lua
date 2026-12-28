-- DBH owns the vehicle actors, native parts, interactions, physics and save.
-- Only newly ordered or positively identified vehicles get the development kit.
local S={}
local Classes=require("vehicle_classes")
local Session={}
Session.__index=Session
local D=require("donor_build")
local F=require("donor_rig")
local Store=require("standalone_store")
local Loot=require("standalone_loot")
local Starter=require("starter_car")
local current
local function log(s)print("[Jet8-donor] "..s.."\n")end
local function v(o)return (type(o)=="table"or type(o)=="userdata")and o:IsValid()end
local function same(a,b)return v(a)and v(b)and a:GetAddress()==b:GetAddress()end
local function family(c)return c:GetClass():GetFName():ToString()end
local function guess(c,registry)
    local id=Store.guid(c.GuidGarage)
    if not id then return end
    local native=Classes.vehicle(c)
    if native then return native,id end
    local model=registry[id]
    if not model then
        for n,t in pairs(Store.tags)do if id:sub(1,8)==t then model=n end end
    end
    if model and F.models[model] and family(c)==F.models[model][1] then return model,id end
end
local function auth(s)
    return s.ready and not s.closed and v(s.pc)and s.pc:HasAuthority()and same(s.pc:GetWorld(),s.level)
end
local function bind(s,q)
    local c=q.car
    if not v(c) or not same(c:GetWorld(),s.level)then error("vehicle removed")end
    local id=assert(Store.guid(c.GuidGarage))
    if q.restore then
        assert(guess(c,s.registry)==q.model,"changed vehicle identity")
    elseif not q.created then id=assert(D.mark(c,q.model))end
    assert(not s.rigs[id],"duplicate vehicle identifier")
    local rig=F.convert(s.root,c,q.model,s.role=="host")
    rig.id=id
    if q.starter then
        local ok,defect=pcall(Starter.donorConfigure,s,c,q.model,q.drop)
        if not ok then log("starter state "..tostring(defect))else log("condition "..defect)end
    end
    if q.old then
        local ok,e=pcall(Starter.retire,q.old)
        if not ok then
            pcall(rig.remove)
            error(e)
        end
    end
    s.rigs[id]=rig
    if s.sync then pcall(s.sync.register,s.sync,rig);s.sync.scan=0 end
    if not q.restore then
        s.registry[id]=q.model
        local file=io.open(s.path,"a")
        if file then file:write(id.." "..q.model.."\n");file:close()end
    end
    D.reveal(c)
    if s.role=="host" and not Classes.vehicle(c) then
        local ok,res=pcall(require("donor_marker").publish,c,q.model)
        log("marker "..q.model.." "..(ok and tostring(res)or "error "..tostring(res)))
    end
    log(q.model.." visible "..family(c).." "..id)
end
local function rollback(q)
    if q.created then pcall(D.cancel,q.car)
    else
        if v(q.car) and q.original then q.car.GuidGarage=Store.struct(q.original) end
        pcall(D.reveal,q.car)
    end
    if q.old then
        for _,o in ipairs(q.old.tree)do
            if v(o)and q.old.enabled[o:GetAddress()]then pcall(function()o:SetActorEnableCollision(true)end)end
        end
        pcall(D.reveal,q.old.car)
    end
end
local function enqueue(s,q)
    local c=q.car
    assert(v(c) and same(c:GetWorld(),s.level) and c:HasAuthority() and not c:IsPlayerControlled(),"missing authority or occupied")
    assert(not s.jobs[c:GetAddress()],"duplicate operation")
    if not q.created and not q.restore then q.original=Store.guid(c.GuidGarage)end
    assert(D.hide(c))
    q.start=os.time()
    s.jobs[c:GetAddress()]=q
    return q
end
local function scan(s)
    for id,r in pairs(s.rigs)do
        if not v(r.car) or r.car:IsActorBeingDestroyed() then
            if r.eyeRelease then pcall(r.eyeRelease)end
            s.rigs[id]=nil
        end
    end
    for _,k in ipairs(Classes.families)do
        for _,c in ipairs(FindAllOf(k)or{})do
            if v(c) and same(c:GetWorld(),s.level) and c:HasAuthority() and not c:IsPlayerControlled() then
                local a=c:GetAddress()
                if not s.jobs[a]and not s.blocked[a]then
                    local model,id=guess(c,s.registry)
                    if model and not s.rigs[id]then
                        local ok,e=pcall(enqueue,s,{car=c,model=model,restore=true})
                        if not ok then s.blocked[a]=true;pcall(D.reveal,c);log(tostring(e))end
                    end
                end
            end
        end
    end
end
function Session:convertFind(c,model)
    if not auth(self) or not v(c) or not Store.models[model] or not c:HasAuthority() or c.FromSaveVar~=false
        or family(c)~=F.models[model][1] or c:IsPlayerControlled() or guess(c,self.registry)
        or c["From Level Spawn"]~=true or self.jobs[c:GetAddress()] or self.blocked[c:GetAddress()] then return nil,"ineligible"end
    local ok,q=pcall(enqueue,self,{model=model,car=c,base=c,find=true})
    if not ok then pcall(D.reveal,c);return nil,tostring(q)end
    return q
end
function Session:spawn(model,pos,yaw)
    if not auth(self)or not Store.models[model]then return nil,"host required"end
    for _,q in pairs(self.jobs)do if not q.restore then return nil,"assembly pending"end end
    local car,err=D.create(self.root,self.pc,model,pos,yaw,self.role=="host")
    if not car then return nil,err end
    local ok,q=pcall(enqueue,self,{model=model,car=car,base=car,created=true})
    if not ok then D.cancel(car);return nil,q end
    return q
end
local function populate(s,model,active)
    local pc=s.pc
    local def=F.models[model]
    -- When the menu provided the correct native car, retain that exact actor.
    local starter
    for _,c in ipairs(FindAllOf(def[1])or{})do
        if v(c)and same(c:GetWorld(),s.level)and c:HasAuthority()and c.FromSaveVar==false
            and not c:IsPlayerControlled() and not guess(c,s.registry) and v(c.VehicleMesh)then
            local p,a=pc.Pawn:K2_GetActorLocation(),c:K2_GetActorLocation()
            if (p.X-a.X)^2+(p.Y-a.Y)^2+(p.Z-a.Z)^2<2300^2 then
                local housed,spot=Starter.donorGarage(pc,c)
                if housed then
                    assert(not starter,"ambiguous starting cars")
                    starter={car=c,model=model,starter=true,drop=spot}
                end
            end
        end
    end
    if starter and not Classes.enabled(s.root) then
        local c=starter.car
        if not active or not v(c.CarSeatDriver) then return nil,"waiting for seat"end
        return enqueue(s,starter)
    end
    if model~="LC200_game" and not Classes.enabled(s.root)then return nil,"waiting for Dada"end
    -- Build 27519596 can reset CurrentStartCar during travel. Only in a
    -- confirmed new garage, keep the original until the Roader is complete.
    if Classes.enabled(s.root)then Classes.prepare(model)end
    local old=Starter.donorPoint(s.root,s,pc,model)
    old.enabled={}
    local q={model=model,created=true,starter=true,old=old,drop=old.drop}
    local ok,err=pcall(function()
        assert(D.hide(old.car))
        for _,o in ipairs(old.tree)do
            if v(o)and o:GetActorEnableCollision()then
                old.enabled[o:GetAddress()]=true
                o:SetActorEnableCollision(false)
            end
        end
        q.car=assert(D.create(s.root,pc,model,old.at,old.yaw,s.role=="host"))
        enqueue(s,q)
    end)
    if not ok then rollback(q);return nil,err end
    return q
end
function Session:starter(menu,gi)
    if not menu.pending or not auth(self) then return end
    if not self.firstAccess or self.claimed or next(self.rigs) or (menu.newSignal and menu.newSignal~=self.world) then menu:cancel();return end
    local now=os.time()
    if now>self.deadline then menu:cancel();log("starter timed out");return end
    if not v(self.pc.Pawn) or menu.pending.expires<now then return end
    local model=menu.pending.model
    if not Store.models[model]then menu:cancel();return end
    local ok,q,why=pcall(populate,self,model,true)
    if ok and q then
        self.claimed=true;menu:cancel()
        log("selected "..model.." in native starting garage")
    else
        local reason=tostring(ok and why or q)
        if reason~=self.reason then self.reason=reason;log(reason)end
    end
end
function Session:fast()
    if not auth(self)then return end
    self.frames=(self.frames or 0)+1
    if self.frames%3==1 then
    for key,q in pairs(self.jobs)do
        local ok,why=D.ready(q.car,q.model,not q.restore and not q.find)
        if ok then
            local good,e=pcall(bind,self,q)
            self.jobs[key]=nil
            if not good then self.blocked[key]=true;rollback(q);log("fit failed "..tostring(e))end
            break
        elseif not v(q.car) or os.time()-q.start>32 then
            self.jobs[key]=nil;self.blocked[key]=true
            rollback(q);log("cancelled "..tostring(why))
        elseif q.last~=why then q.last=why;log(q.model.." "..tostring(why))end
    end
    end
    self.animate()
end
function Session:restore()
    self.ready=true
    self.deadline=os.time()+120
    current=self
    scan(self)
    return 0,{}
end
function Session:update()
    if not auth(self)then return nil,"invalid session"end
    self.tick=self.tick+1
    if self.tick%4==1 or self.tick<=60 then scan(self)end
    Loot.update(self)
    if not self.noFinds then
        local ok,e=pcall(function()require("body_loot").update(self)end)
        if not ok then self.noFinds=true;log("finds paused "..tostring(e))end
    end
    return true
end
function Session:lootCatalog(model)return Loot.catalog(self,model)end
function Session:spawnPart(model,key,p,yaw)
    if not auth(self)then return nil,"host required"end
    local ok,r=pcall(Loot.spawn,self,model,key,p,yaw)
    if not ok then return nil,tostring(r)end
    return r
end
function Session:close()
    self.closed=true
    if self.sync then self.sync:close();self.sync=nil end
    if current==self then current=nil end
    for _,q in pairs(self.jobs)do pcall(rollback,q)end
    for _,r in pairs(self.rigs)do
        if r.releaseCabinAudio then pcall(r.releaseCabinAudio)end
        if r.wheelIdle then pcall(r.wheelIdle.reset)end
        if r.eyeRelease then pcall(r.eyeRelease)end
    end
    return true
end
function S.open(root,pc,world,opt)
    assert(Store.id(world)and v(pc)and pc:HasAuthority())
    local s=setmetatable({root=root,pc=pc,level=pc:GetWorld(),world=world,role=opt.role,rigs={},jobs={},records={},registry={},blocked={},tick=0,firstAccess=true},Session)
    s.path=root.."state/donor-"..world..".txt"
    for _,p in ipairs({s.path,root.."state/fleet-"..world..".txt",root.."state/standalone-"..world..".txt"})do
        local f=io.open(p,"r")
        if f then
            s.firstAccess=false
            if not p:find("standalone%-")then
                for l in f:lines()do
                    local id,model=l:match("^(%x+) ([%w_]+)")
                    if Store.id(id) and Store.models[model]then s.registry[id]=model end
                end
            end
            f:close()
        end
    end
    s.animate=F.loop(s.rigs,pc)
    return s
end
function S.roof(car)
    if not current then return end
    for _,r in pairs(current.rigs)do
        if same(car,r.car) then return r.roofData and r.roofData.jet or F.models[r.model][3] end
    end
end
function S.start(root,jet,runtime)
    local H=require("UEHelpers")
    local menu=require("starter_menu").open(root)
    local frame,last=0
    local function tick()
        frame=frame+1
        if frame%15==1 then
            local pc,gi=H.GetPlayerController(),H.GetGameInstance()
            menu:tick(pc,gi)
            if frame%30==1 then runtime:update(pc,gi)end
            local s=runtime:host()
            if s and auth(s) then
                if frame%30==1 then
                    jet.refresh()
                    if s.role=="solo"then pcall(require("objective_rate").start,pc)end
                end
                s:starter(menu,gi)
            end
        end
        if current and not current.closed then
            current:fast()
            if runtime.role=="host" and runtime:host()==current then
                if not current.sync then current.sync=require("coop_host").new(current)end
                local now=require("coop_id").clock(current.pc)
                if now>=(current.nextSync or 0)or current.syncDirty then
                    current.nextSync=now+80;current.syncDirty=nil
                    current.sync:step(now,jet)
                end
            end
        end
        if runtime.role=="client"then runtime:clientFast()end
    end
    LoopInGameThreadWithDelay(15,function()
        local ok,e=pcall(tick)
        if not ok and last~=e then last=e;log(tostring(e))end
    end)
    log("native vehicle pipeline ready")
end
return S
