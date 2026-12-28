-- Additions to the existing LCCluster and the physical Roader radio. The
-- shared instruments module remains the only speed/RPM needle controller.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function rot(p,y,r)return {Pitch=p,Yaw=y,Roll=r}end
local function rgb(r,g,b)return {R=r,G=g,B=b,A=1}end
local function log(s)print("[LC-cabin] "..s.."\n")end
local black=rgb(.002,.006,.012)
local off=rgb(0,0,0)
local white=rgb(.69,.89,1)
local aqua=rgb(.11,.61,1)
local green=rgb(.022,.94,.33)
local red=rgb(1,.024,.002)
local amber=rgb(1,.28,.002)
local fades={0,.18,.58,1.15}
local function colour(mat,c,level)
    if not v(mat) then return end
    c=c or black
    local f=fades[level or 1]
    mat:SetVectorParameterValue(FName("Base Color"),c)
    mat:SetVectorParameterValue(FName("Emissive Color"),f>0 and rgb(c.R*f,c.G*f,c.B*f) or off)
end
local function load(root)
    local spec=assert(loadfile(root.."Cars/LCCabin.lua","t",{}))()
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local glb
    return function(index,owner,parent,pos,angle)
        if not v(glb) then glb=lib:glTFLoadAssetFromFilename(root.."Cars/"..spec.file,false,{SceneScale=100,bAllowExternalFiles=false}) end
        local n=spec.nodes[index]
        local asset=glb:LoadStaticMesh(n.mesh,{bBuildSimpleCollision=false,bAllowCPUAccess=true})
        assert(v(asset),n.name)
        local m=owner:AddComponentByClass(sc,true,{Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
        assert(v(m),n.name)
        m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
        assert(m:SetStaticMesh(asset) and m:GetNumMaterials()==#n.slots,n.name.." slots")
        assert(m:K2_AttachToComponent(parent,FName("None"),0,0,0,false),n.name.." mount")
        m:K2_SetRelativeLocationAndRotation(pos,angle,false,{},true)
        local d={mesh=m,mats={}}
        for i=1,#n.slots do
            local mat=m:CreateDynamicMaterialInstance(i-1,base,FName("None"))
            assert(v(mat),n.name.." coating")
            mat:SetScalarParameterValue(FName("Metallic"),0)
            mat:SetScalarParameterValue(FName("Roughness"),.52)
            colour(mat)
            d.mats[i]=mat
        end
        return d
    end
end
local function blank(d)
    if not d then return end
    for _,mat in ipairs(d.mats)do colour(mat)end
    d.status=nil;d.fuel=nil;d.bars=0;d.fault=false
end
local function indicators(d,car,entry)
    local battery=car.CarBatteryV2.AttachedCarEquipableActor
    local motor=car.CarMotorV2.AttachedCarEquipableActor
    local running=v(battery) and battery.CapacityLeft>0 and v(motor) and motor.IsStart==true
    local beam=running and tonumber(car["Light Beam"]) or 0
    local lit=beam>0
    local tank=car.CarTankGasV2.AttachedCarEquipableActor
    local fuel
    if running and v(tank) and v(tank.ItemTankComponent) then
        local t=tank.ItemTankComponent
        if t.MaxQuantity>0 then fuel=math.max(0,math.min(1,t.ActualQuantity/t.MaxQuantity)) end
    end
    local fault=not not (running and (entry.host["Is Motor Warning On"]==true or motor.IsHeatLimit==true))
    local brake=running and car.HandbrakeApplied==true
    local remote=entry.telemetry
    if remote then
        local flags=remote[6]
        running=(flags&1)~=0
        lit=running and (flags&4)~=0
        beam=lit and 1 or 0
        fault=running and (flags&32)~=0
        brake=running and (flags&2)~=0
        fuel=running and remote[4]/1000 or nil
    end
    local low=fuel and fuel<=.125
    local bars=fuel and math.ceil(8*fuel) or 0
    local left,right=entry.leftOn==true,entry.rightOn==true
    local status=bars+(low and 16 or 0)+(brake and 32 or 0)+(fault and 64 or 0)
        +(left and 128 or 0)+(right and 256 or 0)+(running and 512 or 0)+beam*1024
    d.fuel,d.bars,d.lit,d.left,d.right,d.fault=fuel,bars,lit,left,right,fault
    if status==d.status then return end
    d.status=status
    local a=d.mats
    local light=lit and 3 or 2
    colour(a[2],running and (low and amber or white),running and light or 1)
    colour(a[3],fault and amber,fault and 4 or 1)
    colour(a[4],lit and (beam>=2 and aqua or green),lit and 4 or 1)
    colour(a[5],brake and red,brake and 4 or 1)
    colour(a[6],left and green,left and 4 or 1)
    colour(a[7],right and green,right and 4 or 1)
    for i=1,8 do
        local enabled=i<=bars
        colour(a[7+i],enabled and (low and amber or aqua),enabled and (low and 4 or light) or 1)
    end
end
local digits={63,6,91,79,102,109,125,7,127,111}
local function station(screen,item)
    local on=item.IsActive==true
    local ch=on and v(item.RadioStation) and tonumber(item.IteratorRadio)
    -- DBH uses a zero-based iterator; present human-readable preset numbers.
    ch=ch and ch>=0 and ch<99 and math.floor(ch)+1 or 0
    local key=on and ch or -1
    if screen.status==key then return end
    screen.status=key
    screen.station=ch
    local m=screen.mats
    colour(m[1],on and rgb(.003,.011,.036) or black)
    colour(m[2],on and rgb(.009,.051,.130) or black)
    colour(m[3],on and aqua,on and 3 or 1)
    colour(m[4],on and white,on and 3 or 1)
    colour(m[5],on and green or rgb(.074,.10,.135),on and 3 or 1)
    for i=0,1 do
        local mask=ch>0 and digits[(i==0 and math.floor(ch/10) or ch%10)+1] or 0
        for bit=0,6 do
            local active=mask & (1<<bit)~=0
            colour(m[6+i*7+bit],active and white,active and 3 or 1)
        end
    end
end
-- The 21 x 11.4 cm pane has normal (-.9533,0,.3021), measured in the GLB.
-- In the yaw-corrected radio's local frame X is lateral and Y is forward.
local tilt=rot(0,0,17.585)
local function radioUpdate(r,make)
    local car,p=r.car,r.parts.Radio
    if not p or not p.node or not v(p.item) or not v(p.mesh) then return end
    local a,m,n=p.item,p.mesh,p.node
    local slot=car.CarRadioV2
    local b=a.ChangeStationTriggerBox
    local source=a.RootMeshComponent
    if not (v(slot) and v(b) and v(source)) then return end
    local installed=same(slot.AttachedCarEquipableActor,a)
    local q=r.lcRadio
    if not installed then
        if q and q.mounted then
            q.mounted=false
            source:SetCollisionResponseToChannel(3,q.response)
            m:SetCollisionEnabled(q.collision)
            if v(a.Widget_0) then a.Widget_0:SetCollisionEnabled(q.widget) end
            b:SetCollisionEnabled(0)
            blank(q)
        end
        return
    end
    if not q or not v(q.mesh) then
        q=make(2,a,m,vec(0,.852,.77),tilt)
        q.response=source:GetCollisionResponseToChannel(3)
        q.collision=m:GetCollisionEnabled()
        q.widget=v(a.Widget_0) and a.Widget_0:GetCollisionEnabled() or 0
        r.lcRadio=q
    end
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local old=slot:K2_GetComponentLocation()
    local pos=car:K2_GetActorLocation()
    local f,h,u=car:GetActorForwardVector(),car:GetActorRightVector(),car:GetActorUpVector()
    local target=vec(pos.X+n.x*f.X+n.y*h.X+n.z*u.X,pos.Y+n.x*f.Y+n.y*h.Y+n.z*u.Y,pos.Z+n.x*f.Z+n.y*h.Z+n.z*u.Z)
    local function errorAt(t)return math.abs(t.X-target.X)+math.abs(t.Y-target.Y)+math.abs(t.Z-target.Z) end
    if not q.mounted or errorAt(old)>.25 or errorAt(m:K2_GetComponentLocation())>.25 or not same(b:GetAttachParent(),m) then
        slot:K2_SetWorldLocation(target,false,{},true)
        local loc=slot.RelativeLocation
        slot.BaseRelativeTransform.Translation=vec(loc.X,loc.Y,loc.Z)
        m:K2_SetWorldLocationAndRotation(target,kl:ComposeRotators(rot(0,-90,0),car:K2_GetActorRotation()),false,{},true)
        m:SetWorldScale3D(vec(1,1,1))
        m:SetCollisionEnabled(0)
        source:SetCollisionResponseToChannel(3,0)
        if v(a.Widget_0) then a.Widget_0:SetCollisionEnabled(0) end
        assert(b:K2_AttachToComponent(m,FName("None"),0,0,0,false),"LC station trigger parent")
        b:K2_SetRelativeLocationAndRotation(vec(0,.348,.930),tilt,false,{},true)
        b:SetRelativeScale3D(vec(1,1,1))
        b:SetBoxExtent(vec(10.36,.51,5.51),false)
        b:SetCollisionEnabled(1)
        b:SetCollisionResponseToChannel(2,0)
        b:SetCollisionResponseToChannel(3,2)
        if not q.mounted then log("radio trigger on screen "..tostring(same(b:GetAttachParent(),m))) end
        q.mounted=true
    end
    station(q,a)
end
function M.peerRadio(root)
    local make=load(root)
    local screen,part
    return function(p)
        if part~=p then
            if screen and v(screen.mesh)then screen.mesh:K2_DestroyComponent(screen.mesh)end
            part,screen=nil,nil
            if p and v(p.mesh) and v(p.item)then
                screen=make(2,p.item,p.mesh,vec(0,.852,.77),tilt)
                part=p
            end
        end
        if screen and v(screen.mesh)and v(part.item)then station(screen,part.item)end
    end
end
function M.attach(root,r)
    if r.model~="LC200_game" then return function()end end
    if r.lcCabinTick then return r.lcCabinTick end
    local make=load(root)
    local current,radioError,dialError
    local function updateDials(entry)
        if current~=entry then
            if current and not v(current.owner) then blank(current.lcPanel) end
            current=entry
        end
        if not entry or not entry.lc or not v(entry.Instrument) or not v(entry.host) then return end
        if not entry.lcPanel or not v(entry.lcPanel.mesh) then
            local d=make(1,entry.host,entry.Instrument,vec(0,0,0),rot(0,0,0))
            -- The steering rim covers the original upper pair from the LC
            -- eye point. Move the two real blink targets beside "km/h".
            colour(entry.left);colour(entry.right)
            entry.left,entry.right=d.mats[6],d.mats[7]
            entry.lcPanel=d
            log("LCD mounted plus fuel and warning lights")
        end
        indicators(entry.lcPanel,r.car,entry)
    end
    local function update(...)
        if not v(r.car) then return end
        local entry
        if select("#",...)>0 then entry=(...) or nil
        else
            local slot=r.car.CarDashboardV2
            local owner=v(slot) and slot.AttachedCarEquipableActor
            if current and same(current.host,owner) then entry=current
            elseif v(owner) then
                local tick=r.dials or (r.updates and r.updates.instruments)
                if tick then entry=tick() end
            end
        end
        if not dialError then
            local ok,err=pcall(updateDials,entry)
            if not ok then dialError=true;log("instrument error "..tostring(err)) end
        end
        if not r.donorPeer and not radioError then
            local ok,err=pcall(radioUpdate,r,make)
            if not ok then radioError=true;log("radio error "..tostring(err)) end
        end
        return entry,r.lcRadio
    end
    r.lcCabinTick=update
    return update
end
return M
