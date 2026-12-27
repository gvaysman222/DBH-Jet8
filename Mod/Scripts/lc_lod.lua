-- Static LC200 render LOD, independent of DBH physics. Keep the components,
-- their paint MIDs, their DBH owners, and their entire child attachment tree.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function idle()end
local function swap(m,nextMesh,materials,mode)
    assert(m:SetStaticMesh(nextMesh),"geometry rejected")
    assert(m:GetNumMaterials()==#materials,"material count")
    for j,mat in ipairs(materials) do
        if not same(m:GetMaterial(j-1),mat) then m:SetMaterial(j-1,mat) end
        assert(same(m:GetMaterial(j-1),mat),"material not restored")
    end
    if mode~=m:GetCollisionEnabled() then m:SetCollisionEnabled(mode) end
end
local function plan(r,asset,n)
    local p=r.parts[n.name]
    if not p or not p.node or not v(p.mesh) or not v(p.mesh.StaticMesh) then return end
    local m=p.mesh
    if same(m,r.car.VehicleMesh) or same(m,r.car.StaticMesh_0) or same(m,r.surfaceMesh)
        or m:IsSimulatingPhysics(FName("None")) then return end
    local mode=m:GetCollisionEnabled()
    if mode~=0 and mode~=1 then return end
    assert(#n.slots==m:GetNumMaterials(),"wrong "..n.name.." material count")
    local mats={}
    for j,k in ipairs(n.slots) do
        assert(p.node.slots[j]==k,"wrong "..n.name.." slot order")
        mats[j]=m:GetMaterial(j-1)
        assert(v(mats[j]),"missing material")
    end
    local mesh=asset:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=mode==1,bBuildComplexCollision=false})
    assert(v(mesh),"mesh "..n.name)
    return {m=m,mesh=mesh,old=m.StaticMesh,parent=m:GetAttachParent(),materials=mats,mode=mode}
end
function M.attach(root,r)
    if r.model~="LC200_game" or r.lcDirect or r.lcLod then return idle end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local plans={}
    for _,file in ipairs({"LC200LOD","LC200RimLOD"}) do
        local defs=assert(loadfile(root.."Cars/"..file..".lua","t",{}))()
        local asset=lib:glTFLoadAssetFromFilename(root.."Cars/"..defs.file,false,{SceneScale=100,bAllowExternalFiles=false})
        assert(v(asset),"missing "..file)
        for _,n in ipairs(defs.nodes) do
            local q=plan(r,asset,n)
            if q then plans[#plans+1]=q end
        end
    end
    local applied,slots=0,0
    local ok,err=pcall(function()
        for i,k in ipairs(plans)do
            applied=i
            swap(k.m,k.mesh,k.materials,k.mode)
            assert(same(k.parent,k.m:GetAttachParent()),"attachment changed")
            slots=slots+#k.materials
        end
    end)
    if not ok then
        for i=applied,1,-1 do
            local k=plans[i]
            if not same(k.m.StaticMesh,k.old) then pcall(swap,k.m,k.old,k.materials,k.mode) end
        end
        error(err)
    end
    r.lcLod={replaced=applied,slots=slots}
    print(("[LC-lod] display=%d preserved=%d\n"):format(applied,slots))
    return idle
end
function M.test(root,pc,r)return M.attach(root,r)end
return M
