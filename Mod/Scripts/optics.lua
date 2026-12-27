-- Small filaments and projector optics, parented to the actual replaceable lamp.
-- All outer lenses, chrome, housings and native projected beams stay intact.
local M={}
local function v(o)return o and o:IsValid() end
local function vec(x,y,z)return {X=x,Y=y,Z=z} end
local function rgb(r,g,b)return {R=r,G=g,B=b,A=1} end
local rear={Run={.32,0,.32},Stop={0,1.9,1.9}}
local function parentCar(item)
    for i=1,4 do
        item=item:GetAttachParentActor()
        if not v(item) then break end
        if v(item.VehicleMesh) then return item end
    end
end
local forward={DRL={1.35,1.35},Low={3.6,3.6},High={0,6.3}}
local function beam(host)
    local low,high=host.SpotLightLowBeam,host.SpotLightHighBeam
    if v(high) and high:IsVisible() then return 2 end
    if v(low) and low:IsVisible() then return 1 end
    return 0
end
local function insertLamp(sc,asset,base,n,p,origin)
    local geo=asset:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
    assert(v(geo),"lamp "..n.name)
    local m=p.item:AddComponentByClass(sc,true,{Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
    assert(v(m))
    m:SetMobility(2)
    m:SetCollisionEnabled(0)
    m:SetGenerateOverlapEvents(false)
    assert(m:SetStaticMesh(geo))
    assert(m:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
    -- GLB pivot coordinates are in body axes, lamp component has yaw -90.
    local a=p.node
    m:K2_SetRelativeLocationAndRotation(vec(a.y-n.y-origin.Y,n.x+origin.X-a.x,n.z+origin.Z-a.z),
        {Pitch=0,Yaw=0,Roll=0},false,{},true)
    local mat=m:CreateDynamicMaterialInstance(0,base,FName("None"))
    assert(v(mat))
    mat:SetScalarParameterValue(FName("Metallic"),.68)
    mat:SetScalarParameterValue(FName("Roughness"),.16)
    mat:SetVectorParameterValue(FName("Base Color"),rgb(.16,.18,.2))
    return mat,m
end
function M.install(root,rig)
    local def=assert(loadfile(root.."Cars/"..rig.model:gsub("_game","_lights")..".lua","t",{}))()
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local sources={}
    local count=0
    local ok,err=pcall(function()
        local asset=lib:glTFLoadAssetFromFilename(root.."Cars/"..def.file,false,{SceneScale=100,bAllowExternalFiles=false})
        assert(v(asset))
        for _,n in ipairs(def.nodes) do
            local kind,side=n.name:match("^(%a+)_([LR])$")
            local p=rig.parts["Headlamp_"..side]
            if p and v(p.item) and v(p.mesh) then
                local mat,m=insertLamp(sc,asset,base,n,p,rig.origin)
                -- Fielder uses a projected face patch. Reveal the original
                -- reflector behind it when the bulb is switched off.
                local projected=rig.model=="Fielder_game" and m or nil
                if projected then projected:SetVisibility(false,false) end
                sources[p]=sources[p] or {front=true}
                table.insert(sources[p],{mat,forward[kind],def.palette[n.slots[1]],projected})
                count=count+1
            end
        end
    end)
    print(("[DBH-optics] %s emitters=%d %s\n"):format(rig.model,count,ok and "" or tostring(err)))
    local donors={}
    local countRear=0
    local okRear,errRear=pcall(function()
        local tailFile=rig.model=="Fielder_game" and "FielderTail.lua" or "TailEmitters.lua"
        local rearDef=assert(loadfile(root.."Cars/"..tailFile,"t",{}))()
        local asset=lib:glTFLoadAssetFromFilename(root.."Cars/"..rearDef.file,false,{SceneScale=100,bAllowExternalFiles=false})
        assert(v(asset))
        for _,n in ipairs(rearDef.nodes) do
            local model,key,mode=n.name:match("^([%w]+)_([%a]+_[LR])_(%a+)$")
            local p=rig.parts[key]
            if model.."_game"==rig.model and p and v(p.item) and v(p.mesh) then
                local mat,m=insertLamp(sc,asset,base,n,p,rig.origin)
                m:SetVisibility(false,false)
                mat:SetVectorParameterValue(FName("Base Color"),rgb(.32,.003,.001))
                if not sources[p] then
                    sources[p]={}
                    -- Keep native light meshes hidden even if a part update resets them.
                    for _,q in ipairs(p.item:K2_GetComponentsByClass(sc)) do
                        local mesh=q:get()
                        if v(mesh) and v(mesh.StaticMesh) and not mesh.StaticMesh:GetFullName():find("/Engine/Transient") then
                            donors[#donors+1]=mesh
                        end
                    end
                end
                table.insert(sources[p],{mat,rear[mode],{1,.008,.002},m})
                countRear=countRear+1
            end
        end
    end)
    print(("[DBH-optics] %s tails=%d hidden=%d %s\n"):format(rig.model,countRear,#donors,okRear and "" or tostring(errRear)))
    return function()
        for _,m in ipairs(donors) do
            if v(m) and not m.bHiddenInGame then m:SetHiddenInGame(true,false) end
        end
        for p,group in pairs(sources) do
            if v(p.item) and v(p.mesh) then
                local car=parentCar(p.item)
                local state=0
                if v(car) and v(car.VehicleMesh) then
                    if group.front then state=beam(p.item)
                    else
                        local src=car:GetAddress()==rig.car:GetAddress() and rig.car or car
                        local battery=v(src.CarBatteryV2) and src.CarBatteryV2.AttachedCarEquipableActor
                        if v(battery) and battery.CapacityLeft>0 then
                            state=((car.Brake or 0)>.1 and 2 or 0)+((car["Light Beam"] or 0)>0 and 1 or 0)
                        end
                    end
                end
                if state~=group.last then
                    for _,a in ipairs(group) do
                        local strength=a[2][state] or 0
                        local t=a[3]
                        if v(a[4]) then a[4]:SetVisibility(strength>0,false) end
                        if v(a[1]) then
                            a[1]:SetVectorParameterValue(FName("Emissive Color"),rgb(strength*t[1],strength*t[2],strength*t[3]))
                        end
                    end
                    group.last=state
                end
            end
        end
    end
end
return M
