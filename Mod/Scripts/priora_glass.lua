-- Cut panes in the original window's local frame. Both windings share one
-- one-sided material. No second layer of dark glass and no panel below the sill.
local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function resize(key,e,top)
    local windshield=key=="Windshield"
    local rear=key=="Rear_glass"
    local quarter=key:find("QuarterGlass")
    local front=key:find("DoorGlass_Front")
    for i,b in ipairs(e.bands)do
        local box=e.boxes[i]
        if v(box)then
            local extra=front and ({1.2,1.3,2.1,5.4,6.6})[i] or (quarter and 4.8 or (e.slider and i==1 and 10.95 or 1.2))
            local lo=-b[5]-(quarter and 5.2 or (windshield and 2.4 or 1.8))
            local hi=b[5]+extra
            if top then hi=math.min(hi,(top-b[3])/b[15])end
            if not e.live or hi-lo<.25 then box:SetCollisionEnabled(0)
            else
                local y=.5*(hi+lo)
                box:K2_SetRelativeLocation(vec(b[1]+y*b[13],b[2]+y*b[14],b[3]+y*b[15]),false,{},true)
                box:SetBoxExtent(vec(b[4]+.40,.5*(hi-lo),windshield and 5.3 or (rear and 3.2 or 1.58)),false)
                box:SetCollisionEnabled(1)
            end
        end
    end
end
local function shade(m,src,opacity)
    local mid=m:CreateDynamicMaterialInstance(0,src,FName("None"))
    assert(v(mid),"no glass colour")
    for k,s in pairs({Opacity=opacity,Opacity_01=.11,Opacity_02=.25,Reflectivty=.36,BaseColorAmount=.022,
        NormalIntensity=0,NormalScale=0,TextureTile=0,Refraction=1,Specular=.73,Roughness=.08,["Fresnel Power"]=4}) do
        mid:SetScalarParameterValue(FName(k),s)
    end
    mid:SetVectorParameterValue(FName("DirtColor"),{R=.04,G=.05,B=.06,A=0})
    m:SetCastShadow(false)
    return mid
