-- Development build body and mechanics, adapted to the signed donor registry.
local F={}
local function v(o) return (type(o)=="userdata" or type(o)=="table") and o:IsValid() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function guid(g)
    if not g then return end
    local id=("%08x%08x%08x%08x"):format(g.A&0xffffffff,g.B&0xffffffff,g.C&0xffffffff,g.D&0xffffffff)
    if not id:match("^0+$") then return id end
end
local function log(s) print("[DBH-Fleet] "..s.."\n") end
local models={
    Fielder_game={"AVS_Template_Vehicle_C",vec(0,0,-8),{-70,136.58}},
    Priora_game={"LadaCarNew_C",vec(-7.7,0,-9.8),{-40,129.81}},
    Matiz_game={"LadaCarNew_C",vec(4.1,0,-7.6),{-48,135.23}},
    LC200_game={"Roader_C",vec(26.5,0,-2.5),{-99,181.69}}
}
local function setup(root,c,model,network)
    local body=require("body")
    local gear=require("runninggear")
    local origin=models[model][2]
    local m,axes=body.make(root,model,origin,c.VehicleMesh.StaticMesh)
    local undo=body.install(c,m,model)
    local back,rig
    local ok,e=pcall(function()
        back=gear.axles(c,axes,origin,model)
        rig=require("vehicle").fit(root,c,model)
        rig.network=network
        local spec=assert(loadfile(root.."Cars/"..model..".lua","t",{}))()
        for _,n in ipairs(spec.nodes) do
            if n.name=="Hood" then
                rig.clearance,rig.hood=require("clearance").attach(c,model,origin,{x=n.x+origin.X,y=n.y,z=n.z+origin.Z},rig.parts)
                break
            end
        end
        rig.dials,rig.needles=require("instruments").attach(root,c,model,origin)
        local d=rig.dials()
        for _,k in ipairs({"roofguard","seating","seat_view","seat_look","hubs","physical","fuelcaps","pilot","matiz_shell","matiz_radio","matiz_grip","matiz_motor","matiz_finish","innerglass","sideview","handbrake","glassguard","body_surface","roof_fit","bumper_query","mount_points","pane_tracks","rain_guard","rain_edge","blink","finish","optics"}) do
            local ok,fn=pcall(function()
                local m=require(k)
                local update=(m.attach or m.install)(root,rig)
                update()
                return update
            end)
            if ok then rig[k]=fn else log(model.." "..k.." "..tostring(fn)) end
        end
        if model=="Matiz_game" then rig.pipe=require("lc_pipe").attach(root,rig) end
        if model=="Priora_game" then
            rig.seat_look=require("priora_view").attach(root,rig)
            local grip=require("priora_grip").attach(rig)
            local needles=rig.needles
            rig.needles=function()
                if needles then needles()end
                grip()
            end
            for _,name in ipairs({"priora_body","priora_mount","priora_systems"})do
                local ok,fn=pcall(function()
                    local tick=require(name).attach(root,rig)
                    tick()
                    return tick
                end)
                if ok then rig[name]=fn else log(name.." "..tostring(fn))end
            end
        end
        if model=="LC200_game" then
            local function install(name)
                local ok,fn=pcall(function()
                    local f=require(name).attach(root,rig)
                    f()
                    return f
                end)
                if ok then rig[name]=fn else log(name.." "..tostring(fn))end
            end
            for _,name in ipairs({"lc_body","lc_lod","lc_shell","lc_engine","lc_hatch","lc_hinge",
                "lc_glass","lc_lights","lc_satin","lc_cabin","lc_mount","lc_wheel","lc_driver","lc_rust",
                "lc_brush","lc_mirrors","lc_pipe","lc_visual"}) do install(name) end
            if rig.lcDriver then rig.eyeRelease=rig.lcDriver.release end
        end
        for _,name in ipairs({"distance_lod","park_idle","view_pass","engine_sound","roof_compound","park_wheels"})do
            local ok,fn=pcall(function()return require(name).attach(root,rig) end)
            if ok then rig[name]=fn else log(name.." "..tostring(fn))end
        end
        local count=0
        for _ in pairs(rig.parts) do count=count+1 end
        log(("%s ready guid=%s parts=%d dbhBoxes=%d gauges=%s"):format(model,guid(c.GuidGarage),count,#c.VehicleMesh.StaticMesh.BodySetup.AggGeom.BoxElems,tostring(d~=nil)))
    end)
    if not ok then
        if rig then pcall(rig.remove) end
        if back then pcall(back) end
        pcall(undo)
        error(e)
    end
    return rig
end
local function distance(a,b)
    return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)
end
local function removeExtras(r)

    local c=r.car
    local function onCar(a)
        for i=1,5 do
            if not v(a) then return false end
            if c:GetAddress()==a:GetAddress() then return true end
            a=a:GetAttachParentActor()
        end
    end
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    for _,o in pairs(FindAllOf("CarItemEquipableActor_C") or {}) do
        if v(o) and onCar(o) then
            local n=o:GetClass():GetFName():ToString()
            if n:find("InteriorLight") or n:find("Roder_Antena") or n:find("Roder_Sunvisor") or n:find("Roder_Carpet") or n:find("RimDeco") or n:find("RoderPlateFront") or n:find("Roder_DoorPanel") then
                for _,x in ipairs(o:K2_GetComponentsByClass(sc)) do
                    local m=x:get()
                    if v(m) and v(m.StaticMesh) and not m.StaticMesh:GetFullName():find("/Engine/Transient") then
                        m:SetHiddenInGame(true,false)
                        if n:find("InteriorLight") or n:find("Antena") then m:SetCollisionEnabled(0) end
                    end
                end
            end
        end
    end
end
F.models=models
function F.convert(root,c,model,network)
    local r=setup(root,c,model,network)
    pcall(removeExtras,r)
    return r
end
function F.loop(rides,pc)
    local ticks=0
    local nearRigs={}
    local function run(r,k)
        if r[k] then
            local ok,e=pcall(r[k]);if not ok then r[k]=nil;log(r.model.." "..k.." "..tostring(e)) end
        end
    end
    local fast=0
    local lod=require("distance_lod")
    local phases={LC200_game=0,Matiz_game=1,Priora_game=2,Fielder_game=1}
    local function tick()
        fast=fast+1
        if fast%3==1 then ticks=ticks+1 end
        lod.beginFrame()
        for key in pairs(nearRigs)do nearRigs[key]=nil end
        for key,r in pairs(rides) do
            local c=r.car
            if v(c) and not c:IsActorBeingDestroyed() and v(pc) and v(pc.Pawn)
                and v(c.VehicleMesh) and v(c.RootComponent)
                and distance(pc.Pawn:K2_GetActorLocation(),c:K2_GetActorLocation())<14000 then
                nearRigs[key]=r
                local shift=phases[r.model] or 0
                local phase=(fast+shift)%3
                if (fast+shift*23)%96==1 then
                    for _,h in ipairs(r.hidden) do
                        local m=h[1]
                        if v(m) and v(m.StaticMesh) and (m:IsVisible() or not m.bHiddenInGame)
                            and v(m:GetOwner()) and (m:GetOwner():GetAddress()==r.car:GetAddress() or v(m:GetOwner():GetAttachParentActor())) then
                            m:SetHiddenInGame(true,false);m:SetVisibility(false,false)
                        end
                    end
                end
                if phase==1 or r.phase==nil then
                    local actor=v(pc) and pc.Pawn
                    local d=actor and v(actor) and distance(actor:K2_GetActorLocation(),r.car:K2_GetActorLocation()) or 1e5
                    local prev=r.far
                    r.far=d>420 and not r.car:IsPlayerControlled()
                    r.phase=r.phase or (r.car:GetAddress()//16)%9
                    local hand=v(pc) and pc.ItemBaseInHand
                    local id=hand and v(hand) and hand:GetAddress() or 0
                    r.newItem=id~=r.currentItem
                    r.currentItem=id
                    r.inHand=id~=0
                    if prev~=r.far then r.wake=true end
                    r.skipParked=r.park_idle and r.park_idle(pc,d,ticks)
                    run(r,"park_wheels")
                    local lod=r.distanceLOD
                    if lod and (lod.level==0 or not r.far or ticks%2==1)then run(r,"distance_lod")end
                end
                local slow=phase==1
                local active=not r.far or r.wake
                if active or (slow and (ticks+(r.phase or 0))%9==1)then
                    run(r,"hood")
                    run(r,"needles")
                    run(r,"seat_view");run(r,"seat_look")
                    run(r,"handbrake");run(r,"lc_hatch");run(r,"prioraMotion")
                end
                if slow then
                    -- Separate the attached-part checks from camera and gauge animation.
                    -- Near interaction paths stay responsive while parked cars sleep.
                    if active or (ticks+(r.phase or 0))%9==1 then
                        run(r,"update");run(r,"glassguard");run(r,"pane_tracks")
                        run(r,"lc_glass");run(r,"lc_driver");run(r,"rain_edge")
                        run(r,"lc_wheel");run(r,"lc_hinge");run(r,"lc_shell")
                    end
                elseif phase==2 then
                    if active or (ticks+(r.phase or 0))%9==3 then
                        run(r,"dials");run(r,"optics");run(r,"blink");run(r,"lc_cabin")
                        run(r,"sideview")
                    end
                else
                    if active or (not r.skipParked and (ticks+(r.phase or 0))%9==5) then
                        for _,k in ipairs({"clearance","seating","roofguard","hubs","physical","fuelcaps","pilot",
                            "matiz_shell","matiz_radio","matiz_grip","matiz_motor","innerglass","roof_fit","lc_engine","lc_pipe","pipe"}) do run(r,k)end
                    end
                    if active or (ticks+(r.phase or 0))%9==3 then
                        run(r,"priora_mount");run(r,"priora_systems")
                    end
                    if active or not r.skipParked or ticks%12==0 then run(r,"engine_sound")end
                    if r.wake or (active and r.newItem) or (r.inHand and active and ticks%3==0) or (not r.skipParked and ticks%24==0) then
                        run(r,"mount_points");run(r,"lc_mount")
                    end
                    if active or (ticks+(r.phase or 0))%9==7 then
                        run(r,"finish");run(r,"matiz_finish");run(r,"lc_rust");run(r,"priora_body")
                        if active then run(r,"lc_brush")end
                    end
                    r.wake=false
                end
            end
        end
        if fast%18==1 then require("runninggear").align(nearRigs) end
    end
    return tick
end
return F
