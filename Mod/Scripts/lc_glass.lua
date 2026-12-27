-- LC200, GLB axes and guide geometry measured on LC200_game. Install after
-- vehicle.update, innerglass and glassguard. Reuse each DBH part and guard.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function idle()end
local positions={"FL","FR","RL","RR"}
local function conceal(state,r)
    -- LC200_game already contains both windings. Discard the old inner
    -- overlay visually without deleting any component the live code owns.
    if not r.inner or state.old==r.inner then return end
    for _,q in ipairs(r.inner.panes or {})do
        if v(q[1]) and not same(q[1],q[2]) then
            q[1]:SetHiddenInGame(true,false)
            q[1]:SetCastShadow(false)
        end
    end
    state.old=r.inner
end
local function clear(r)
    local src=StaticFindObject("/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass_OneSided.M_Car_01_InteriorGlass_OneSided")
    if not v(src) then return 0 end
    local verified=0
    local opacity={Glass_Door_FL=.093,Glass_Door_FR=.093,Glass_Door_RL=.115,Glass_Door_RR=.115,
        Windshield=.064,HatchGlass=.105,QuarterGlass_L=.125,QuarterGlass_R=.125,Sunroof=.15}
    for key,alpha in pairs(opacity) do
        local p=r.parts[key]
        if p and v(p.mesh) then
            local index=key=="Sunroof" and 2 or 0
            local m=p.mesh:CreateDynamicMaterialInstance(index,src,FName("None"))
            if v(m) then
                for k,s in pairs({Opacity=alpha,Opacity_01=.11,Opacity_02=.25,Reflectivty=.36,
                    BaseColorAmount=.022,NormalIntensity=0,NormalScale=0,TextureTile=0,Refraction=1,
                    Specular=.73,Roughness=.08,["Fresnel Power"]=4}) do
                    m:SetScalarParameterValue(FName(k),s)
                end
                m:SetVectorParameterValue(FName("DirtColor"),{R=.04,G=.05,B=.06,A=0})
                if key~="Sunroof" then p.mesh:SetCastShadow(false) end
                if math.abs(m:K2_GetScalarParameterValue(FName("Opacity"))-alpha)<.001 then verified=verified+1 end
            end
        end
    end
    return verified
end
-- Extend the sash to the true glass surface within each oriented band.
-- Weather and visibility share a single query volume. The upper boundary
-- follows the cut edge and the lower boundary remains fixed in its seal.
local function resize(key,e,top)
    local screen=key=="Windshield"
    local hatch=key=="HatchGlass"
    local quarter=key:find("QuarterGlass")
    local front=key:find("Glass_Door_F")
    for i,b in ipairs(e.bands) do
        local box=e.boxes[i]
        if v(box) then
            local reach=front and ({.55,1.15,2.4,5.4,7.1})[i] or (quarter and i==1 and 9.5 or .75)
            local extra=screen and 2.8 or (quarter and 2.5 or 1.65)
            local lower=-b[5]-extra
            local upper=b[5]+reach
            if top then upper=math.min(upper,(top-b[3])/b[15]) end
            if not e.live or upper-lower<.4 then
                box:SetCollisionEnabled(0)
            else
                local dy=.5*(upper+lower)
                local dz=hatch and 1.4 or 0
                local depth=screen and 4 or (hatch and 4.5 or 1.65)
                box:K2_SetRelativeLocation(vec(b[1]+dy*b[13]+dz*b[7],b[2]+dy*b[14]+dz*b[8],b[3]+dy*b[15]+dz*b[9]),false,{},true)
                box:SetBoxExtent(vec(b[4]+.42,.5*(upper-lower),depth),false)
                box:SetCollisionEnabled(1)
            end
        end
    end
