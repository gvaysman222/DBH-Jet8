-- DBH 27519596. Server-owned equipment, no inbound user commands.
-- Only explicit test slots and explicitly created parts can be used.
local Session=require("session")
local Helpers=require("UEHelpers")
local J=require("jet8")
local M={}
local event="/Game/AVS_Template/Template/AVS_Template_Vehicle.AVS_Template_Vehicle_C:InpActEvt_Boost_K2Node_EnhancedInputActionEvent_4"
local Roof=require("native")
local function valid(o) return o~=nil and o:IsValid() end
local function same(a,b) return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end
local function guid(g)
    if not g then return nil end
    local id=("%08x%08x%08x%08x"):format(g.A&0xffffffff,g.B&0xffffffff,g.C&0xffffffff,g.D&0xffffffff)
    if not id:match("^0+$") then return id end
end
local function log(s) print("[Jet8Solo] "..s.."\n") end
local function guard(fn)
    local ok,err=pcall(fn)
    if not ok then log("ERROR "..tostring(err)) end
end
local function later(ms,fn)
    ExecuteInGameThreadWithDelay(ms,function() guard(fn) end)
end
local function stat() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end
local function now(pc) return math.floor(stat():GetTimeSeconds(pc)*1000+.5) end
local function context(runtime)
    local pc=Helpers.GetPlayerController()
    if not valid(pc) or not pc:HasAuthority() then return end
    local gi=Helpers.GetGameInstance()
    if runtime and valid(gi)and runtime:canSpawn(pc,gi)then
        local s=runtime:host()
        if s and s.world==guid(gi.GUIDSaveActual) and same(s.pc,pc) then return s.world,pc end
    end
end
local function driver(pc,car)
    if not same(pc.Pawn,car) or not car:IsLocallyControlled() or not car:HasAuthority() then return false end
    local seat=car.CarSeatDriver
    if not valid(seat) then return false end
    local item=seat.AttachedCarEquipableActor
    return valid(item) and same(item.PlayerController,pc) and valid(item.PlayerOnSeat)
end
-- Find only the newly imported, matching wave. No old importer or wave is
-- dereferenced from a delayed callback. The audio component owns playback.
local function loadSound(root,done)
    local before={}
    for _,w in ipairs(FindAllOf("ImportedSoundWave") or {}) do
        if valid(w) then before[w:GetFullName()]=true end
    end
    local lib=StaticFindObject("/Script/RuntimeAudioImporter.Default__RuntimeAudioImporterLibrary")
    local importer=lib:CreateRuntimeAudioImporter()
    assert(valid(importer),"audio importer unavailable")
    importer:ImportAudioFromFile(root..J.sound,2)
    local n=0
    local function poll()
        for _,w in ipairs(FindAllOf("ImportedSoundWave") or {}) do
            if valid(w) and not before[w:GetFullName()] and math.abs(w:GetDurationConst()-J.duration/1000)<0.0001
                and w:GetSampleRate()==44100 and w:GetNumOfChannels()==2 then return done(w) end
        end
        n=n+1
        if n<40 then later(40,poll) else done(nil) end
    end
    later(30,poll)
