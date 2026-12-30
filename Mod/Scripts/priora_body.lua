-- Oxide follows independent DBH part condition. The base livery, polish and
-- metallic parameters are sampled, never written. Geometry has no collision.
local M={}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function tm()return {Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}end
local function log(s)print("[Priora-body] "..s.."\n")end
local function clamp(t)return math.max(0,math.min(1,t))end
local function wear(owner)
    local dyn=owner.MaterialDynComponent
    if not v(dyn) then return 0 end
    local level=0
    dyn.ListDynParam:ForEach(function(_,entry)
        local e=entry:get()
        if e.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()=="Rust and wear" then
            level=clamp(e.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81)
        end
    end)
    return level
end
local function query(m,typ)
    m:SetGenerateOverlapEvents(false)
    m:SetCollisionEnabled(0)
    m:SetCollisionObjectType(typ)
    m:SetCollisionResponseToAllChannels(0)
    m:SetCollisionResponseToChannel(3,2)
    m:SetCollisionResponseToChannel(16,2)
end
local function shell(root,r,data,body,sc)
    if v(r.surfaceMesh) then return end
    local car=r.base or r.car
    local origin=r.origin
    local boxes={}
    local function box(x,y,z,a,b,h)
        boxes[#boxes+1]={Min=vec(x-a,y-b,z-h),Max=vec(x+a,y+b,z+h),IsValid=true}
    end
    local function model(x,y,z,a,b,h)
        box(x+origin.X,y+origin.Y,z+origin.Z,a,b,h)
    end
    -- Fixed sheet only. Leave door openings, lamps, fuel neck and wheel wells free.
    for sign=-1,1,2 do
        model(129,sign*81.6,74,37,3.8,9)
        model(91,sign*80,48,5,3.8,19)
        model(170,sign*78.5,67,7,3.9,9)
        model(-118,sign*78.6,88,18,3.8,6)
        model(-124,sign*80.3,67,19,3.4,6)
        if sign<0 then model(-147,sign*77.2,79,10,3.4,13) end
        model(-167,sign*74.6,78,12,3.6,11)
        -- Narrow C-pillars between the fixed quarter and the back window.
        model(-108,sign*53.2,128,4.0,2.2,2.2)
        model(-120,sign*57.5,119,4.5,2.8,3.5)
        model(-131,sign*61.5,110,4.5,2.9,3.8)
        model(-141,sign*64,102,5.0,3.0,2.6)
        model(0,sign*76.5,24,73,3.0,2.4)
    end
    local roof=r.roofData or assert(loadfile(root.."Cars/roof_surface.lua","t",{}))()[r.model]
    for _,q in ipairs(roof.boxes)do box(q[1],q[2],q[3],q[4],q[5],q[6]+.38)end
    local geo=data:LoadStaticMesh(body.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions=boxes})
    assert(v(geo) and v(geo.BodySetup) and #geo.BodySetup.AggGeom.BoxElems==#boxes,"Priora shell selection")
    -- Always allocate a dedicated query component. AVS may not have StaticMesh_0.
    local m=car:AddComponentByClass(sc,true,tm(),false)
    assert(v(m));m:SetMobility(2);query(m,1)
    assert(m:K2_AttachToComponent(car.VehicleMesh,FName("None"),0,0,0,false))
    m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Yaw=0,Pitch=0,Roll=0},false,{},true)
    assert(m:SetStaticMesh(geo))
    m:SetHiddenInGame(true,false);m:SetVisibility(false,false)
    m:SetCollisionEnabled(1)
    r.surfaceMesh=m
    log(("body picker %d boxes, pawn=%d"):format(#boxes,m:GetCollisionResponseToChannel(2)))
end
-- Brush-only contact strips. Flat body targets cannot track hinged items.
local function contact(q,box,r)
    local function strip(x,y,z,a,b,c)
        local m=q.item:AddComponentByClass(box,true,tm(),false)
        assert(v(m));query(m,16)
        assert(m:K2_AttachToComponent(q.src,FName("None"),0,0,0,false))
        local n=q.node
        m:K2_SetRelativeLocationAndRotation(vec(n.y-y-r.origin.Y,x+r.origin.X-n.x,z+r.origin.Z-n.z),
            {Yaw=0,Pitch=0,Roll=0},false,{},true)
        m:SetBoxExtent(vec(b,a,c),false)
        q.contacts[#q.contacts+1]=m
    end
    if q.name:match("^Door_")then
        local sign=q.name:sub(-1)=="L" and -1 or 1
        local front=q.name:match("^Door_Front")
        strip(front and 30 or -53,sign*81.4,58,front and 45 or 26,3.0,27)
        strip(front and 31 or -61,sign*77.7,89,front and 45 or 38,3.8,5)
        if not front then strip(-94,sign*79.7,79,9,3.4,7) end
    elseif q.name=="Hood" then
        strip(112,0,92,16,63,3.2)
        strip(146,0,88,17,62,3.6)
        strip(176,0,81,13,51,3.7)
        strip(194,0,74,5,36,3.6)
    elseif q.name=="Trunk" then
        strip(-173,0,96.5,19,51,2.8)
        strip(-201,0,78,4,46,15)
    elseif q.name=="Bumper_Front" then
        strip(209.8,0,42,4,49,10)
        for s=-1,1,2 do strip(197,63*s,42,6,9,10) end
    elseif q.name=="Bumper_Rear" then
        strip(-209,0,46,4.7,56,11.3)
        for s=-1,1,2 do strip(-191,69*s,48,12,5,9) end
    elseif q.name=="FuelDoor" then
        strip(-144.4,78.0,72.9,6.6,1.5,4.5)
    end
end
local function painting(pc)
    local hand=v(pc)and pc.ItemBaseInHand
    if not v(hand)then return false end
    local name=hand:GetClass():GetFName():ToString():lower()
    return not not (name:find("rustbrush",1,true)or name:find("spray",1,true)or
        name:find("paint",1,true)or name:find("aerosol",1,true))
end
-- Use the same panel targets on the guest. The targets are query-only
-- children of the actual item, so DBH still owns the spray and its cost.
function M.peer(root,r)
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local contacts={}
    local function clear(list)
        for _,m in ipairs(list)do
            if v(m)then m:SetCollisionEnabled(0);m:K2_DestroyComponent(m)end
        end
    end
    local function close()
        for name,q in pairs(contacts)do clear(q.contacts);contacts[name]=nil end
        if v(r.surfaceMesh)then clear({r.surfaceMesh});r.surfaceMesh=nil end
    end
    local function refresh(pc)
        if not painting(pc) or not v(r.car) or not v(pc.PlayerCameraManager) or
            not require("coop_id").near(pc.PlayerCameraManager:GetCameraLocation(),r.car:K2_GetActorLocation(),600)then
            if v(r.surfaceMesh)or next(contacts)then close()end
            return
        end
        if not v(r.surfaceMesh)then
            local cfg=assert(loadfile(root.."Cars/PrioraWear.lua","t",{}))()
            local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
            local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
            for _,n in ipairs(cfg.nodes)do
                if n.name=="Chassis"then shell(root,r,data,n,sc);break end
            end
        end
        for name,q in pairs(contacts)do
            if r.parts[name]~=q.part or not v(q.src)then clear(q.contacts);contacts[name]=nil end
        end
        for name,p in pairs(r.parts)do
            if not contacts[name]and p.slot and v(p.mesh)and v(p.item)and
                (name:match("^Door_") or name:match("^Bumper_")or name=="Hood" or name=="Trunk")then
                local q={part=p,src=p.mesh,item=p.item,node=p.node,name=name,contacts={}}
                contacts[name]=q
                contact(q,box,r)
                for _,b in ipairs(q.contacts)do b:SetCollisionEnabled(1)end
            end
        end
    end
    return refresh,close
end
-- Isocontours were cut through triangle interiors in one continuous model-space
-- field. The oxidized perimeter vanishes before the pitted core as wear drops.
local bands={
    {.54,.4,.32,.201,.105,.047},
    {.38,.44,.60,.245,.097,.032},
    {.23,.43,.81,.21,.066,.015},
    {.12,.36,.91,.135,.039,.012},
    {.045,.30,.96,.084,.023,.009},
    {.008,.23,.99,.051,.014,.006}
}
local function repaint(q,amount,base,rough,metal)
    for _,entry in ipairs(q.mats)do
        local a,d=entry[1],entry[2]
        if v(a)then
            local t=clamp((amount-d[1])/d[2])
            local weight=t*t*(3-2*t)*d[3]
            local function mix(x,y)return x+(y-x)*weight end
            a:SetVectorParameterValue(FName("Base Color"),{R=mix(base.R,d[4]),G=mix(base.G,d[5]),B=mix(base.B,d[6]),A=1})
            a:SetScalarParameterValue(FName("Roughness"),mix(rough,math.max(rough,.94)))
            a:SetScalarParameterValue(FName("Metallic"),mix(metal,.018))
        end
    end
end
local function rgb(r,g,b)return {R=r,G=g,B=b,A=1}end
local function lens(p,index,src,opacity)
    if not v(src) then return 0 end
    local m=p.mesh:CreateDynamicMaterialInstance(index,src,FName("None"))
    if not v(m) then return 0 end
    for name,value in pairs({Opacity=opacity,Opacity_01=.12,Opacity_02=.28,Reflectivty=.44,
        BaseColorAmount=.022,NormalIntensity=0,NormalScale=0,TextureTile=0,Refraction=1,
        Specular=.70,Roughness=.095,["Fresnel Power"]=4}) do
        m:SetScalarParameterValue(FName(name),value)
    end
    m:SetVectorParameterValue(FName("DirtColor"),{R=.045,G=.05,B=.06,A=0})
    return 1
end
-- Decorative meshes stay with the native lamp part. The actual beams and
-- run/stop/turn emitters remain owned by optics.lua and indicators.lua.
local function lights(root,r,sc,mat,lib)
    local src=StaticFindObject("/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass_OneSided.M_Car_01_InteriorGlass_OneSided")
    local cfg=assert(loadfile(root.."Cars/PrioraBody.lua","t",{}))()
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(data),"PrioraBody")
    local extra={}
    for _,n in ipairs(cfg.nodes)do
        local p=r.parts[n.name]
        if p and v(p.mesh) and v(p.item)then
            local geo=data:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
            assert(v(geo))
            local m=p.item:AddComponentByClass(sc,true,tm(),false)
            m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false);m:SetCastShadow(false)
            assert(m:SetStaticMesh(geo))
            assert(m:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
            m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Yaw=0,Pitch=0,Roll=0},false,{},true)
            for i,k in ipairs(n.slots)do
                local c=cfg.palette[k]
                local mid=m:CreateDynamicMaterialInstance(i-1,mat,FName("None"))
                mid:SetVectorParameterValue(FName("Base Color"),rgb(c[1],c[2],c[3]))
                mid:SetScalarParameterValue(FName("Roughness"),k==1 and .57 or .19)
                mid:SetScalarParameterValue(FName("Metallic"),k==1 and .02 or .56)
            end
            extra[n.name]=m
        end
    end
    local count=0
    for _,name in ipairs({"Headlamp_L","Headlamp_R","Taillight_L","Taillight_R"})do
        local p=r.parts[name]
        if p and v(p.mesh) and v(p.item)then
            local slot=p.slot and r.car[p.slot]
            if v(slot) then slot.CanBeRemoved=true end
            local m=p.mesh
            if name:find("^Headlamp") then lens(p,0,src,.095)
            else
                local a=m:GetMaterial(1)
                if v(a) then
                    a:SetVectorParameterValue(FName("Base Color"),rgb(.29,.0035,.006))
                    a:SetScalarParameterValue(FName("Roughness"),.175)
                    a:SetScalarParameterValue(FName("Metallic"),.17)
                end
            end
            if m:GetCollisionEnabled()==1 then count=count+1 end
        end
    end
    r.prioraTrim=extra
    log("four lamp queries="..count)
