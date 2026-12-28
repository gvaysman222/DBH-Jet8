-- Jet8 | DBH 27519596. Standard removable item class and standard CarPart 108.
-- The stock BP_FlightReactor is never spawned, patched or replaced.
local M={}
local stages=require("stages")
local base="/Game/BP/CarsV2/System/Actors/Master/CarItemEquipableActor.CarItemEquipableActor_C"
local function valid(o) return (type(o)=="userdata" or type(o)=="table") and o:IsValid() end
local function same(a,b) return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end
local function guid(g)
    if not g then return end
    local id=("%08x%08x%08x%08x"):format(g.A&0xffffffff,g.B&0xffffffff,g.C&0xffffffff,g.D&0xffffffff)
    if not id:match("^0+$") then return id end
end
local function log(s) print("[Jet8Part] "..tostring(s).."\n") end
local function later(ms,fn)
    ExecuteInGameThreadWithDelay(ms,function()
        local ok,e=pcall(fn);if not ok then log(e) end
    end)
end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function scale(s) return vec(s,s,s) end
local function rot(yaw,pitch,roll) return {Yaw=yaw or 0,Pitch=pitch or 0,Roll=roll or 0} end
local function tm(pos,size)
    return {Translation=pos,Rotation={X=0,Y=0,Z=0,W=1},Scale3D=scale(size or 1)}
end
local function relative(m,pos,r,s)
    m:K2_SetRelativeLocationAndRotation(pos,r,false,{},true)
    m:SetRelativeScale3D(scale(s))
end
local function paint(comp,slots)
    slots=slots or {1,2,3,4,5,6}
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    assert(valid(base) and comp:GetNumMaterials()==#slots,"Jet8 surface unavailable")
    local palette={
        {.014,.022,.032,.50,.40}, {.45,.56,.61,.77,.23}, {1,.065,.008,.18,.26},
        {.86,.81,.71,.18,.28}, {.004,.007,.011,.32,.52}, {.40,.19,.066,.68,.31}
    }
    for i,idx in ipairs(slots) do
        local p=palette[idx]
        local mat=comp:CreateDynamicMaterialInstance(i-1,base,FName("None"))
        assert(valid(mat),"material "..i)
        mat:SetVectorParameterValue(FName("Base Color"),{R=p[1],G=p[2],B=p[3],A=1})
        mat:SetScalarParameterValue(FName("Metallic"),p[4])
        mat:SetScalarParameterValue(FName("Roughness"),p[5])
    end
end
local function glb(path,collision)
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset=lib:glTFLoadAssetFromFilename(path,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(valid(asset),"missing asset "..path)
    local mesh=asset:LoadStaticMesh(0,{bAllowCPUAccess=true,bBuildSimpleCollision=collision,bBuildComplexCollision=false})
    assert(valid(mesh),"missing mesh "..path)
    return mesh
end
local function addMesh(root,actor)
    local mesh=glb(root.."Jet8.glb",true)
    local tr=tm(scale(0),1.5)
    tr.Rotation={X=0,Y=0,Z=-.707106781,W=.707106781}
    local m=actor:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),false,tr,false)
    m:SetMobility(2)
    m:SetCollisionEnabled(0)
    assert(m:SetStaticMesh(mesh))
    paint(m)
    m:SetCollisionObjectType(16)
    for _,i in ipairs({4,6,20,22,26}) do m:SetCollisionResponseToChannel(i,0) end
    m:SetCollisionResponseToChannel(17,1)
    m:SetCollisionEnabled(3)
    m:SetMassOverrideInKg(FName("None"),34,true)
    actor.CarPart=108
    actor.CarType=0
    actor.RootMeshComponent=m
    return m
