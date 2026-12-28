-- Passive Jet8 replica: visuals and audio only. DBH and the authoritative
-- session remain the only writers of movement, mounting and charge.
local J=require("jet8")
local I=require("coop_id")
local U=require("network_ue")
local v,same=I.valid,I.same
local M={}
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function rot(p,y,r)return {Pitch=p,Yaw=y,Roll=r}end
local function destroy(m)if v(m)then m:K2_DestroyComponent(m)end end
local function stop(q)
    if q.pieces then for _,p in pairs(q.pieces)do pcall(destroy,p.mesh)end end
    pcall(destroy,q.lamp);pcall(destroy,q.flame)
    if q.release then pcall(q.release)end
end
local stages={nozzle={480,-280,310,760,345},fan_spin={950,690,520,350,780},
    body={1100,-570,580,560,-235},frame={1600,270,370,470,420}}
local function prepare(root,q)
    local native=require("native")
    native.warm(q)
    q.pieces={}
    for name in pairs(stages)do
        local cfg=require("stages")[name]
        local mesh=native.loadMesh(root.."Stages/"..cfg.file,false)
        local m=q.actor:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),true,
            {Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
        assert(v(m),"local stage")
        q.pieces[name]={mesh=m}
        m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
        assert(m:SetStaticMesh(mesh))
        native.paint(m,cfg.slots)
        assert(m:K2_AttachToComponent(q.visual,FName("None"),0,0,0,false))
        m:K2_SetRelativeLocationAndRotation(cfg.offset,rot(0,0,0),false,{},true)
        m:SetRelativeScale3D(vec(1,1,1))
    end
    q.visual:SetVisibility(false,false)
end
local function stepFX(q,elapsed)
    local launch=elapsed-J.launch
    local fired=q.row[2]==3
    local flash=fired and launch>=0 and launch<420
    if v(q.flame)and q.flash~=flash then
        if flash then q.flame:Activate(true)else q.flame:Deactivate()end
        q.flash=flash
    end
    if v(q.lamp)then
        q.lamp:SetIntensity(flash and 9500 or launch<0 and 80+1300*(elapsed/J.launch)^2 or 0)
    end
    for name,p in pairs(q.pieces or {})do
        local cfg=stages[name]
        local m=p.mesh
        if v(m) then
            if fired and launch>=cfg[1] and v(q.car)then
                -- Visual debris follows the same initial velocity without a
                -- second simulated rigid body or a second launch impulse.
                if not p.from then
                    local car=q.car
                    local velocity=car:GetVelocity()
                    local f,r=car:GetActorForwardVector(),car:GetActorRightVector()
                    local a=m:K2_GetComponentLocation()
                    p.from=vec(a.X,a.Y,a.Z)
                    p.at=launch
                    p.vel=vec(velocity.X-f.X*cfg[4]+r.X*cfg[2],
                        velocity.Y-f.Y*cfg[4]+r.Y*cfg[2],velocity.Z+cfg[3]-f.Z*cfg[4])
                    m:K2_DetachFromComponent(1,1,1,false)
                end
                local t=(launch-p.at)/1000
                local x,u=p.from,p.vel
                local angle=cfg[5]*t
                m:K2_SetWorldLocationAndRotation(vec(x.X+u.X*t,x.Y+u.Y*t,x.Z+u.Z*t-490*t*t),
                    rot(angle,angle*.65,-angle*.45),false,{},true)
            elseif name=="fan_spin" then
                m:K2_SetRelativeRotation(rot((.000115*elapsed*elapsed)%360,0,0),false,{},true)
            end
        end
    end
end
function M.elapsed(row,now,server)
    local estimate=math.max(0,row.stamp-row[3]+now-row.time)
    if server and math.abs(server-row[3]-estimate)<800 then return math.max(0,server-row[3])end
    return estimate
end
function M.new(root,net,jet)
    local s={items={},played={},sounds={}}
    local stat=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local function elapsed(q,now)
        local ok,t=pcall(function()return stat:GetGameState(net.pc):GetServerWorldTimeSeconds()*1000 end)
        return M.elapsed(q.row,now,ok and t)
    end
    local function audio(q,t)
        local id=q.row.id
        if s.played[id] or t>=J.duration or not jet.loadSound then return end
        local eye=I.position(net.pc)
        if not I.near(eye,q.actor:K2_GetActorLocation(),10000)then return end
        s.played[id]=true
        jet.loadSound(root,function(wave)
            if s.closed or not v(wave)or not v(net.pc)or not same(net.pc:GetWorld(),net.world)
                or s.items[id]~=q then return end
            local age=elapsed(q,I.clock(net.pc))
            if age>=J.duration then return end
            local dist=I.position(net.pc)
            if not v(q.actor)or not I.near(dist,q.actor:K2_GetActorLocation(),10000)then return end
            local p=q.actor:K2_GetActorLocation()
            local gain=math.max(.02,1-math.sqrt((p.X-dist.X)^2+(p.Y-dist.Y)^2+(p.Z-dist.Z)^2)/10000)
            s.sounds[id]=stat:SpawnSound2D(net.pc,wave,gain,1,age/1000,nil,false,true)
        end)
    end
    local function resolve(a,row,cars)
        if not v(a) or a:HasAuthority() or a:GetClass():GetFName():ToString()~="CarItemEquipableActor_C" or
            not same(a:GetWorld(),net.world)then return false end
        local parent=a:GetAttachParentActor()
        if row[1]~=0 and not same(parent,net:actor(row[1]))then return false end
        if v(parent) and v(parent.VehicleMesh)then
            local rig=cars[parent:GetAddress()]
            if row[1]~=0 and not rig then return false end
            if not v(parent.FlightReactor)then return false end
            local attached=parent.FlightReactor.AttachedCarEquipableActor
            if v(attached) and not same(attached,a)then return false end
            if not same(attached,a)and row[1]==0 then return false end
            return true,parent,rig and rig.model
        end
        if row[1]==0 and v(a.RootComponent)then return true end
        return false
    end
    function s:refresh(cars)
        local seen,covered={},{}
        for id,row in pairs(net.state.J)do
            local a=net:actor(id)
            local ok,car,model=resolve(a,row,cars)
            if ok then
                local q=self.items[id]
                if q and (not v(q.visual) or not same(q.actor,a) or q.model~=model or
                    ((q.car or car) and not same(q.car,car)) or (q.row[3]~=row[3] and q.pieces))then
                    stop(q);self.items[id]=nil;q=nil
                end
                if not q then
                    local release,mesh=U.showJet(root,a,car,model)
                    if release then
                        q={actor=a,visual=mesh,car=car,model=model,release=release}
                        self.items[id]=q
                    end
                end
                if q then
                    q.row=row;seen[id]=true;covered[a:GetAddress()]=true
                end
            end
        end
        for id,q in pairs(self.items)do if not seen[id]then stop(q);self.items[id]=nil end end
        return covered
    end
    function s:step(now)
        if self.closed then return end
        for id,q in pairs(self.items)do
            if q.row[3]>0 and v(q.visual)and v(q.actor)and v(q.car)then
                local t=elapsed(q,now)
                if t<J.duration then
                    local ok,err=pcall(audio,q,t)
                    if not ok then print("[J8Sync] Jet8 audio "..tostring(err).."\n")end
                    if not q.failed then
                        local ok,e=pcall(function()
                            if not q.pieces then prepare(root,q)end
                            stepFX(q,t)
                        end)
                        if not ok then
                            q.failed=true
                            for _,p in pairs(q.pieces or {})do pcall(destroy,p.mesh)end
                            q.visual:SetVisibility(true,false)
                            print("[J8Sync] Jet8 visuals "..tostring(e).."\n")
                        end
                    end
                end
            end
        end
        for id,m in pairs(self.sounds)do if not v(m)then self.sounds[id]=nil end end
    end
    function s:close()
        self.closed=true
        for _,q in pairs(self.items)do stop(q)end
        for _,m in pairs(self.sounds)do if v(m)then pcall(function()m:Stop()end)end end
        self.items={};self.sounds={}
    end
    return s
end
return M