end
function M.attach(root,r)
    if r.model~="Priora_game"then return function()end end
    if r.prioraBody then return r.prioraBody end
    local cfg=assert(loadfile(root.."Cars/PrioraWear.lua","t",{}))()
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(data),"PrioraWear.glb")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local mat=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local helper=require("UEHelpers")
    local ok,err=pcall(lights,root,r,sc,mat,lib)
    if not ok then log("trim "..tostring(err)) end
    local surfaces={}
    for _,n in ipairs(cfg.nodes)do
        local p=r.parts[n.name]
        if p and p.node and v(p.mesh) and v(p.item)then
            local paint
            for i,k in ipairs(p.node.slots)do if k==1 then paint=i-1;break end end
            if paint then
                local owner=p.item
                local q={item=owner,src=p.mesh,node=p.node,name=n.name,idx=paint,mats={},contacts={}}
                if n.name=="Chassis"then
                    local ok,e=pcall(shell,root,r,data,n,sc)
                    if not ok then log("body picker "..tostring(e))end
                else contact(q,box,r) end
                local m=owner:AddComponentByClass(sc,true,tm(),false)
                assert(v(m));m:SetMobility(2);m:SetGenerateOverlapEvents(false);m:SetCollisionEnabled(0);m:SetVisibility(false,false);m:SetCastShadow(false)
                local geo=data:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
                assert(v(geo) and m:SetStaticMesh(geo))
                assert(m:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
                m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=0,Roll=0},false,{},true)
                m:SetRelativeScale3D(vec(1,1,1))
                q.m=m
                for i,k in ipairs(n.slots)do
                    local a=m:CreateDynamicMaterialInstance(i-1,mat,FName("None"))
                    assert(v(a),"oxide material "..i)
                    q.mats[i]={a,bands[k]}
                end
                surfaces[#surfaces+1]=q
            end
        end
    end
    local ticks=0
    local distant=false
    local function update(force)
        ticks=ticks+1
        if not force and ticks%3~=1 then return end
        local pc=helper.GetPlayerController()
        local far=r.distanceLOD and r.distanceLOD.target==3 or false
        if far then
            if not distant then
                for _,q in pairs(surfaces) do
                    for _,b in ipairs(q.contacts) do if v(b) then b:SetCollisionEnabled(0)end end
                    if v(q.m) then q.m:SetVisibility(false,false) end
                    q.show=false;q.brush=false
                end
                distant=true
            end
            return
        end
        if distant then force=true;distant=false end
        local brush=painting(pc)
        for _,q in ipairs(surfaces)do
            if v(q.item) and v(q.src) and v(q.m) then
                local visible=q.src:IsVisible() and not q.src.bHiddenInGame
                local enabled=brush and visible
                if enabled~=q.brush then
                    for _,b in ipairs(q.contacts)do if v(b) then b:SetCollisionEnabled(enabled and 1 or 0)end end
                    q.brush=enabled
                end
                if force or brush or ticks%9==1 or not q.last then
                    local amount=math.floor(wear(q.item)*200+.5)/200
                    local base=q.src:GetMaterial(q.idx)
                    local show=amount>.04 and visible and v(base)
                    if show and base:GetClass():GetFName():ToString()=="MaterialInstanceDynamic"then
                        local color=base:K2_GetVectorParameterValue(FName("Base Color"))
                        local rough=base:K2_GetScalarParameterValue(FName("Roughness"))
                        local metal=base:K2_GetScalarParameterValue(FName("Metallic"))
                        local signature=("%.4f %.4f %.4f %.4f %.4f %.4f"):format(amount,color.R,color.G,color.B,rough,metal)
                        if signature~=q.last then repaint(q,amount,color,rough,metal);q.last=signature end
                    else show=false;q.last="clean" end
                    if not q.level or (brush and math.abs(q.level-amount)>.08) then
                        log(("%s wear %.4f -> %.4f"):format(q.name,q.level or amount,amount))
                    end
                    q.level=amount
                    if show~=q.show or q.m:IsVisible()~=show then q.m:SetVisibility(show,false);q.show=show end
                end
            end
        end
    end
    log("painted surfaces "..#surfaces)
    r.prioraBody,r.prioraBodySurfaces=update,surfaces
    update(true)
    return update
end
return M



