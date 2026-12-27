-- Merge contiguous roof bands into one query-only UE primitive. Pawn support,
-- the paint picker, and the physical chassis have their own geometry.
local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.build(root,c,boxes)
    local cooked={}
    for _,b in ipairs(boxes)do
        local a,z=math.rad(b[7]),math.rad(b[8])
        local cp,sp,cr,sr=math.abs(math.cos(a)),math.abs(math.sin(a)),math.abs(math.cos(z)),math.abs(math.sin(z))
        local dx=cp*b[4]+sp*(sr*b[5]+cr*b[6])
        local dy=cr*b[5]+sr*b[6]
        local dz=sp*b[4]+cp*(sr*b[5]+cr*b[6])
        cooked[#cooked+1]={Min=vec(b[1]-dx,b[2]-dy,b[3]-dz),Max=vec(b[1]+dx,b[2]+dy,b[3]+dz),IsValid=true}
    end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset=lib:glTFLoadAssetFromFilename(root.."Cars/MirrorFaces.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    local geo=asset:LoadStaticMesh(0,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions=cooked})
    assert(v(geo)and v(geo.BodySetup)and #geo.BodySetup.AggGeom.BoxElems==#boxes,"compound cook")
    local t={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local m=c:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),true,t,false)
    assert(v(m))
    m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
    m:SetVisibility(false,false);m:SetHiddenInGame(true,false);m:SetCastShadow(false)
    assert(m:K2_AttachToComponent(c.VehicleMesh,FName("None"),0,0,0,false))
    assert(m:SetStaticMesh(geo))
    m:SetCollisionObjectType(1);m:SetCollisionResponseToAllChannels(0)
    return m
end
function M.attach(root,r)
    if r.compactRoof or not r.roofData or not v(r.surfaceMesh)or not v(r.deck)then return end
    local data=r.roofData
    if #data.layers<2 then return end
    local old=data.layers
    local mask=old[1]
    for _,m in ipairs(old)do
        assert(v(m) and m:GetCollisionEnabled()==1 and m:GetCollisionResponseToChannel(2)==0,"separate support required")
    end
    local c=r.base or r.car
    local m=M.build(root,c,data.boxes)
    for i=0,31 do m:SetCollisionResponseToChannel(i,mask:GetCollisionResponseToChannel(i)) end
    m:SetCollisionResponseToChannel(2,0)
    m:SetCollisionResponseToChannel(3,0)
    m:SetCollisionResponseToChannel(18,2)
    m:SetCollisionEnabled(1)
    for _,o in ipairs(old)do o:SetCollisionEnabled(0)end
    data.layers={m}
    r.compactRoof={mesh=m,old=old}
    print(("[UE-roof] %s active %d -> 1 pawn=%d weather=%d\n"):format(r.model,#old,m:GetCollisionResponseToChannel(2),m:GetCollisionResponseToChannel(18)))
end
function M.test(root,pc,rigs)
    for name,r in pairs(rigs)do
        local ok,e=pcall(M.attach,root,r)
        if not ok then print("[UE-roof] "..name.." kept original "..tostring(e).."\n")end
    end
end
return M