end
local function spawn(root,pc,location)
    local pawn=pc.Pawn
    assert(valid(pawn) and (location or not valid(pc.ItemBaseInHand)),"empty hands required")
    local pos,yaw
    if location then
        assert(pc:HasAuthority(),"host only")
        yaw=location.Yaw or 0
        assert(math.abs(location.X)<1e10 and math.abs(location.Y)<1e10 and math.abs(location.Z)<1e10
            and math.abs(yaw)<=360,"bad loot transform")
        pos=vec(location.X,location.Y,location.Z)
    else
        local p=pawn:K2_GetActorLocation()
        yaw=pc.PlayerCameraManager:GetCameraRotation().Yaw
        local a=math.rad(yaw)
        pos=vec(p.X+math.cos(a)*205,p.Y+math.sin(a)*205,p.Z+32)
    end
    local st=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local transform=tm(pos)
    local actor=st:BeginDeferredActorSpawnFromClass(pawn,StaticFindObject(base),transform,1,nil,1)
    assert(valid(actor),"could not create Jet8 item")
    local ok,err=pcall(function()
        -- Only this newly created item, before BeginPlay or charge registration.
        -- Preserve the random suffix. Never retag a stock or restored object.
        local network=not StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):IsStandalone(pc)
        if network then
            assert(pc:HasAuthority(),"host only")
            local g=actor.GuidUnique
            if not guid(g) then g=StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid() end
            actor.GuidUnique={A=require("network").jetPrefix,B=g.B,C=g.C,D=g.D}
        end
        local pivot=actor:AddComponentByClass(StaticFindObject("/Script/Engine.SceneComponent"),false,transform,false)
        actor.DefaultSceneRoot=pivot
        addMesh(root,actor)
        st:FinishSpawningActor(actor,transform,1)
        local placed=actor:K2_TeleportTo(pos,rot(yaw+90))
        if location then
            local q=actor:K2_GetActorLocation()
            assert(placed~=false and (q.X-pos.X)^2+(q.Y-pos.Y)^2+(q.Z-pos.Z)^2<25^2,"obstructed loot position")
            if not guid(actor.GuidUnique) then actor.GuidUnique=StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid() end
        end
        if network then
            actor:SetReplicates(true)
            actor:SetReplicateMovement(true)
            if valid(pivot) and pivot.SetIsReplicated then
                local ok=pcall(function()pivot:SetIsReplicated(true)end)
                if not ok then log("Jet8 root replication unavailable")end
            end
            if actor.GuidUnique.A~=require("network").jetPrefix then log("native item GUID changed during spawn") end
        end
    end)
    if not ok then if valid(actor)then actor:K2_DestroyActor()end;error(err)end
    return actor
end
local function align(obj)
    local a=obj.actor
    if not valid(a) or obj.disposed then return end
    local m=a.RootMeshComponent
    if not valid(m) then return end
    local s=a.ParentCarEquipableV2
    if valid(s) and valid(a:GetAttachParentActor()) then
        local factor=s:K2_GetComponentScale().X
        if factor<.01 then return end
        local l=m.RelativeLocation
        local x,z=51.9/factor,-29.4/factor
        local car=a:GetAttachParentActor()
        local roof=valid(car) and (package.loaded.donor_session or require("fleet")).roof(car)
        if roof then
            -- Express the complete pose in the body frame. Roader's socket has
            -- its own pitch and scale. The item's root stays in the stock slot.
            local p=car:K2_GetActorLocation()
            local f,u=car:GetActorForwardVector(),car:GetActorUpVector()
            local d=vec(p.X+roof[1]*f.X+roof[2]*u.X,p.Y+roof[1]*f.Y+roof[2]*u.Y,p.Z+roof[1]*f.Z+roof[2]*u.Z)
            local w=m:K2_GetComponentLocation()
            local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
            if not obj.mounted or not same(m:GetAttachParent(),a.RootComponent) or
                (w.X-d.X)^2+(w.Y-d.Y)^2+(w.Z-d.Z)^2>.04 or
                dot(m:GetRightVector(),f)<.99999 or dot(m:GetUpVector(),u)<.99999 or
                math.abs(m:K2_GetComponentScale().X-1.5)>.01 then
                m:SetSimulatePhysics(false)
                if not same(m:GetAttachParent(),a.RootComponent) then
                    assert(m:K2_AttachToComponent(a.RootComponent,FName("None"),0,0,0,false))
                end
                local mathlib=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
                m:K2_SetWorldLocationAndRotation(d,mathlib:ComposeRotators(rot(-90),car:K2_GetActorRotation()),false,{},true)
                m:SetWorldScale3D(scale(1.5))
                m:SetCollisionEnabled(1)
                if not obj.mounted then paint(m) end
                obj.mounted=true
                log(("mounted %s axis=%.6f up=%.6f"):format(obj.id,dot(m:GetRightVector(),f),dot(m:GetUpVector(),u)))
            end
            return
        end
        if not obj.mounted or not same(m:GetAttachParent(),a.RootComponent) or
           math.abs(l.Z-z)>.1 or math.abs(l.X-x)>.1 or math.abs(m:K2_GetComponentScale().X-1.5)>.01 then
            m:SetSimulatePhysics(false)
            if not same(m:GetAttachParent(),a.RootComponent) then
                assert(m:K2_AttachToComponent(a.RootComponent,FName("None"),0,0,0,false))
            end
            relative(m,vec(x,0,z),rot(-90),1.5)
            m:SetCollisionEnabled(1)
            paint(m)
            obj.mounted=true
            log("mounted "..obj.id)
        end
    elseif obj.mounted then
        obj.mounted=false
        m:SetWorldScale3D(scale(1.5))
        m:SetCollisionEnabled(3)
        paint(m)
        log("removed "..obj.id)
    end