end
local function surfaces(root)
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local src=StaticFindObject("/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass_OneSided.M_Car_01_InteriorGlass_OneSided")
    assert(v(src),"one-sided glass unavailable")
    local file=root.."Cars/PrioraWindows.glb"
    local asset,cache=nil,{}
    local function mesh(i)
        if not v(cache[i])then
            if not v(asset)then asset=lib:glTFLoadAssetFromFilename(file,false,{SceneScale=100,bAllowExternalFiles=false})end
            assert(v(asset),"PrioraWindows.glb")
            cache[i]=asset:LoadStaticMesh(i,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
            assert(v(cache[i]),"glass step "..i)
        end
        return cache[i]
    end
    return mesh,src
end
-- Fixed panes use the same cut geometry and one-sided shader as the host.
-- Refit only when a pane or its attachment changes. Never touch stock glass.
function M.peer(root,r)
    local mesh,src=surfaces(root)
    return function()
        for i,key in ipairs({"Windshield","Rear_glass","QuarterGlass_L","QuarterGlass_R"})do
            local p=r.parts[key]
            if p and v(p.mesh) then
                local m=p.mesh
                if not p.fixedPane or not same(m:GetAttachParent(),r.car.VehicleMesh)then
                    if not p.fixedPane then
                        assert(m:SetStaticMesh(mesh(191+i)),key)
                        p.fixedPane=shade(m,src,i==1 and .063 or .12)
                    end
                    local n=p.node
                    assert(m:K2_AttachToComponent(r.car.VehicleMesh,FName("None"),0,0,0,false))
                    m:K2_SetRelativeLocationAndRotation(vec(n.x,n.y,n.z),{Pitch=0,Yaw=-90,Roll=0},false,{},true)
                    m:SetRelativeScale3D(vec(1,1,1))
                end
            end
        end
    end
end
function M.attach(root,r)
    if r.prioraGlass then return r.prioraGlass.update end
    local mesh,src=surfaces(root)
    local state={tracks={},weather={},travel=34.55,verified=0,boxes=0}
    local function install(key,idx,tint)
        local w=r.parts[key]
        if not w or not v(w.mesh)then return end
        local m=w.mesh
        assert(m:SetStaticMesh(mesh(idx)),key)
        local mat=shade(m,src,tint)
        if math.abs(mat:K2_GetScalarParameterValue(FName("Opacity"))-tint)<.001 then state.verified=state.verified+1 end
        for _,q in ipairs(r.inner and r.inner.panes or {})do
            if q[3]==key and v(q[1]) and not same(q[1],m) then
                q[1]:SetHiddenInGame(true,false)
                q[1]:SetCastShadow(false)
            end
        end
        return w,mat
    end
    for i,tag in ipairs({"Front_L","Front_R","Rear_L","Rear_R"})do
        local key="DoorGlass_"..tag
        local idx=48*(i-1)
        local w,mat=install(key,idx,i<=2 and .092 or .119)
        local d=r.parts["Door_"..tag]
        if w and d then
            local a,b=w.node,d.node
            state.tracks[key]={d=d,w=w,offset=vec(b.y-a.y,a.x-b.x,a.z-b.z),mat=mat,idx=idx,
                low=i<=2 and .2691 or 2.7844,high=i<=2 and 39.3015 or 39.4407}
        end
    end
    for i,key in ipairs({"Windshield","Rear_glass","QuarterGlass_L","QuarterGlass_R"})do
        install(key,191+i,i==1 and .063 or .12)
    end
    for _,m in ipairs(r.roofData and r.roofData.layers or {})do
        if v(m)then m:SetCollisionResponseToChannel(18,2)end
    end
    r.weatherChannel=18
    r.tracks=state.tracks
    local function update()
        for key,t in pairs(state.tracks)do
            local d,w=t.d,t.w
            local m,o=w.mesh,w.item
            local installed=v(m) and v(o) and v(o.RootMeshComponent) and v(d.item) and v(d.mesh) and
                v(d.item.CarEquipableV2) and same(d.item.CarEquipableV2.AttachedCarEquipableActor,o) or false
            local travel=installed and math.max(0,-o.RootMeshComponent.RelativeLocation.Z) or 0
            local step=math.min(48,math.floor(travel*48/state.travel+.5))
            if v(m) and v(o) and v(o.RootMeshComponent)then
                -- vehicle.update attaches the graphic to the correct parent;
                -- undo the stock linear slide on each travel sample.
                if installed and (travel~=t.travel or not t.installed or not same(m:GetAttachParent(),d.mesh))then
                    if not same(m:GetAttachParent(),d.mesh) then
                        assert(m:K2_AttachToComponent(d.mesh,FName("None"),0,0,0,false))
                    end
                    m:K2_SetRelativeLocationAndRotation(t.offset,{Pitch=0,Yaw=0,Roll=0},false,{},true)
                    m:SetWorldScale3D(vec(1,1,1))
                end
                if t.step~=step or t.installed~=installed then
                    if step<48 then
                        local next=mesh(t.idx+step)
                        if not same(m.StaticMesh,next)then assert(m:SetStaticMesh(next))end
                        if v(t.mat)then m:SetMaterial(0,t.mat)end
                    end
                    m:SetVisibility(step<48,false)
                end
            end
            t.step,t.installed,t.travel=step,installed,travel
            t.top=installed and step<48 and t.high-(t.high-t.low)*step/48 or -100
        end
        for key,e in pairs(r.glassData or {})do
            local q=state.weather[key]
            if not q or q.guard~=e then
                q={guard=e};state.weather[key]=q
                for _,b in ipairs(e.boxes)do
                    if v(b)then b:SetCollisionResponseToChannel(18,2);state.boxes=state.boxes+1 end
                end
            end
            local track=state.tracks[key]
            local top=track and track.top or nil
            if q.top~=top or q.live~=e.live or q.down~=e.down then
                resize(key,e,top)
                q.top,q.live,q.down=top,e.live,e.down
            end
        end
    end
    state.update=update
    r.prioraGlass=state
    update()
    print(("[Priora-glass] surfaces=%d wet boxes=%d\n"):format(state.verified,state.boxes))
    return update
end
return M
