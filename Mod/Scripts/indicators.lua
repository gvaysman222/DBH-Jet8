-- One amber face for each front/rear removable light. The caller owns flash timing.
local I={}
local function v(o)return o and o:IsValid() end
local function vec(x,y,z)return {X=x,Y=y,Z=z} end
local function mounted(p,c)
    -- Avoid powering lights after removal, in a player's hands or on a different car.
    if not v(p.item) or not v(p.mesh) or not v(c) then return false end
    local holder=c[p.slot]
    if not v(holder) then return false end
    local installed=holder.AttachedCarEquipableActor
    if not v(installed) or installed:GetAddress()~=p.item:GetAddress() then return false end
    local parent=p.item:GetAttachParentActor()
    for i=1,4 do
        if not v(parent) then return false end
        if parent:GetAddress()==c:GetAddress() then return true end
        parent=parent:GetAttachParentActor()
    end
    return false
end
local function build(p,n,asset,sc,base,origin)
    local geo=asset:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
    assert(v(geo),"indicator "..n.name)
    local m=p.item:AddComponentByClass(sc,true,{Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
    assert(v(m))
    m:SetMobility(2)
    m:SetVisibility(false,false)
    m:SetCollisionEnabled(0)
    m:SetGenerateOverlapEvents(false)
    assert(m:SetStaticMesh(geo))
    assert(m:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
    local a=p.node
    m:K2_SetRelativeLocationAndRotation(vec(a.y-n.y-origin.Y,n.x+origin.X-a.x,n.z+origin.Z-a.z),
        {Pitch=0,Yaw=0,Roll=0},false,{},true)
    local mat=m:CreateDynamicMaterialInstance(0,base,FName("None"))
    assert(v(mat))
    mat:SetScalarParameterValue(FName("Metallic"),.18)
    mat:SetScalarParameterValue(FName("Roughness"),.28)
    mat:SetVectorParameterValue(FName("Base Color"),{R=.85,G=.246,B=.005,A=1})
    mat:SetVectorParameterValue(FName("Emissive Color"),{R=2.85,G=.88,B=.008,A=1})
    return m
end
function I.attach(root,rig)
    local def=assert(loadfile(root.."Cars/Indicators.lua","t",{}))()
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset=lib:glTFLoadAssetFromFilename(root.."Cars/"..def.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(asset))
    local items={}
    for _,n in ipairs(def.nodes) do
        local model,key,side=n.name:match("^([%w]+)_([%a]+_([LR]))$")
        local p=rig.parts[key]
        if model and model.."_game"==rig.model and p and v(p.item) and v(p.mesh) then
            assert((side=="L" and n.y<0) or (side=="R" and n.y>0),"indicator handedness")
            local m=build(p,n,asset,sc,base,rig.origin)
            items[#items+1]={m=m,p=p,side=side}
        end
    end
    print(("[DBH-optics] %s indicators=%d\n"):format(rig.model,#items))
    return function(leftOn,rightOn)
        local lit=0
        for _,k in ipairs(items) do
            if v(k.m) then
                local active=(k.side=="L" and leftOn or k.side=="R" and rightOn)
                local on=(active==true or active==1) and mounted(k.p,rig.car)
                if k.m:IsVisible()~=on then k.m:SetVisibility(on,false) end
                if on then lit=lit+1 end
            end
        end
        return lit
    end
end
return I
