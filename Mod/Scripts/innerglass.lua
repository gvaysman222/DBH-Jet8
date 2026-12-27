local G={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[Glass-in] "..s.."\n")end
local function source()
    for _,name in ipairs({
        "/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass_OneSided.M_Car_01_InteriorGlass_OneSided",
        "/CarPlugin/StaticMeshes/Cars/REDEFINED/GermanCompact/Materials/MI_GermanCompact_Glass.MI_GermanCompact_Glass",
        "/CarPlugin/StaticMeshes/Cars/Twingo/Materials/M_TonoGogo_Glass.M_TonoGogo_Glass",
        "/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass.M_Car_01_InteriorGlass"
    })do
        local m=StaticFindObject(name)
        if v(m)then return m end
    end
end
local function other(c,n,key)
    local s
    if key=="Rear_glass" then s=c.CarGlassBack
    elseif key:match("^DoorGlass_")then
        local door=c["CarDoor"..key:sub(11,11)..key:sub(-1)].AttachedCarEquipableActor
        if v(door)then s=door.CarEquipableV2 end
    end
    local item=s and v(s) and s.AttachedCarEquipableActor or c
    if not v(item) then return end
    for _,raw in ipairs(item:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.StaticMeshComponent")))do
        local m=raw:get()
        if v(m) and v(m.StaticMesh) and m.StaticMesh:GetFullName():find("/Engine/Transient") and m:GetNumMaterials()==#n.slots then
            local q=m.RelativeLocation
            if item~=c or math.abs(q.X-n.x)+math.abs(q.Y-n.y)+math.abs(q.Z-n.z)<.1 then
                local b=m.StaticMesh:GetBoundingBox()
                if b.Max.Z-b.Min.Z>5 and (item~=c or m:GetMaterial(0):GetFullName():find("Glass") or key=="Sunroof")then return {item=item,mesh=m,node=n} end
            end
        end
    end
end
function G.attach(root,r)
    if r.model=="Matiz_game" then return require("pane_finish").attach(root,r)end
    if r.model=="LC200_game" or r.model=="Priora_game" then return function()end end
    if r.inner then return r.inner.update end
    local mat=assert(source(),"no window material")
    local cfg=assert(loadfile(root.."Cars/InnerGlass.lua","t",{}))()
    local main=assert(loadfile(root.."Cars/"..r.model..".lua","t",{}))()
    local nodes={}
    for _,n in ipairs(main.nodes)do n.x=n.x+r.origin.X;n.z=n.z+r.origin.Z;nodes[n.name]=n end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local panes={}
    for _,q in ipairs(cfg.nodes)do
        local model,key=q.name:match("^([%w]+)_(.+)$")
        if model.."_game"==r.model then
            local a=r.parts[key] or (nodes[key] and other(r.base or r.car,nodes[key],key))
            if a and v(a.mesh) and v(a.item) then
                local m=a.item:AddComponentByClass(sc,true,tm,false)
                m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
                local geom=asset:LoadStaticMesh(q.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
                assert(v(geom) and m:SetStaticMesh(geom))
                assert(m:K2_AttachToComponent(a.mesh,FName("None"),0,0,0,false))
                m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=0,Roll=0},false,{},true)
                m:SetMaterial(0,mat)
                panes[#panes+1]={m,a.mesh,key}
            else log(r.model.." no "..key) end
        end
    end
    local function update()
        for _,k in ipairs(panes)do
            if v(k[1])then
                local on=v(k[2]) and k[2]:IsVisible() and not k[2].bHiddenInGame
                if k[1]:IsVisible()~=on then k[1]:SetVisibility(on,false)end
            end
        end
    end
    log(r.model.." "..#panes.." "..mat:GetFName():ToString())
    r.inner={panes=panes,update=update}
    return update
end
function G.test(root,pc,r,live,rigs)
    for k,q in pairs(rigs)do
        local ok,fn=pcall(G.attach,root,q)
        if ok then live.updates["glass_"..k]=fn else log(k.." "..tostring(fn))end
    end
end
return G
