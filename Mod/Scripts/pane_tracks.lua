-- The curved guide is fixed to the door. Only the portion above the seal is drawn.
local P={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function resize(e,top)
    if not e then return end
    for i,b in ipairs(e.bands)do
        local box=e.boxes[i]
        if v(box) then
            local trim=math.max(0,(b[3]+b[5]*b[15]-top)/(2*b[15]))
            if trim>=b[5]-.25 then box:SetCollisionEnabled(0)
            else
                box:K2_SetRelativeLocation(vec(b[1]-trim*b[13],b[2]-trim*b[14],b[3]-trim*b[15]),false,{},true)
                box:SetBoxExtent(vec(b[4],b[5]-trim,b[6]),false)
                box:SetCollisionEnabled(1)
            end
        end
    end
end
function P.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.trackUpdate then return r.trackUpdate end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset,cache=nil,{}
    local function mesh(id)
        if not v(cache[id])then
            if not v(asset)then
                asset=lib:glTFLoadAssetFromFilename(root.."Cars/MatizWindows.glb",false,{SceneScale=100,bAllowExternalFiles=false})
                assert(v(asset),"MatizWindows missing")
            end
            cache[id]=asset:LoadStaticMesh(id,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
            assert(v(cache[id]),"window mesh "..id)
        end
        return cache[id]
    end
    local panes={}
    for i,k in ipairs({"FL","FR","RL","RR"})do
        local key="Glass_Door_"..k
        local d,w=r.parts["Door_"..k],r.parts[key]
        if d and w and v(w.mesh)then
            local base=48*(i-1)
            cache[base]=w.mesh.StaticMesh
            panes[k]={door=d,w=w,base=base,key=key,front=i<=2,mat=w.mesh:GetMaterial(0)}
        end
    end
    local function update()
        for k,t in pairs(panes)do
            local d,w=t.door,t.w
            local m,o=w.mesh,w.item
            if v(m) and v(o) and v(o.RootMeshComponent)then
                local installed=v(d.item) and v(d.mesh) and v(d.item.CarEquipableV2) and same(d.item.CarEquipableV2.AttachedCarEquipableActor,o)
                local a=installed and math.max(0,-o.RootMeshComponent.RelativeLocation.Z) or 0
                local step=math.min(48,math.floor(a*48/34.55+.5))
                local dest=installed and d.mesh or o.RootMeshComponent
                local changed=t.step~=step or t.installed~=installed
                if changed or not same(m:GetAttachParent(),dest) or (installed and math.abs(m.RelativeLocation.Z)>.01)then
                    if not same(m:GetAttachParent(),dest) then
                        assert(m:K2_AttachToComponent(dest,FName("None"),0,0,0,false))
                        m:SetWorldScale3D(vec(1,1,1))
                    end
                    m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=installed and 0 or -90,Roll=0},false,{},true)
                    if changed then
                        if step<48 and (step>0 or t.step)then
                            local sh=mesh(t.base+step)
                            if not same(m.StaticMesh,sh) then
                                assert(m:SetStaticMesh(sh))
                                if v(t.mat)then m:SetMaterial(0,t.mat)end
                            end
                        end
                        m:SetVisibility(step<48,false)
                        t.step,t.installed=step,installed
                    end
                end
                local guard=r.glassData and r.glassData[t.key]
                if guard and (changed or guard.down~=t.down or guard.live~=t.live)then
                    local top=(t.front and 60.196 or 60.314)-step/48*(t.front and 51.26 or 44.65)
                    resize(guard,installed and guard.live and step<48 and top or -100)
                    t.down,t.live=guard.down,guard.live
                end
            end
        end
    end
    r.trackUpdate,r.tracks=update,panes
    return update
end
function P.test(root,pc,r)
    if not r.trackUpdate then
        local update=P.attach(root,r)
        local old=r.glassguard
        r.glassguard=function()if old then old()end;update()end
    end
    r.trackUpdate()
    for k,t in pairs(r.tracks)do
        print(("[Pit-guide] %s step %s/48 installed=%s\n"):format(k,tostring(t.step),tostring(t.installed)))
    end
end
return P
