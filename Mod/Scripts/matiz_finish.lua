local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function wear(item)
    local dyn=item.MaterialDynComponent
    if not v(dyn) then return 0 end
    local result=0
    dyn.ListDynParam:ForEach(function(_,entry)
        local d=entry:get()
        if d.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()=="Rust and wear" then
            result=d.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81
        end
    end)
    return math.max(0,math.min(1,result))
end
local function shade(o,color,rust,metal,rough)
    for i,a in ipairs(o.mats)do
        local k=math.max(0,math.min(1,(rust-({.68,.46,.25,.08})[i])*4))
        local t=({{.245,.09,.028},{.18,.058,.014},{.13,.034,.009},{.066,.018,.006}})[i]
        local function mix(x,y)return x*(1-k)+y*k end
        a:SetVectorParameterValue(FName("Base Color"),{R=mix(color.R,t[1]),G=mix(color.G,t[2]),B=mix(color.B,t[3]),A=1})
        a:SetScalarParameterValue(FName("Metallic"),mix(metal,.06))
        a:SetScalarParameterValue(FName("Roughness"),mix(rough,.9))
    end
    o.m:SetVisibility(rust>.08,false)
end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.wearUpdate then return r.wearUpdate end
    local cfg=assert(loadfile(root.."Cars/MatizWear.lua","t",{}))()
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local mat=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local surfaces={}
    for _,n in ipairs(cfg.nodes)do
        local p=r.parts[n.name]
        if p and v(p.mesh) and v(p.item) then
            local item=p.item
            local m=item:AddComponentByClass(sc,true,tm,false)
            m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false);m:SetVisibility(false,false)
            local mesh=data:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
            assert(v(mesh) and m:SetStaticMesh(mesh))
            assert(m:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
            m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=0,Roll=0},false,{},true)
            local q={m=m,src=p.mesh,item=item,mats={},name=n.name}
            for i=1,4 do q.mats[i]=m:CreateDynamicMaterialInstance(i-1,mat,FName("None")) end
            surfaces[#surfaces+1]=q
        end
    end
    local step=0
    local function update()
        step=step+1
        if step%12~=1 then return end
        for _,q in ipairs(surfaces)do
            if v(q.item) and v(q.m) and v(q.src) then
                local o=q.src:GetMaterial(q.name=="Hood" and 1 or 0)
                local rust=wear(q.item)
                local c=o:K2_GetVectorParameterValue(FName("Base Color"))
                local rough=o:K2_GetScalarParameterValue(FName("Roughness"))
                local metal=o:K2_GetScalarParameterValue(FName("Metallic"))
                local signature=("%.4f %.4f %.4f %.4f %.4f %.4f"):format(rust,c.R,c.G,c.B,rough,metal)
                if q.last~=signature then
                    shade(q,c,rust,metal,rough)
                    if not q.last then print(("[M-paint] %s wear/RGB/roughness/metal %s\n"):format(q.name,signature)) end
                    q.last=signature
                end
            end
        end
    end
    r.wearUpdate=update
    update()
    return update
end
function M.run(root,pc,r,live)
    for _,x in ipairs(r.car:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.StaticMeshComponent")))do
        local m=x:get()
        if v(m) and v(m.StaticMesh) and m.StaticMesh:GetFullName():find("/Engine/Transient") and m:IsVisible() and not m.bHiddenInGame then
            local b=m.StaticMesh:GetBoundingBox()
            if m:GetNumMaterials()==3 and b.Max.Y-b.Min.Y>220 then r.parts.Body={item=r.car,mesh=m}
            elseif m:GetNumMaterials()==2 and b.Max.Y-b.Min.Y>90 and b.Max.Z>125 then r.parts.Roof={item=r.car,mesh=m}end
        end
    end
    live.updates.matizWear=M.attach(root,r)
end
return M
