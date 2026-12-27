-- Body interaction belongs to the car, not to the render-only wear layers.
local B={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function B.attach(root,r)
    if r.model~="Matiz_game" or r.surfaceMesh then return function()end end
    local c=r.car
    local m=c.StaticMesh_0
    if not v(m) and r.base then
        local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
        m=c:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),true,tm,false)
        m:SetMobility(2);m:SetCollisionEnabled(0)
        assert(m:K2_AttachToComponent(c.VehicleMesh,FName("None"),0,0,0,false))
        m:SetCollisionObjectType(1);m:SetCollisionResponseToAllChannels(0)
    end
    if not v(m) or m:GetAddress()==c.VehicleMesh:GetAddress() or m:IsSimulatingPhysics(FName("None")) then return function()end end
    local boxes={}
    local function box(x,y,z,a,b,h)
        boxes[#boxes+1]={Min=vec(x-a,y-b,z-h),Max=vec(x+a,y+b,z+h),IsValid=true}
    end
    for _,sign in ipairs({-1,1})do
        box(113,sign*71,66,34,4,11)
        box(143,sign*67,62,7,4,8)
        box(87,sign*71,45,6,3,14)
        box(-114,sign*71,64,15,4,11)
        box(-137,sign*69,70,10,3.8,9)
        box(-133,sign*69,56,12,4,4)
        box(-120,sign*62,97,5,4,18)
        box(-26,sign*65,100,2.1,2.5,17)
        box(0,sign*70,19,85,3,5)
    end
    for _,b in ipairs(r.roofData.boxes)do box(b[1],b[2],b[3],b[4],b[5],b[6]+.35)end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local spec=assert(loadfile(root.."Cars/MatizBody.lua","t",{}))()
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..spec.file,false,{SceneScale=100,bAllowExternalFiles=false})
    local mesh=data:LoadStaticMesh(r.parts.Body.node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions=boxes})
    assert(v(mesh) and #mesh.BodySetup.AggGeom.BoxElems==#boxes,"body selection")
    assert(m:SetStaticMesh(mesh))
    m:SetHiddenInGame(true,false);m:SetVisibility(false,false)
    m:SetGenerateOverlapEvents(false)
    m:SetCollisionResponseToChannel(2,0)
    m:SetCollisionResponseToChannel(3,2)
    m:SetCollisionResponseToChannel(16,2)
    m:SetCollisionEnabled(1)
    r.surfaceMesh=m
    print(("[Pit-shell] body query %d boxes, pawn=%d\n"):format(#boxes,m:GetCollisionResponseToChannel(2)))
    return function()end
end
function B.test(root,pc,r)
    B.attach(root,r)
    require("surface_test").run(root,pc,r)
end
return B
