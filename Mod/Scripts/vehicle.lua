-- Per-instance conversion. Keep the native drivetrain, wheel controllers, lights
-- and interaction volumes. Attach each exterior mesh to its removable item.
local M={}
local function v(o) return o and o:IsValid() end
local function same(a,b) return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local links={
    Hood="CarMovableHood",Trunk="CarMovableBoot",Hatch="CarMovableBoot",
    Windshield="CarGlassFront",Rear_glass="CarGlassBack",HatchGlass="CarGlassBack",
    Bumper_Front="CarEquipableV22",Bumper_Rear="CarEquipableV23",Bumper_F="CarEquipableV22",Bumper_R="CarEquipableV23",
    Headlamp_L="CarLightsV3_HL_TS",Headlamp_R="CarLightsV3_HL_TS1",
    Taillight_L="CarLightsV3_RL_TS_Rev",Taillight_R="CarLightsV3_RL_TS_Rev1",
    TailLamp_L="CarLightsV3_RL_TS_Rev",TailLamp_R="CarLightsV3_RL_TS_Rev1",
    Plate_F="CarEquipableV26",Plate_R="CarEquipableV27",
}
for _,s in ipairs({"L","R"}) do
    for _,a in ipairs({"Front","Rear"}) do
        local p=a:sub(1,1)..s
        links["Door_"..a.."_"..s]="CarDoor"..p
        links["Door_"..p]="CarDoor"..p
        links["Glass_Door_"..p]="CarDoor"..p..".CarEquipableV2"
        links["DoorGlass_"..a.."_"..s]="CarDoor"..p..".CarEquipableV2"
    end
    links["Mirror_"..s]="CarDoorF"..s..".CarEquipableV3"
end
local fixed={Dashboard=true,MatizBay=true,PrioraBay=true,EngineBay=true,Body=true,Chassis=true,Roof=true,Wipers=true,Mirror_Centre=true,InteriorShell=true,
    QuarterGlass_L=true,QuarterGlass_R=true,Exhaust=true,Sunroof=true,Rear_armrest=true,Floor=true,Console=true,InteriorTrim=true}
local seats={Seat_Front_L="CarSeatDriver",Seat_Front_R="CarSeatPassenger",Seat_L="CarSeatDriver",Seat_R="CarSeatPassenger",
    Seat_Rear_L="CarSeatPassenger2",Seat_Rear_R="CarSeatPassenger1",Seat_bench="CarBanquetteLadaRear",
    Dashboard="CarDashboardV2",Interior="CarDashboardV2",Steering="CarSteeringWheelV2",Radio="CarRadioV2",
    Handbrake="CarHandbrakeV2",Shifter="CarGearShifterV2",PedalGas="CarPedalSpeed",PedalBrake="CarPedalBrake",
    PedalClutch="CarPedalClutch",Pedal_Gas="CarPedalSpeed",Pedal_Brake="CarPedalBrake",Pedal_Clutch="CarPedalClutch",
    FuelDoor="CarMovableGasHatch",FuelNeck="CarTankGasV2",FuelTank="CarTankGasV2"}
for name,val in pairs(seats) do links[name]=val end
local function target(c,path)
    local o=c
    for key in path:gmatch("[^%.]+") do
        if not v(o) then return end
        local socket=o[key]
        if not v(socket) then return end
        o=socket.AttachedCarEquipableActor
    end
    return o
