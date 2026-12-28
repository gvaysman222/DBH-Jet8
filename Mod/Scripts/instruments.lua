-- Standalone removable live instrument assembly. Dimensions in vehicle-local cm.
local C={}
-- One instrument per physical dashboard, including when moved between cars.
local assemblies={}
local function v(o) return o and o:IsValid() end
local function same(a,b) return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function rot(p,y,r) return {Pitch=p,Yaw=y,Roll=r} end
local function cls(k) return StaticFindObject("/Script/Engine."..k) end
local function move(o,p,r) o:K2_SetRelativeLocationAndRotation(p,r,false,{},true) end
local function add(host,kind,parent,pos,angle)
    local obj=host:AddComponentByClass(cls(kind),true,{Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
    assert(v(obj),"no "..kind)
    if kind=="StaticMeshComponent" then obj:SetMobility(2);obj:SetGenerateOverlapEvents(false);obj:SetCollisionEnabled(0) end
    assert(obj:K2_AttachToComponent(parent,FName("None"),0,0,0,false))
    move(obj,pos,angle)
    return obj
end
local profiles={Priora_game={68.35,-36.30,86.6,18.26,1},Matiz_game={66.2,-31.43,93.5,17,1},LC200_game={67.5,-42.40,121,13,1},
    Fielder_game={74.75,38.89,91.4,25.2,1}}
local function visible(o,value)
    if v(o) then o:SetVisibility(value,false);o:SetHiddenInGame(not value,false) end
end
-- Green indicators have separate materials and are not part of the backlight.
local function signal(entry,side,on)
    if entry[side.."On"]==on then return end
    local mat=entry[side]
    if not v(mat) then return end
    mat:SetVectorParameterValue(FName("Base Color"),on and {R=.022,G=.825,B=.445,A=1} or {R=.004,G=.008,B=.015,A=1})
    mat:SetVectorParameterValue(FName("Emissive Color"),on and {R=.025,G=1.5,B=.41,A=1} or {R=0,G=0,B=0,A=1})
    entry[side.."On"]=on
end
function C.attach(root,car,model,origin,peer)
    local cache=peer and {} or assemblies
    local function dispose(entry)
        if not entry then return end
        for _,k in ipairs({"matiz","lcPanel"})do
            if entry[k] then table.insert(entry.created,entry[k].mesh) end
        end
        for i=#entry.created,1,-1 do
            local m=entry.created[i]
            if v(m)then pcall(function()m:K2_DestroyComponent(m)end)end
        end
        for _,t in ipairs(entry.native)do
            if v(t[1])then t[1]:SetVisibility(t[2],false);t[1]:SetHiddenInGame(t[3],false)end
        end
        entry.owner=nil
    end
    if type(car)=='table' and rawget(car,"car") and car.model then
        local rig=car;car,model,origin=rig.car,rig.model,rig.origin
    end
    local lc=model=="LC200_game"
    local cluster=lc and "LCCluster" or (model=="Fielder_game" and "FielderCluster" or "Cluster")
    local spec=assert(loadfile(root.."Cars/"..cluster..".lua","t",{}))()
    local cfg=profiles[model]
    local last,active
    local pos=vec(cfg[1]+origin.X,cfg[2]+(origin.Y or 0),cfg[3]+origin.Z)
    local angle=rot(0,-90,cfg[4])
    local function seated(entry)
        local m=entry.Instrument
        entry.owner=car
        if m.bHiddenInGame or not m:IsVisible() then visible(m,true) end
        for _,k in ipairs(entry.donor) do
            if v(k) and (k:IsVisible() or not k.bHiddenInGame) then visible(k,false) end
        end
        if not same(m:GetAttachParent(),car.VehicleMesh) then
            if not m:K2_AttachToComponent(car.VehicleMesh,FName("None"),0,0,0,false) then return end
            move(m,pos,angle);m:SetRelativeScale3D(vec(cfg[5],1,1))
        else
            local p,r=m.RelativeLocation,m.RelativeRotation
            if math.abs(p.X-pos.X)+math.abs(p.Y-pos.Y)+math.abs(p.Z-pos.Z)>.05 or
                math.abs(r.Yaw-angle.Yaw)+math.abs(r.Pitch)+math.abs(r.Roll-angle.Roll)>.15 then move(m,pos,angle) end
        end
        if peer then return end
        local socket=car.CarDashboardV2
        socket.CanBeRemoved=true
        local a,b=socket:K2_GetComponentLocation(),m:K2_GetComponentLocation()
        if math.abs(a.X-b.X)+math.abs(a.Y-b.Y)+math.abs(a.Z-b.Z)>.25 then
            socket:K2_SetWorldLocation(b,false,{},true)
        end
    end
    local function release(entry)
        if not entry or not same(entry.owner,car) then return end
        entry.owner=nil
        signal(entry,"left",false)
        signal(entry,"right",false)
        if v(entry.lamp) then entry.lamp:SetIntensity(0) end
        if v(entry.host) and v(entry.Instrument) then
            local host=entry.host.RootMeshComponent
            local m=entry.Instrument
            if v(host) and m:K2_AttachToComponent(host,FName("None"),2,2,1,false) then
                move(m,vec(0,0,0),rot(0,-90,0))
                m:SetWorldScale3D(vec(cfg[5],1,1))
            end
        end
        for _,k in ipairs(entry.materials) do
            if v(k[1]) then k[1]:SetVectorParameterValue(FName("Emissive Color"),{R=0,G=0,B=0,A=1}) end
        end
        for _,m in pairs(entry.segments) do if v(m) then
            m:SetVectorParameterValue(FName("Emissive Color"),{R=0,G=0,B=0,A=1})
            m:SetVectorParameterValue(FName("Base Color"),{R=.004,G=.008,B=.015,A=1})
        end end
        entry.lit=nil;entry.number=nil
    end
    local function install(item)
        for id,old in pairs(cache) do
            if not v(old.host) or not v(old.Instrument) then if peer then dispose(old)end;cache[id]=nil end
        end
        local entry=cache[item:GetAddress()]
        if not entry or not same(entry.host,item) then
            local library=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
            local file=library:glTFLoadAssetFromFilename(root.."Cars/"..spec.file,false,{SceneScale=100,bAllowExternalFiles=false})
            assert(v(file),"no gauges")
            entry={host=item,lit=nil,materials={},segments={},donor={},lc=lc,sourceModel=model,created={},native={}}
            if peer then cache[item:GetAddress()]=entry end
            for _,x in ipairs(item:K2_GetComponentsByClass(cls("StaticMeshComponent"))) do
                local m=x:get()
                if v(m) and v(m.StaticMesh) and not m.StaticMesh:GetFullName():find("/Engine/Transient") then
                    entry.donor[#entry.donor+1]=m
                    if peer then table.insert(entry.native,{m,m:IsVisible(),m.bHiddenInGame})end
                    visible(m,false)
                end
            end
            local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
            for _,n in ipairs(spec.nodes) do
                local body=n.name=="Instrument"
                local mesh=file:LoadStaticMesh(n.mesh,{bBuildSimpleCollision=body and not peer,bAllowCPUAccess=true})
                assert(v(mesh),"no dial "..n.name)
                local m=add(item,"StaticMeshComponent",body and car.VehicleMesh or entry.Instrument,vec(-n.y,n.x,n.z),rot(0,0,0))
                if peer then table.insert(entry.created,m)end
                assert(m:SetStaticMesh(mesh));entry[n.name]=m
                for i,idx in ipairs(n.slots) do
                    local p=spec.palette[idx]
                    local mat=m:CreateDynamicMaterialInstance(i-1,base,FName("None"))
                    local rgb={R=p[1],G=p[2],B=p[3],A=1}
                    mat:SetVectorParameterValue(FName("Base Color"),rgb)
                    mat:SetScalarParameterValue(FName("Roughness"),p[6])
                    mat:SetScalarParameterValue(FName("Metallic"),p[5])
                    if body and idx==9 then entry.left=mat
                    elseif body and idx==(lc and 34 or 11) then entry.right=mat
                    elseif lc and body and idx>=13 and idx<=33 then entry.segments[idx-12]=mat
                    elseif idx==1 or idx>=7 then table.insert(entry.materials,{mat,rgb}) end
                end
            end
            local m=entry.Instrument
            if not peer then
            m:SetCollisionObjectType(16)
            m:SetCollisionResponseToAllChannels(2)
            for _,i in ipairs({2,4,6,20,22,26}) do m:SetCollisionResponseToChannel(i,0) end
            m:SetCollisionEnabled(1)
            end
            entry.lamp=add(item,"PointLightComponent",m,vec(0,-4,1),rot(0,0,0))
            if peer then table.insert(entry.created,entry.lamp)end
            entry.lamp:SetIntensity(0)
            entry.lamp:SetAttenuationRadius(16)
            entry.lamp:SetLightColor({R=.55,G=.78,B=1,A=1},false)
            cache[item:GetAddress()]=entry
        end
        move(entry.Instrument,pos,angle)
        entry.Instrument:SetRelativeScale3D(vec(cfg[5],1,1))
        seated(entry)
        entry.lit=nil
        return entry
    end
    local motion=require("dial_motion")
    local fast,selectDashboard=motion.new(car)
    local function tick()
        if not v(car) or not v(car.VehicleMesh) or not v(car.CarDashboardV2) then return end
        local item=car.CarDashboardV2.AttachedCarEquipableActor
        if peer then
            local slot=peer.sockets.CarDashboardV2
            if not slot or not same(item,slot.AttachedCarEquipableActor) then item=nil end
        end
        if active and (not same(item,active.host) or not v(active.Instrument)) then
            if peer then
                local old=active
                selectDashboard(nil)
                for id,e in pairs(cache)do if e==old then cache[id]=nil end end
                dispose(old)
            else release(active)end
            last,active=nil,nil
        end
        if not v(item) then return end
        if item:GetAddress()~=last then
            active=install(item);last=item:GetAddress()
        else seated(active) end
        local motor=car.CarMotorV2.AttachedCarEquipableActor
        local battery=car.CarBatteryV2.AttachedCarEquipableActor
        local remote=peer and peer.telemetry
        active.telemetry=remote
        local powered=v(battery) and battery.CapacityLeft>0
        local leftOn,rightOn=require("blink").read(car)
        if remote then
            powered=true
            leftOn,rightOn=(remote[6]&8)~=0,(remote[6]&16)~=0
        end
        signal(active,"left",not not (powered and leftOn))
        signal(active,"right",not not (powered and rightOn))
        local kph,rpm,running=motion.read(car,motor,battery)
        local beam=car["Light Beam"]
        local on=not not (running and type(beam)=="number" and beam>0)
        if remote then
            kph,rpm,running=remote[2]/10,remote[3],(remote[6]&1)~=0
            on=running and (remote[6]&4)~=0
        end
        if active.lc then
            local tank=car.CarTankGasV2.AttachedCarEquipableActor
            local fuel=0
            if running and v(tank) and v(tank.ItemTankComponent) then
                local t=tank.ItemTankComponent
                fuel=math.max(0,math.min(1,t.ActualQuantity/math.max(.01,t.MaxQuantity)))
            end
            if remote and running then fuel=remote[4]/1000 end
            local temp=running and math.max(0,math.min(1,(remote and remote[5] or motor.Heat)/160)) or 0
            active.FuelNeedle:K2_SetRelativeRotation(rot(128-76*fuel,0,0),false,{},true)
            active.TempNeedle:K2_SetRelativeRotation(rot(-128+76*temp,0,0),false,{},true)
            local number=running and math.min(999,math.floor(kph+.5)) or -1
            if active.number~=number or active.lit~=on then
                local masks={63,6,91,79,102,109,125,7,127,111}
                for d=0,2 do
                    local divisor=10^(2-d)
                    local mask=number>=0 and (d==2 or number>=divisor) and masks[math.floor(number/divisor)%10+1] or 0
                    for bit=0,6 do
                        local m=active.segments[d*7+bit+1]
                        local enabled=mask & (1<<bit)~=0
                        if v(m) then
                            local blue={R=.35,G=.87,B=1,A=1}
                            m:SetVectorParameterValue(FName("Base Color"),enabled and blue or {R=.004,G=.008,B=.015,A=1})
                            m:SetVectorParameterValue(FName("Emissive Color"),enabled and on and blue or {R=0,G=0,B=0,A=1})
                        end
                    end
                end
                active.number=number
            end
        end
        if on~=active.lit then
            active.lit=on;active.lamp:SetIntensity(on and (active.lc and 21 or 12) or 0)
            for _,k in ipairs(active.materials) do
                local m,t=k[1],k[2]
                if v(m) then
                    m:SetVectorParameterValue(FName("Emissive Color"),on and t or {R=0,G=0,B=0,A=1})
                    local gain=on and 1 or .24
                    m:SetVectorParameterValue(FName("Base Color"),{R=t.R*gain,G=t.G*gain,B=t.B*gain,A=1})
                end
            end
        end
        active.kph,active.rpm=kph,rpm
        return active
    end
    local slow=require("matiz_display").attach(root,{car=car,model=model,peerPriora=peer and model=="Priora_game"},tick)
    return function()
        local entry=slow()
        selectDashboard(entry)
        return entry
    end,fast,function()
        if not peer then return end
        selectDashboard(nil)
        for id,e in pairs(cache)do dispose(e);cache[id]=nil end
        active,last=nil,nil
    end
end
return C


