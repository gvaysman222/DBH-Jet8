-- Priora single DIN radio and the live central display on the shared Cluster shell.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function rot(p,y,r)return {Pitch=p,Yaw=y,Roll=r}end
local function rgb(r,g,b)return {R=r,G=g,B=b,A=1}end
local function log(s)print("[Priora-cabin] "..s.."\n")end
local black=rgb(.002,.006,.012)
local off=rgb(0,0,0)
local white=rgb(1,.54,.11)
local aqua=rgb(.77,.39,.066)
local green=rgb(.12,.76,.29)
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
    local spec=assert(loadfile(root.."Cars/PrioraRadio.lua","t",{}))()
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
local function fit(root,entry)
    local spec=assert(loadfile(root.."Cars/MatizDisplay.lua","t",{}))()
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset=lib:glTFLoadAssetFromFilename(root.."Cars/"..spec.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(asset),"Matiz display unavailable")
    local mesh=asset:LoadStaticMesh(spec.nodes[1].mesh,{bBuildSimpleCollision=false,bAllowCPUAccess=true})
    assert(v(mesh),"Matiz display mesh")
    local m=entry.host:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),true,
        {Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}},false)
    assert(v(m))
    m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
    assert(m:SetStaticMesh(mesh) and m:GetNumMaterials()==14,"Matiz display slots")
    assert(m:K2_AttachToComponent(entry.Instrument,FName("None"),0,0,0,false))
    m:K2_SetRelativeLocationAndRotation({X=0,Y=0,Z=0},{Pitch=0,Yaw=0,Roll=0},false,{},true)
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local display={mesh=m,mats={}}
    for i=1,14 do
        local mat=m:CreateDynamicMaterialInstance(i-1,base,FName("None"))
        assert(v(mat),"Matiz display material")
        mat:SetScalarParameterValue(FName("Roughness"),.72)
        mat:SetScalarParameterValue(FName("Metallic"),0)
        display.mats[i]=mat
    end
    entry.matiz=display
    print("[Priora-cabin] display fitted 14 slots\n")
    return display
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
    colour(m[1],on and rgb(.01,.012,.014) or black)
    colour(m[2],on and rgb(.07,.025,.004) or black)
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
-- Local bezel centre measured in Priora_game (X forward, Z up).
local tilt=rot(0,0,8.5)
local function radioUpdate(r,make)
    local car,p=r.car,r.parts.Radio
    if not p or not p.node or not v(p.item) or not v(p.mesh) then return end
    local a,m,n=p.item,p.mesh,p.node
    local slot=car.CarRadioV2
    local b=a.ChangeStationTriggerBox
    local source=a.RootMeshComponent
    if not (v(slot) and v(b) and v(source)) then return end
    local installed=same(slot.AttachedCarEquipableActor,a)
    local q=r.prioraRadio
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
        q=make(1,a,m,vec(0,.50,-.13),tilt)
        q.response=source:GetCollisionResponseToChannel(3)
        q.collision=m:GetCollisionEnabled()
        q.widget=v(a.Widget_0) and a.Widget_0:GetCollisionEnabled() or 0
        r.prioraRadio=q
    end
    if q.mounted and same(b:GetAttachParent(),m) and r.prioraState.tick%16~=1 then station(q,a);return end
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
        assert(b:K2_AttachToComponent(m,FName("None"),0,0,0,false),"Priora station trigger parent")
        b:K2_SetRelativeLocationAndRotation(vec(0,-.076,-.034),tilt,false,{},true)
        b:SetRelativeScale3D(vec(1,1,1))
        b:SetBoxExtent(vec(8.97,.52,2.52),false)
        b:SetCollisionEnabled(1)
        b:SetCollisionResponseToChannel(2,0)
        b:SetCollisionResponseToChannel(3,2)
        if not q.mounted then log("radio trigger on screen "..tostring(same(b:GetAttachParent(),m))) end
        q.mounted=true
    end
    station(q,a)
end

-- instruments.lua already updates a mounted 14-slot cassette on both
-- versions of the compact twin-dial panel. Keep its ownership and release
-- code, including when a dashboard is swapped between different vehicles.
function M.peerRadio(root)
    local make=load(root)
    local screen,part
    return function(p)
        if part~=p then
            if screen and v(screen.mesh)then screen.mesh:K2_DestroyComponent(screen.mesh)end
            part,screen=nil,nil
            if p and v(p.mesh) and v(p.item)then
                screen=make(1,p.item,p.mesh,vec(0,.50,-.13),tilt)
                part=p
            end
        end
        if screen and v(screen.mesh)and v(part.item)then station(screen,part.item)end
    end
end
function M.attach(root,r)
    local make=load(root)
    local active
    return function()
        local s=r.car.CarDashboardV2
        local host=v(s) and s.AttachedCarEquipableActor
        if not v(host) then active=nil
        elseif not active or not same(active.host,host) or not v(active.Instrument) then
            local tick=r.dials or (r.updates and r.updates.instruments)
            if tick then
                active=tick()
                if active and not active.matiz and not active.lc and
                    (not active.sourceModel or active.sourceModel=="Priora_game") and active.Instrument:GetNumMaterials()==11 then
                    fit(root,active)
                    tick()
                end
            end
        end
        r.prioraState.display=active and active.matiz
        radioUpdate(r,make)
    end
end
return M
