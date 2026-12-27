-- Oxide follows independent DBH part condition. The base livery, polish and
-- metallic parameters are sampled, never written. Geometry has no collision.
local M={}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function tm()return {Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}end
local function log(s)print("[LC-rust] "..s.."\n")end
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
        model(135,sign*96.0,98,41,3.8,11)
        model(96.5,sign*95,71,5,3.3,17)
        model(118,sign*87,113.5,25,4,3.7)
        model(-144,sign*95.7,106,14,4.1,14.7)
        model(-168,sign*96.3,108,8.5,3.8,15.2)
        model(-205,sign*93.9,106,6,3.6,15)
        model(-217,sign*90.4,111,5,3.4,12)
        model(-188,sign*95.7,117.7,10,2.7,6.1)
        if sign<0 then model(-187.5,-95.7,100,10.2,3.9,10)end
        model(-201,sign*80.3,141,7,3.8,13.8)
        model(-202,sign*74,163,6.4,3.1,8.8)
        model(-12,sign*92.4,38.5,89,3.8,3.4)
    end
    -- Roof samples already include the VehicleMesh origin.
    local roof=r.roofData or assert(loadfile(root.."Cars/roof_surface.lua","t",{}))()[r.model]
    for _,q in ipairs(roof.boxes)do box(q[1],q[2],q[3],q[4],q[5],q[6]+.38)end
    local geo=data:LoadStaticMesh(body.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions=boxes})
    assert(v(geo) and v(geo.BodySetup) and #geo.BodySetup.AggGeom.BoxElems==#boxes,"LC shell selection")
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
        local front=q.name:sub(-2,-2)=="F"
        strip(front and 31 or -61,sign*96,78,front and 50 or 32,2.9,30)
        strip(front and 30 or -74,sign*92.7,112,front and 48 or 45,3.7,6)
        if not front then strip(-108,sign*95.4,99,13,3.8,8.5)end
    elseif q.name=="Hood" then
        strip(129,0,122,22,72,3.8)
        strip(169,0,118.6,18,72,3.8)
        strip(202,0,113.6,15,62,4.7)
    elseif q.name=="Hatch" then
        strip(-250.2,0,77.3,3,69,7)
        strip(-250.9,0,113.5,3.2,42.7,12.7)
        for s=-1,1,2 do strip(-250.3,47*s,91.2,2.6,19,6) end
    elseif q.name=="Bumper_F" then
        strip(239.4,0,47,3.2,55,8)
        for s=-1,1,2 do strip(225,67*s,52,5,11,13) end
    elseif q.name=="Bumper_R" then
        strip(-256,0,56,4.7,63,9.3)
        for s=-1,1,2 do strip(-247,74*s,58,5.6,10,14) end
    end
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
function M.attach(root,r)
    if r.model~="LC200_game"then return function()end end
    if r.lcRust then return r.lcRust end
    local cfg=assert(loadfile(root.."Cars/LC200Wear.lua","t",{}))()
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(data),"LC200Wear.glb")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local mat=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local helper=require("UEHelpers")
    local surfaces={}
    for _,n in ipairs(cfg.nodes)do
        local p=r.parts[n.name]
        if p and p.node and v(p.mesh) and v(p.item)then
            local paint
            for i,k in ipairs(p.node.slots)do if k==2 then paint=i-1;break end end
            if paint then
                local owner=p.item
                local q={item=owner,src=p.mesh,node=p.node,name=n.name,idx=paint,mats={},contacts={}}
                if n.name=="Body"then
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
    local function update(force)
        ticks=ticks+1
        if not force and ticks%3~=1 then return end
        local pc=helper.GetPlayerController()
        local hand=v(pc) and pc.ItemBaseInHand
        local brush=v(hand) and hand:GetClass():GetFName():ToString():find("RustBrush",1,true)~=nil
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
    r.lcRust,r.lcRustSurfaces=update,surfaces
    return update
end
return M