end
local function attachFX(actor,cls,y,z,r,parent)
    local o=actor:AddComponentByClass(StaticFindObject(cls),true,tm(scale(0)),false)
    if not valid(o) then return end
    if not o:K2_AttachToComponent(parent or actor.RootMeshComponent,FName("None"),0,0,0,false) then o:K2_DestroyComponent(o);return end
    relative(o,vec(0,y,z),r,1)
    return o
end
local function warm(obj)
    if obj.prepared then return end
    local actor=obj.actor
    local s=StaticFindObject("/Game/BP/CarsV2/System/Actors/Flight/NS_FlightReactorFlame.NS_FlightReactorFlame")
    local ref=StaticFindObject("/Game/BP/CarsV2/System/Actors/Flight/BP_FlightReactor.BP_FlightReactor_C:ReactorNiagara_GEN_VARIABLE")
    if valid(s) then
        local r=valid(ref) and ref.RelativeRotation or rot(90,90,0)
        local flame=attachFX(actor,"/Script/Niagara.NiagaraComponent",-85,39,rot(r.Yaw,r.Pitch,r.Roll),obj.visual)
        if valid(flame) then
            flame:SetRelativeScale3D(vec(1.4,1.4,3.0))
            flame:SetAsset(s,true)
            flame:Deactivate()
            obj.flame=flame
        end
    end
    local lamp=attachFX(actor,"/Script/Engine.PointLightComponent",-91,39,rot(),obj.visual)
    if valid(lamp) then
        lamp:SetIntensity(0)
        lamp:SetLightColor({R=1,G=.14,B=.018,A=1},false)
        lamp:SetAttenuationRadius(280)
        obj.lamp=lamp
    end
    obj.prepared=true
end
local function prepare(obj,root)
    if obj.pieces then return end
    local m=obj.actor.RootMeshComponent
    local bundle={}
    for _,name in ipairs({"body","frame","nozzle","fan_spin"}) do
        local cfg=stages[name]
        local mesh=glb(root.."Stages/"..cfg.file,true)
        local p=m:K2_GetComponentLocation()
        local actor=obj.actor:GetWorld():SpawnActor(StaticFindObject("/Script/Engine.StaticMeshActor"),
            vec(p.X,p.Y,p.Z+350),rot())
        assert(valid(actor),"stage spawn")
        actor:SetLifeSpan(24)
        local comp=actor.StaticMeshComponent
        comp:SetMobility(2);comp:SetCollisionEnabled(0);comp:SetGenerateOverlapEvents(false)
        assert(comp:SetStaticMesh(mesh))
        paint(comp,cfg.slots)
        assert(actor:K2_AttachToComponent(m,FName("None"),0,0,0,false))
        relative(comp,cfg.offset,rot(),1)
        bundle[name]={comp=comp,actor=actor}
    end
    obj.pieces=bundle
    m:SetVisibility(false,false)
    log("stages ready "..obj.id)
end
local function clear(obj)
    if not obj then return end
    if valid(obj.lamp) then obj.lamp:SetIntensity(0) end
    if valid(obj.flame) then obj.flame:Deactivate() end
    if obj.pieces then
        for _,piece in pairs(obj.pieces) do
            if not piece.gone and valid(piece.actor) then piece.actor:K2_DestroyActor() end
        end
        obj.pieces=nil
        if valid(obj.actor) and valid(obj.actor.RootMeshComponent) then obj.actor.RootMeshComponent:SetVisibility(true,false) end
    end
end
local function eject(obj,car,name,side,up,back,spin)
    if not obj.pieces or not valid(car) or not valid(obj.actor) then return end
    local piece=obj.pieces[name]
    if not piece or piece.gone or not valid(piece.comp) then return end
    local v=car:GetVelocity()
    local f,r=car:GetActorForwardVector(),car:GetActorRightVector()
    local m=piece.comp
    m:K2_DetachFromComponent(1,1,1,true)
    piece.gone=true
    piece.actor:SetLifeSpan(2.6)
    m:SetCollisionResponseToAllChannels(0)
    m:SetCollisionEnabled(2)
    m:SetSimulatePhysics(true)
    m:SetPhysicsLinearVelocity(vec(v.X-f.X*back+r.X*side,v.Y-f.Y*back+r.Y*side,v.Z+up-f.Z*back),false,FName("None"))
    m:SetPhysicsAngularVelocityInDegrees(vec(spin,spin*.65,-spin*.45),false,FName("None"))
    log("separation "..name.." physics="..tostring(m:IsSimulatingPhysics(FName("None"))))