end
local function color(m,node,palette)
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local glass=StaticFindObject("/Game/Abandoned_car/Materials/MI_abandoned_car_Glass.MI_abandoned_car_Glass")
    assert(v(base) and #node.slots==m:GetNumMaterials(),"material layout "..node.name)
    for i,index in ipairs(node.slots) do
        local p=palette[index]
        if p[4]<.95 and v(glass) then m:SetMaterial(i-1,glass)
        else
            local silver=(node.name:match("^Wheel") and p[5]>.45) and StaticFindObject("/Game/Environments/Materials/Master/MI_Metal.MI_Metal")
            if silver and v(silver) then p={.205,.23,.245,1,.96,.29} end
            local mat=m:CreateDynamicMaterialInstance(i-1,silver and v(silver) and silver or base,FName("None"))
            assert(v(mat),"surface "..node.name)
            mat:SetVectorParameterValue(FName("Base Color"),{R=p[1],G=p[2],B=p[3],A=1})
            mat:SetScalarParameterValue(FName("Metallic"),p[5])
            mat:SetScalarParameterValue(FName("Roughness"),p[6])
        end
    end
end
local function loc(m,x,y,z) m:K2_SetRelativeLocation(vec(x,y,z),false,{},true) end
local function actorSlot(c,path)
    local o=c
    for key in path:gmatch("[^%.]+") do
        if not v(o) then return end
        local slot=o[key]
        if not v(slot) then return end
        if key==path:match("[^.]+$") then return slot end
        o=slot.AttachedCarEquipableActor
    end
end
local function world(c,x,y,z)
    local p=c:K2_GetActorLocation()
    local f,r,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    return vec(p.X+x*f.X+y*r.X+z*u.X,p.Y+x*f.Y+y*r.Y+z*u.Y,p.Z+x*f.Z+y*r.Z+z*u.Z)
end
local function pose(m) local a=m.RelativeRotation;return {Pitch=a.Pitch,Yaw=a.Yaw,Roll=a.Roll} end
local function rotate(m,r) m:K2_SetRelativeRotation(r,false,{},true) end
local function worldpos(c,m,x,y,z)
    m:K2_SetWorldLocation(world(c,x,y,z),false,{},true)
end
local function steeringAxis(car,pivot,src,node,lc,matiz)
    local rad=math.rad(lc and 25.496 or (matiz and 9.826 or 10.74))
    local c,s=math.cos(rad),math.sin(rad)
    local f,u,r=car:GetActorForwardVector(),car:GetActorUpVector(),car:GetActorRightVector()
    local z=vec(-c*f.X+s*u.X,-c*f.Y+s*u.Y,-c*f.Z+s*u.Z)
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    pivot:K2_SetWorldRotation(kl:MakeRotFromZX(z,r),false,{},true)
    local l=src.RelativeLocation
    worldpos(car,pivot,node.x+c*l.Z,node.y,node.z-s*l.Z)
end
local function firewall(car,x,z)
    local wall=car:AddComponentByClass(StaticFindObject("/Script/Engine.BoxComponent"),true,
        {Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
    assert(v(wall))
    wall:SetCollisionEnabled(0)
    wall:SetGenerateOverlapEvents(false)
    assert(wall:K2_AttachToComponent(car.VehicleMesh,FName("None"),0,0,0,false))
    loc(wall,x,0,z)
    wall:SetBoxExtent(vec(1.2,z>85 and 84 or 68,z>85 and 59 or 47),true)
    wall:SetCollisionObjectType(1)
    wall:SetCollisionResponseToAllChannels(0)
    for _,ch in ipairs({3,5,9,10,11,12,13,14,15,16,19,21}) do wall:SetCollisionResponseToChannel(ch,2) end
    wall:SetCollisionEnabled(1)
    return wall
end
local profiles={Priora_game={1,-7.7,-9.8},Matiz_game={1,4.1,-7.6},LC200_game={1,26.5,-2.5}}
local function traceable(m,original)
    m:SetCollisionObjectType(original:GetCollisionObjectType())
    for i=0,31 do m:SetCollisionResponseToChannel(i,original:GetCollisionResponseToChannel(i)) end
    m:SetCollisionResponseToChannel(2,0)
    m:SetCollisionEnabled(1)
end
local function relative(m)
    local l=m.RelativeLocation
    return vec(l.X,l.Y,l.Z)
end
function M.fit(root,car,model)
    local profile=assert(profiles[model])
    local sx,dx,dz=table.unpack(profile)
    assert(v(car) and v(car.VehicleMesh) and not car:IsPlayerControlled(),"park and exit first")
    local spec=assert(loadfile(root.."Cars/"..model..".lua","t",{}))()
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..spec.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(data),"missing vehicle GLB")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local hidden,parts,seen,moved,parents={},{},{},{},{}
    local changes={}
    local function revert(fn) changes[#changes+1]=fn end
    local index={}
    local lc=model=="LC200_game"
    local matiz=model=="Matiz_game"
    local function move(o,x,y,z)
        if not v(o) then return end
        if not moved[o] then moved[o]=relative(o) end
        loc(o,x,y,z)
    end
    local function reparent(m,parent)
        if not v(m) or not v(parent) then return end
        parents[m]=m:GetAttachParent()
        assert(m:K2_AttachToComponent(parent,FName("None"),1,1,1,false))
    end
    local function hide(m)
        if not v(m) or seen[m:GetAddress()] then return end
        hidden[#hidden+1]={m,m:IsVisible(),m.bHiddenInGame}
        seen[m:GetAddress()]=true;m:SetVisibility(false,false);m:SetHiddenInGame(true,false)
    end
    local function hideItem(item)
        if not v(item) then return end
        for _,x in ipairs(item:K2_GetComponentsByClass(sc)) do
            local mesh=x:get()
            if v(mesh) and v(mesh.StaticMesh) and not mesh.StaticMesh:GetFullName():find("/Engine/Transient") then hide(mesh) end
        end
    end
    local function clean()
        for i=#changes,1,-1 do pcall(changes[i]) end
        for m,p in pairs(parents) do if v(m) and v(p) then m:K2_AttachToComponent(p,FName("None"),1,1,1,false) end end
        for m,l in pairs(moved) do if v(m) then loc(m,l.X,l.Y,l.Z) end end
        for _,h in ipairs(hidden) do if v(h[1]) then h[1]:SetHiddenInGame(h[3],false);h[1]:SetVisibility(h[2],false) end end
        for _,p in pairs(parts) do if v(p.mesh) then
            p.mesh:SetCollisionEnabled(0);p.mesh:SetVisibility(false,false);p.mesh:K2_DestroyComponent(p.mesh)
        end end
    end
    local function slotFor(n)
        if n=="Dashboard" then return nil end
        if n=="Wiper_R" or n:match("^HatchLamp") then return "CarMovableBoot" end
        if lc and n=="Plate_R" and not v(car.CarEquipableV27) then return "CarMovableBoot" end
        local k=links[n]
        if lc then
            if n:find("^Tire_") or n:find("^Rim_") then
                local k=n:sub(-2):gsub("R([LR])","B%1")
                return "CarWheel"..k..(n:find("^Tire_") and ".CarWheelyV2" or "")
            end
            if n=="Headlamp_L" then return "CarLightsV3_HL_TS1" end
            if n=="Headlamp_R" then return "CarLightsV3_HL_TS" end
            if n=="Seat_Rear_L" or n=="Seat_Rear_R" then return "CarBanquetteLadaRear" end
        end
        return k
    end
    local assets={}
    local function supplement(file)
        local extra=assert(loadfile(root.."Cars/"..file..".lua","t",{}))()
        local a=lib:glTFLoadAssetFromFilename(root.."Cars/"..extra.file,false,{SceneScale=100,bAllowExternalFiles=false})
        assert(v(a),"missing "..file)
        for _,n in ipairs(extra.nodes) do
            local replaced=false
            for i,z in ipairs(spec.nodes) do if n.name==z.name then spec.nodes[i]=n;replaced=true;break end end
            if not replaced then table.insert(spec.nodes,n) end
            assets[n.name]={source=a,palette=extra.palette}
        end
    end
    supplement(model:gsub("_game","_trim"))
    if lc then
        supplement("LC200_wheels")
        -- These include the corrected hatch and interior. Build the final meshes once.
        supplement("LC200LOD")
        supplement("LC200RimLOD")
    end
    if matiz then supplement("MatizBody");supplement("MatizBay")
    elseif not lc then supplement("PrioraBay") end
    for _,node in ipairs(spec.nodes) do
        index[node.name]=node
        node.x=node.x*sx+dx;node.z=node.z+dz
    end
    local cut=lc and 122 or (matiz and 81 or 76)
    local neutral={}
    local function reset()
        for o,r in pairs(neutral) do if v(o) then rotate(o,r) end end
        neutral={}
    end
    local function anchor()
        for _,k in ipairs({"CarMovableHood","CarMovableBoot","CarMovableGasHatch","CarDoorFL","CarDoorFR","CarDoorRL","CarDoorRR"}) do
            local s=car[k]
            if v(s) then
                local r=pose(s)
                neutral[s]=r
                if k:match("^CarDoor") then rotate(s,{Pitch=r.Pitch,Yaw=0,Roll=r.Roll})
                else rotate(s,{Pitch=0,Yaw=r.Yaw,Roll=r.Roll}) end
            end
        end
        local wh=target(car,"CarSteeringWheelV2")
        if v(wh) and v(wh.RootMeshComponent) then
            local m=wh.RootMeshComponent
            neutral[m]=pose(m)
            rotate(m,{Pitch=0,Yaw=lc and -180 or 0,Roll=0})
        end
        local function preserve(m)
            local p,r=relative(m),pose(m)
            revert(function() if v(m) then loc(m,p.X,p.Y,p.Z);rotate(m,r) end end)
        end
        local hood=index.Hood
        if hood then
            preserve(car.CarMovableHood)
            worldpos(car,car.CarMovableHood,hood.x,hood.y,hood.z)
        end
        local wh=target(car,"CarSteeringWheelV2")
        if index.Steering and v(wh) and v(wh.RootMeshComponent) then
            preserve(car.CarSteeringWheelV2)
            steeringAxis(car,car.CarSteeringWheelV2,wh.RootMeshComponent,index.Steering,lc,matiz)
        end
        if lc then
            local bench=target(car,"CarBanquetteLadaRear")
            local seats={car.CarSeatDriver,car.CarSeatPassenger,car.CarSeatPassenger1,car.CarSeatPassenger2}
            if v(bench) then table.insert(seats,bench.LeftSeat);table.insert(seats,bench.RightSeat) end
            for i,seat in ipairs(seats) do
                if v(seat) then
                    local old=seat.VehicleCameraOffset
                    local prev=vec(old.X,old.Y,old.Z)
                    revert(function() if v(seat) then seat.VehicleCameraOffset=prev end end)
                    local l=relative(seat)
                    local rise=i<=4 and 16 or 36
                    move(seat,l.X,l.Y,l.Z+rise)
                    seat.VehicleCameraOffset=vec(i==1 and 14 or 10,i==1 and -2.9 or 0,110)
                end
            end
            preserve(car.TankCapScene)
            rotate(car.TankCapScene,{Pitch=0,Yaw=180,Roll=-90})
            car.CarMovableGasHatch.InvertRotation=false
        end
        local wall=firewall(car,cut,lc and 91 or 68)
        local old=car.CarMotorV2.CanBeRemoved
        revert(function()
            if v(wall) then wall:SetCollisionEnabled(0) end
            if v(car) then car.CarMotorV2.CanBeRemoved=old end
        end)
        parts.EngineShield={mesh=wall,item=car}

        local fuel=index.FuelNeck
        if fuel then move(car.CarTankGasV2,fuel.x,fuel.y+(fuel.y>0 and 1 or -1),fuel.z) end
        local door=index.FuelDoor
        if door then move(car.TankCapScene,door.x,door.y,door.z) end
        local lid=index.Hatch or index.Trunk
        if lid then move(car.SceneBoot,lid.x,lid.y,lid.z) end
        if not matiz and index.Hatch and index.HatchGlass then
            local boot=target(car,"CarMovableBoot")
            if v(boot) and v(car.CarGlassBack) then reparent(car.CarGlassBack,boot.RootMeshComponent) end
        end
        for _,n in ipairs({"Headlamp_L","Headlamp_R","TailLamp_L","TailLamp_R","Taillight_L","Taillight_R","Plate_F","Plate_R"}) do
            local z=index[n]
            if z and not lc and math.abs(z.x)>75 then
                local slot=actorSlot(car,slotFor(n))
                if v(slot) then
                    slot.CanBeRemoved=true
                    move(slot,z.x,z.y,z.z)
                    if n:find("lamp") or n:find("Lamp") or n:find("light") then
                        if v(slot.ShapeComponent) then
                            local sh=slot.ShapeComponent
                            local old=sh.BoxExtent;local ext=vec(old.X,old.Y,old.Z)
                            revert(function() if v(sh) then sh:SetBoxExtent(ext,true) end end)
                            sh:SetBoxExtent(vec(12,18,12),true)
                        end
                    end
                end
            end
        end
        local boot=target(car,"CarMovableBoot")
        if index.Hatch and index.Plate_R and v(car.CarEquipableV27) and v(boot) then
            reparent(car.CarEquipableV27,boot.RootMeshComponent)
        end
    end
    local function mount(node)
        local n=node.name
        if n=="FuelDoor" then return end
        local path=slotFor(n)
        if not path and not fixed[n] then return end
        local host=car
        if path then
            host=target(car,path)
            if not v(host) then return end
            assert(v(host.RootMeshComponent),"no root "..n)
        end
        local light=n:match("^Headlamp") or n:match("^TailLamp") or n:match("^Taillight")
        local query=light or (n=="Hatch" and not matiz) or n=="FuelDoor" or n=="Trunk" or (n=="Hood" and model~="Priora_game") or
            n:find("^Pedal") or n=="Shifter" or n=="Handbrake" or n=="Radio"
        local file=assets[n];local src=file and file.source or data
        local seat=n:find("^Seat_") and require("vehicle_classes").seat(root,host)
        if seat then
            src=lib:glTFLoadAssetFromFilename(root.."Cars/"..seat.file,false,{SceneScale=100,bAllowExternalFiles=false})
            assert(v(src),"seat source")
        end
        local asset=src:LoadStaticMesh(seat and seat.n.mesh or node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=query and true or false,bBuildComplexCollision=false})
        assert(v(asset),"mesh "..n)
        local m=host:AddComponentByClass(sc,true,{Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
        assert(v(m),"attach "..n)
        parts[n]={mesh=m,item=host,slot=path,node=node}
        m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
        assert(m:SetStaticMesh(asset))
        color(m,seat and seat.n or node,seat and seat.palette or (file and file.palette or spec.palette))
        assert(m:K2_AttachToComponent(car.VehicleMesh,FName("None"),0,0,0,false))
        m:K2_SetRelativeLocationAndRotation(vec(node.x,node.y,node.z),{Pitch=0,Yaw=-90,Roll=0},false,{},true)
        m:SetRelativeScale3D(vec(1,sx,1))
        if lc and (n:find("^Tire_") or n:find("^Rim_")) then
            local hub=car["CarWheel"..n:sub(-2):gsub("R([LR])","B%1")].RelativeLocation
            loc(m,hub.X,hub.Y,hub.Z)
            local phys=n:find("^Tire_") and host.Radius or 35.8;local size=math.max(.65,math.min(1.04,(tonumber(phys) or 35.8)/40.064))
            m:SetRelativeScale3D(vec(size,size,size))
        end
        if path then
            local source=host.RootMeshComponent
            assert(m:K2_AttachToComponent(source,FName("None"),1,1,1,false))
            if n~="FuelNeck" and n~="FuelTank" then hideItem(host) end
            if query then traceable(m,source) end
        end
    end
    local lock,unlock=require("cabin").new(car,cut);revert(unlock)
    local bindings={}
    local stabilize=0
    local function pair(name,owner,slider)
        local part,parent=parts[name],parts[owner]
        if not part or (owner and not parent) then return end
        local n=part.node
        local a=parent and parent.node
        local at=a and vec(a.y-n.y,n.x-a.x,n.z-a.z) or vec(n.x,n.y,n.z)
        bindings[#bindings+1]={part=part,at=at,base=parent and parent.mesh or car.VehicleMesh,
            angle=a and 0 or -90,slider=slider}
    end
    local function bindWindows()
        for _,k in ipairs({"FL","FR","RL","RR"}) do
            local suffix=(k:sub(1,1)=="F" and "Front_" or "Rear_")..k:sub(2)
            if not matiz and not lc then pair("Glass_Door_"..k,"Door_"..k,true)end
            if model~="Priora_game" then pair("DoorGlass_"..suffix,"Door_"..suffix,true)end
        end
        for _,k in ipairs({"TailLamp_R","TailLamp_L","Taillight_R","Taillight_L","Headlamp_R","Headlamp_L","FuelNeck","FuelTank"}) do pair(k) end
        pair("Windshield")
        pair("Rear_glass")
        for _,k in ipairs({"HatchGlass","HatchLamp_L","HatchLamp_R","Plate_R","Wiper_R"}) do pair(k,"Hatch") end
    end
    local function update()
        lock()
        stabilize=stabilize+1
        if stabilize%4==1 and index.FuelNeck and v(car.CarTankGasV2) then
            local n=index.FuelNeck
            local s=car.CarTankGasV2
            local p=relative(s)
            if math.abs(p.X-n.x)+math.abs(p.Y-n.y)+math.abs(p.Z-n.z)>.1 then
                move(s,n.x,n.y,n.z)
                s.BaseRelativeTransform.Translation=vec(n.x,n.y,n.z)
            end
        end
        for _,b in ipairs(bindings) do
            local t=b.part
            local m,o=t.mesh,t.item
            if v(m) and v(o) and v(o.RootMeshComponent) then
                local installed=v(b.base) and same(o,target(car,t.slot))
                local dest=installed and b.base or o.RootMeshComponent
                local down=installed and b.slider and math.max(-40,math.min(0,o.RootMeshComponent.RelativeLocation.Z)) or 0
                if b.last~=down or not same(m:GetAttachParent(),dest) then
                    local q=installed and b.at or vec(0,0,0)
                    if m:K2_AttachToComponent(dest,FName("None"),0,0,0,false) then
                        m:K2_SetRelativeLocationAndRotation(vec(q.X+(t.node.y<0 and 1 or -1)*down*.07,q.Y,q.Z+down),
                            {Pitch=0,Yaw=installed and b.angle or -90,Roll=0},false,{},true)
                        m:SetWorldScale3D(vec(1,1,1))
                        b.last=down
                    end
                end
            end
        end
    end
    local ok,err=pcall(function()
        anchor()
        for _,node in ipairs(spec.nodes) do mount(node) end
        assert(parts.Chassis or parts.Body,"no chassis")
        hide(car.StaticMesh_0)
        if not lc then
            local base=car.StaticMesh_0
            local prev=base:GetCollisionResponseToChannel(3)
            revert(function() if v(base) then base:SetCollisionResponseToChannel(3,prev) end end)
            base:SetCollisionResponseToChannel(3,0)
        end
        if matiz and parts.Hatch then
            local box=parts.Hatch.item.Box
            if v(box) then
                local ex,sc=box.BoxExtent,box.RelativeScale3D
                local sz,old=vec(ex.X,ex.Y,ex.Z),vec(sc.X,sc.Y,sc.Z)
                local mask,typ=box:GetCollisionResponseToChannel(3),box:GetCollisionObjectType()
                revert(function()
                    if v(box) then box:SetBoxExtent(sz,true);box:SetRelativeScale3D(old);box:SetCollisionObjectType(typ);box:SetCollisionResponseToChannel(3,mask) end
                end)
                move(box,49,0,-68)
                box:SetRelativeScale3D(vec(1,1,1))
                box:SetBoxExtent(vec(7,41,25),true)
                box:SetCollisionObjectType(16)
                box:SetCollisionResponseToChannel(3,2)
            end
        end
        if index.Exhaust or matiz then hide(car.SM_Exhaust) end
        if lc then
            for _,key in ipairs({"CarEquipableV2","CarEquipableV3","CarEquipableV4","CarEquipableV5"}) do hideItem(target(car,key)) end
        end
        if lc then
            for _,key in ipairs({"SM_WiperFL","SM_WiperFR","SM_WiperRear"}) do if v(car[key]) then hide(car[key]) end end
            for _,k in ipairs({"FL","FR","RL","RR"}) do
                hideItem(target(car,"CarDoor"..k..(k:sub(1,1)=="F" and ".CarEquipableV4" or ".CarEquipableV3")))

            end
        end
        for _,n in ipairs({"CarEquipableV21","CarEquipableV24","CarEquipableV25","CarLightsV3_TS","CarLightsV3_TS1",
            "CarLightsV3_Interior","CarLightsV3_Interior1","CarLightsV3_Interior2"}) do
            if v(car[n]) then
                local actor=target(car,n)
                hideItem(actor)
                if v(actor) and n:find("Interior") then
                    for _,z in ipairs(actor:K2_GetComponentsByClass(sc)) do
                        local m=z:get()
                        if v(m) and v(m.StaticMesh) then
                            local mode=m:GetCollisionEnabled()
                            if mode==1 or mode==3 then
                                m:SetCollisionEnabled(mode==1 and 0 or 2)
                                revert(function() if v(m) then m:SetCollisionEnabled(mode) end end)
                            end
                        end
                    end
                end
            end
        end
        if not index.Plate_F then hideItem(target(car,"CarEquipableV26")) end
        if not index.Plate_R and v(car.CarEquipableV27) then hideItem(target(car,"CarEquipableV27")) end
        reset()
        bindWindows()
        update()
    end)
    reset()
    if not ok then clean();error(err) end
    return {parts=parts,remove=clean,model=model,lcDirect=lc,car=car,hidden=hidden,update=update,origin=vec(dx,0,dz),lock=lock}
end
return M