end
function M.attach(root,r)
    if r.model~="LC200_game" then return idle end
    if r.lcGlass then return r.lcGlass.update end
    local state={travel=34.55,panes={},weather={},boxes=0}
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset,cache=nil,{}
    local function mesh(id)
        if not v(cache[id]) then
            if not v(asset) then
                asset=lib:glTFLoadAssetFromFilename(root.."Cars/LC200Windows.glb",false,{SceneScale=100,bAllowExternalFiles=false})
                assert(v(asset),"LC200Windows.glb")
            end
            cache[id]=asset:LoadStaticMesh(id,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
            assert(v(cache[id]),"LC200 window "..id)
        end
        return cache[id]
    end
    state.verified=clear(r)
    if state.verified>0 then conceal(state,r) end
    local count=0
    for i,k in ipairs(positions) do
        local key="Glass_Door_"..k
        local d,w=r.parts["Door_"..k],r.parts[key]
        if d and w and v(w.mesh) and v(w.mesh.StaticMesh) then
            local base=48*(i-1)
            cache[base]=w.mesh.StaticMesh
            state.panes[k]={key=key,door=d,w=w,base=base,mat=w.mesh:GetMaterial(0),
                high=i<=2 and 62.8612 or 64.3044,low=i<=2 and 12.1274 or 15.7804}
            count=count+1
        end
    end
    local function update()
        if state.verified>0 then conceal(state,r) end
        for _,t in pairs(state.panes) do
            local d,w=t.door,t.w
            local m,o=w.mesh,w.item
            local installed=v(m) and v(o) and v(o.RootMeshComponent) and v(d.item) and v(d.mesh)
                and v(d.item.CarEquipableV2) and same(d.item.CarEquipableV2.AttachedCarEquipableActor,o) or false
            local travel=installed and math.max(0,-o.RootMeshComponent.RelativeLocation.Z) or 0
            local step=math.min(48,math.floor(travel*48/state.travel+.5))
            if v(m) and v(o) and v(o.RootMeshComponent) then
                local parent=installed and d.mesh or o.RootMeshComponent
                local pt=m.RelativeLocation
                local rotated=installed and math.abs(m.RelativeRotation.Yaw)>.05
                if t.installed~=installed or not same(m:GetAttachParent(),parent) or rotated
                    or math.abs(pt.X)+math.abs(pt.Y)+math.abs(pt.Z)>.01 then
                    if not same(m:GetAttachParent(),parent) then
                        assert(m:K2_AttachToComponent(parent,FName("None"),0,0,0,false))
                    end
                    m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=installed and 0 or -90,Roll=0},false,{},true)
                    m:SetWorldScale3D(vec(1,1,1))
                end
                if step~=t.step or t.installed~=installed then
                    if step<48 then
                        local nextMesh=mesh(t.base+step)
                        if not same(m.StaticMesh,nextMesh) then assert(m:SetStaticMesh(nextMesh)) end
                        if v(t.mat) then m:SetMaterial(0,t.mat) end
                    end
                    m:SetVisibility(step<48,false)
                elseif step==48 and m:IsVisible() then m:SetVisibility(false,false) end
            end
            t.step,t.installed=step,installed
            t.top=installed and step<48 and t.high-(t.high-t.low)*step/48 or -100
        end
        for key,e in pairs(r.glassData or {}) do
            local w=state.weather[key]
            if not w or w.guard~=e then
                w={guard=e};state.weather[key]=w
                for _,box in ipairs(e.boxes) do
                    if v(box) then
                        box:SetCollisionResponseToChannel(18,2)
                        state.boxes=state.boxes+1
                    end
                end
            end
            local slider=e.slider and state.panes[key:sub(-2)]
            local top=slider and slider.top or nil
            if w.top~=top or w.live~=e.live or w.down~=e.down then
                resize(key,e,top)
                w.top,w.live,w.down=top,e.live,e.down
            end
        end
    end
    state.update=update
    r.lcGlass=state
    r.tracks,r.trackUpdate=state.panes,update
    r.weatherChannel=18
    update()
    print(("[LC-glass] tracks=%d clear=%d weather=%d\n"):format(count,state.verified,state.boxes))
    return update
end
return M