end
M.paint=paint
M.warm=warm
M.loadMesh=glb
function M.open(root,world,host)
    local known={}
    local api={}
    local function track(actor,id)
        if not valid(actor) or not id or not host.get(id) or not same(actor:GetClass(),StaticFindObject(base)) then return end
        local obj=known[id]
        if not obj or not same(obj.actor,actor) then
            obj={actor=actor,id=id};known[id]=obj
            if not valid(actor.RootMeshComponent) then addMesh(root,actor) end
            actor.DefaultSceneRoot=actor.RootComponent
            local m=actor.RootMeshComponent
            m:SetAbsolute(false,false,true)
            m:SetRelativeScale3D(scale(1.5))
            paint(m)
        end
        align(obj)
        return obj
    end
    function api.register(actor)
        assert(valid(actor) and same(actor:GetClass(),StaticFindObject(base)) and actor.CarPart==108)
        local id=assert(guid(actor.GuidUnique))
        if not host.get(id) then assert(host.register(id),"registration failed") end
        track(actor,id)
        log("item "..id.." "..host.get(id))
        return id
    end
    function api.create(pc,pos)
        local actor=spawn(root,pc,pos)
        local ok,id=pcall(api.register,actor)
        if not ok then if valid(actor)then actor:K2_DestroyActor()end;error(id)end
        return id,actor
    end
    function api.get(car)
        if not valid(car) or not valid(car.FlightReactor) then return end
        local a=car.FlightReactor.AttachedCarEquipableActor
        if not valid(a) or not same(a.ParentCarEquipableV2,car.FlightReactor) or not same(a:GetAttachParentActor(),car) then return end
        local id=guid(a.GuidUnique)
        local obj=track(a,id)
        if obj and not obj.disposed then return id,obj end
    end
    function api.align(a)
        if not valid(a) or not same(a:GetClass(),StaticFindObject(base)) then return end
        local obj=known[guid(a.GuidUnique)]
        if obj and not obj.disposed then
            align(obj)
            if not obj.mounted then clear(obj);host.detach(obj.id) end
        end
    end
    function api.each(fn)
        for id,entry in pairs(known)do
            if valid(entry.actor) and not entry.disposed then
                local state=host.get(id)
                local phase=entry.fired and 3 or state=="warming" and 2 or state=="charged" and 1 or 4
                fn(entry.actor,phase,(phase==2 or phase==3) and entry.ignition or 0)
            end
        end
    end
    local restoreAt=0
    function api.refresh(pc,cooperative)
        -- Only ledger entries may be rebound. Never claim a stock reactor.
        if cooperative and valid(pc) and pc:HasAuthority()then
            local time=require("coop_id").clock(pc)
            if time>=restoreAt then
                restoreAt=time+5000
                for _,a in ipairs(FindAllOf("CarItemEquipableActor_C")or{})do
                    if valid(a) and a.CarPart==108 and a:HasAuthority() and same(a:GetWorld(),pc:GetWorld())then
                        local id=guid(a.GuidUnique)
                        if id and host.get(id) and (not known[id]or not valid(known[id].actor))then
                            track(a,id)
                        end
                    end
                end
            end
        end
        for id,entry in pairs(known) do
            if valid(entry.actor) then
                if not require("park_idle").skipJet(entry) then align(entry) end
            else known[id]=nil end
        end
    end
    function api.prime(obj)
        warm(obj)
        prepare(obj,root)
    end
    function api.spin(obj,t)
        if obj.pieces and valid(obj.pieces.fan_spin.comp) then
            obj.pieces.fan_spin.comp:K2_SetRelativeRotation(rot(0,(.000115*t*t)%360),false,{},true)
        end
    end
    function api.cancel(id) clear(known[id]);host.detach(id) end
    function api.separate(obj,car)
        if obj.fired then return end
        obj.fired=true
        local function stage(ms,name,x,z,back,spin)
            later(ms,function() eject(obj,car,name,x,z,back,spin) end)
        end
        stage(480,"nozzle",-280,310,760,345)
        stage(950,"fan_spin",690,520,350,780)
        stage(1100,"body",-570,580,560,-235)
        stage(1600,"frame",270,370,470,420)
        later(1710,function()
            if not valid(obj.actor) then return end
            obj.disposed=true
            clear(obj)
            local actor=obj.actor
            actor.RootMeshComponent:SetVisibility(false,true)
            actor:SetActorEnableCollision(false)
            if valid(actor.ParentCarEquipableV2) and same(actor.ParentCarEquipableV2.AttachedCarEquipableActor,actor) then
                actor.ParentCarEquipableV2:DettachAttachedCarEquipableActor(true)
            end
            actor:SetLifeSpan(.12)
            host.detach(obj.id)
            known[obj.id]=nil
            log("finished "..obj.id)
        end)
    end
    return api
end
return M

