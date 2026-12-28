-- Add a centre cassette to an existing removable Matiz twin dial instrument.
-- The old gauges and the two independent turn signals remain in service.
local M={}
local function v(o)return o and o:IsValid()end
local off={R=0,G=0,B=0,A=1}
local black={R=.004,G=.008,B=.015,A=1}
local green={R=.27,G=.92,B=.69,A=1}
local white={R=.79,G=.91,B=1,A=1}
local blue={R=.10,G=.52,B=1,A=1}
local red={R=1,G=.034,B=.007,A=1}
local amber={R=1,G=.32,B=.006,A=1}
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
    print("[DBH-Matiz] display fitted 14 slots\n")
    return display
end
local function draw(d,running,lit,fuel,fault,brake)
    local bars=fuel and math.ceil(fuel*8) or 0
    local low=fuel and fuel<=.125 or false
    d.fuel=fuel
    if d.running==running and d.lit==lit and d.bars==bars and d.low==low and d.fault==fault and d.brake==brake then return end
    d.running,d.lit,d.bars,d.low,d.fault,d.brake=running,lit,bars,low,fault,brake
    local function paint(i,color,emit)
        local mat=d.mats[i]
        if v(mat) then
            mat:SetVectorParameterValue(FName("Base Color"),color or black)
            mat:SetVectorParameterValue(FName("Emissive Color"),emit and color or off)
        end
    end
    paint(1)
    paint(2,running and white,lit)
    paint(3,running and fuel and (low and amber or white),low or lit)
    paint(4,fault and amber,fault)
    paint(5,brake and red,brake)
    paint(6,lit and blue,lit)
    for i=1,8 do paint(6+i,i<=bars and (low and amber or green),lit or low) end
end
local function update(d,car,host,remote)
    if remote then
        local flags=remote[6]
        local on=(flags&1)~=0
        return draw(d,on,on and (flags&4)~=0,on and remote[4]/1000 or nil,on and (flags&32)~=0,on and (flags&2)~=0)
    end
    local battery=car.CarBatteryV2.AttachedCarEquipableActor
    local motor=car.CarMotorV2.AttachedCarEquipableActor
    local running=not not (v(battery) and battery.CapacityLeft>0 and v(motor) and motor.IsStart)
    local beam=car["Light Beam"]
    local lit=running and type(beam)=="number" and beam>0
    local fault=running and (host["Is Motor Warning On"]==true or motor.IsHeatLimit==true)
    local fuel
    local slot=car.CarTankGasV2
    local tank=v(slot) and slot.AttachedCarEquipableActor
    if running and v(tank) and v(tank.ItemTankComponent) then
        local t=tank.ItemTankComponent
        if t.MaxQuantity>0 then fuel=math.max(0,math.min(1,t.ActualQuantity/t.MaxQuantity)) end
    end
    draw(d,running,lit,fuel,fault,running and car.HandbrakeApplied==true)
end
function M.attach(root,rig,original)
    local tick=assert(original or (rig.updates and rig.updates.instruments) or rig.dials,"install instruments first")
    local previous,failed
    local function refresh(entry)
        if previous and previous~=entry and not previous.owner and previous.matiz then
            draw(previous.matiz,false,false,nil,false,false)
        end
        previous=entry
        if not entry or not v(entry.Instrument) or not v(entry.host) then return end
        if not entry.matiz and ((entry.sourceModel or rig.model)=="Matiz_game" or rig.peerPriora) and not entry.lc and
            entry.Instrument:GetNumMaterials()==11 then fit(root,entry) end
        if entry.matiz and v(entry.matiz.mesh) then update(entry.matiz,rig.car,entry.host,entry.telemetry) end
    end
    return function()
        local entry=tick()
        if not failed then
            local ok,err=pcall(refresh,entry)
            if not ok then failed=true;print("[DBH-Matiz] display error "..tostring(err).."\n") end
        end
        return entry
    end
end
return M