end
function M.start(root,limits,runtime)
    local active,waiting
    local function open(world)
        if active and active.world==world then return active end
        local a={world=world}
        local fx={}
        local function resolve()
            local w,pc=context(runtime)
            if w~=world or a~=active then return end
            local car=a.car
            if not valid(car) or car:GetFullName()~=a.name then return end
            local id,p=a.roof.get(car)
            if not id or id~=a.id then return end
            return pc,car,p
        end
        function fx.attachment()
            local pc,car=resolve()
            if not pc then return end
            local f=car:GetActorForwardVector()
            return a.name,f.X,f.Y
        end
        function fx.impulse(v)
            local pc,c,p=resolve()
            if not pc or not c:HasAuthority() then return log("cancel ownership") end
            local mesh=c.VehicleMesh
            if not valid(mesh) or not mesh:IsSimulatingPhysics(FName("None")) then return log("cancel physics") end
            local z=c:K2_GetActorLocation().Z
            mesh:AddImpulse({X=v.x,Y=v.y,Z=v.z},FName("None"),true)
            log(("impulse %s dt=%d dvZ=%d z=%.1f"):format(v.part,now(pc)-a.start,v.z,z))
            a.roof.separate(p,c)
            if valid(p.lamp) then p.lamp:SetIntensity(9500) end
            if valid(p.flame) then p.flame:Activate(true) end
            later(420,function()
                local _,car,part=resolve()
                if not car or a.id~=v.part then return end
                if valid(part.lamp) then part.lamp:SetIntensity(0) end
                if valid(part.flame) then part.flame:Deactivate() end
                log(("after 420ms dz=%.1f vz=%.1f"):format(car:K2_GetActorLocation().Z-z,car:GetVelocity().Z))
            end)
        end
        function fx.ignite(e)
            local pc,_,part=resolve();assert(pc)
            part.ignition=e.start
            a.roof.prime(part)
            a.start=e.start
            local sound=stat():SpawnSound2D(pc,a.wave,1,1,0,nil,false,true)
            if not valid(sound) then a.roof.cancel(e.part); return log("audio failed, burn cancelled") end
            if runtime then
                pcall(runtime.jetEvent,runtime,e)
                local s=runtime:host()
                if s then s.syncDirty=true end
            end
            log("play "..e.part.." at "..e.start)
            local function tick()
                if a~=active or a.host.get(e.part)~="warming" then return end
                local controller,_,fx=resolve()
                if not controller then a.roof.cancel(e.part); return log("cancel detached") end
                local t=now(controller)
                a.roof.spin(fx,t-e.start)
                if valid(fx.lamp) then fx.lamp:SetIntensity(80+1300*math.min(1,(t-e.start)/J.launch)^2) end
                a.host.update(t)
                if a.host.get(e.part)=="warming" then later(math.min(40,math.max(1,J.launch-(t-e.start))),tick) end
            end
            later(30,tick)
        end
        local h,err=Session.open(root.."state",world,fx,limits)
        assert(h,err);a.host=h;a.roof=Roof.open(root,world,h);active=a
        return a
    end
    local function boost(car)
        local world,pc=context(runtime)
        if not world or not driver(pc,car) then return end
        local a=open(world)
        local id=a.roof.get(car)
        if not id then return end
        if a.host.get(id)~="charged" or waiting then return log("deny "..id.." "..tostring(a.host.get(id))) end
        local chassis=car:GetFullName()
        local token={}
        waiting=token
        later(3500,function() if waiting==token then waiting=nil end end)
        loadSound(root,function(wave)
            if waiting~=token then return end
            waiting=nil
            if not wave then return log("WAV timeout, charge kept") end
            local w,controller=context(runtime)
            if w~=world or active~=a then return end
            local c=controller.Pawn
            if not valid(c) or c:GetFullName()~=chassis or not driver(controller,c) or a.roof.get(c)~=id then return end
            a.car,a.name,a.id=c,chassis,id
            if not a.host.mount(id,chassis) then return log("mount conflict") end
            a.wave=wave
            local ok,res=pcall(a.host.press,id,chassis,true,now(controller))
            a.wave=nil
            if not ok or res~="ignite" then a.roof.cancel(id) end
            log("boost "..tostring(res))
        end)
    end
    local function create()
        local world,pc=context(runtime)
        if not world or waiting then return log("host world not active") end
        if not valid(pc.Pawn) or not pc.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then
            return log("stand outside the vehicle first")
        end
        local id,item=open(world).roof.create(pc)
        if runtime and runtime:canSpawn() then runtime:registerJet(item)end
        return id,item
    end
    local function createAt(pos)
        local world,pc=context(runtime)
        local s=runtime and runtime:host()
        if not world or not s or s.world~=world or not runtime:canSpawn(pc,Helpers.GetGameInstance())then return end
        return open(world).roof.create(pc,pos)
    end
    local function adopt(item)
        local world=context(runtime)
        assert(world)
        return open(world).roof.register(item)
    end
    local hooked=false
    local function bind()
        if hooked or not valid(StaticFindObject(event)) then return end
        RegisterHook(event,function(ctx) guard(function() boost(ctx:get()) end) end)
        hooked=true
        log("bound Boost Started")
    end
    RegisterKeyBind(Key.N,{ModifierKey.CONTROL,ModifierKey.ALT},function()
        ExecuteInGameThread(function() guard(function() bind(); if hooked then create() end end) end)
    end)
    local installed={}
    local function mountHooks()
        for _,n in ipairs({"OnRep_ParentCarEquipableV2","OnRepParentCarEquipableV2","OnRep_CustomRelativeTransform","OnRepCustomRelativeTransform"}) do
            local path="/Game/BP/CarsV2/System/Actors/Master/CarItemEquipableActor.CarItemEquipableActor_C:"..n
            if not installed[n] and valid(StaticFindObject(path)) then
                RegisterHook(path,function(ctx)
                    local a=ctx:get()
                    if valid(a) and runtime.role=="host" and n:find("ParentCarEquipableV2",1,true) then
                        local session=runtime:host()
                        if session and session.sync and session.sync.records[a:GetAddress()]then
                            session.sync.scan=0;session.syncDirty=true
                        end
                    end
                    if not active or not valid(a) or a:GetClass():GetFName():ToString()~="CarItemEquipableActor_C" then return end
                    guard(function() active.roof.align(a) end)
                    later(1,function() if active and valid(a) then active.roof.align(a) end end)
                end)
                installed[n]=true
            end
        end
    end
    local function refresh()
        local w=context(runtime)
        if w then
            bind();mountHooks()
            open(w).roof.refresh(Helpers.GetPlayerController(),runtime.role=="host")
        else active=nil end
    end
    -- Fleet scheduler owns the single update timer.
    local function each(fn)
        if active then active.roof.each(fn) end
    end
    return {each=each,loadSound=loadSound,boost=boost,create=create,createAt=createAt,bind=bind,refresh=refresh,adopt=adopt}
end
return M
