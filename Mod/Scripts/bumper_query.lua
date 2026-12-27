local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.attach(root,r)
    if r.model~="Matiz_game" or r.rearQuery then return function()end end
    local a=r.parts.Bumper_R
    if not a or not v(a.mesh) or not v(a.item)then return function()end end
    local m=a.mesh
    local boxes={}
    local function area(y,x,z,w,d,h)
        boxes[#boxes+1]={Min=vec(y-w,x-d,z-h),Max=vec(y+w,x+d,z+h),IsValid=true}
    end
    area(0,-15,-15.5,50,3.8,17.1)
    for _,s in ipairs({1,-1})do
        area(s*55,-11,-16,6.2,5.1,16.9)
        area(s*64,-6,-16,4.2,6,16)
        area(s*69,6,-17,3.8,8,14)
    end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/Matiz_game.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    local asset=data:LoadStaticMesh(a.node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions=boxes})
    assert(v(asset) and #asset.BodySetup.AggGeom.BoxElems==#boxes)
    local paint,trim=m:GetMaterial(0),m:GetMaterial(1)
    assert(m:SetStaticMesh(asset))
    m:SetMaterial(0,paint);m:SetMaterial(1,trim)
    local src=a.item.RootMeshComponent
    m:SetCollisionObjectType(src:GetCollisionObjectType())
    for i=0,31 do m:SetCollisionResponseToChannel(i,src:GetCollisionResponseToChannel(i))end
    m:SetCollisionResponseToChannel(2,0);m:SetCollisionResponseToChannel(3,2)
    m:SetGenerateOverlapEvents(false);m:SetCollisionEnabled(1)
    r.rearQuery=m
    return function()end
end
return M
