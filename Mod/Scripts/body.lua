-- Build new collision assets from local car geometry; never mutate a shared mesh.
local B={}
local function v(o) return o and o:IsValid() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function xyz(p) return vec(p.X,p.Y,p.Z) end
local function rot(a) return {Pitch=a.Pitch,Yaw=a.Yaw,Roll=a.Roll} end
local function log(s) print("[DBH-body] "..s.."\n") end
function B.make(root,model,origin,source)
    local cms=assert(loadfile(root.."Cars/chassis.lua","t",{}))()[model]
    local spec=assert(loadfile(root.."Cars/"..model..".lua","t",{}))()
    local node
    for _,n in ipairs(spec.nodes) do if n.name=="Chassis" or n.name=="Body" then node=n end end
    assert(cms and node,"missing body")
    local boxes={}
    for i,b in ipairs(cms.boxes) do
        local function convert(p) return vec(p.X+origin.X,p.Y+origin.Y,p.Z+origin.Z) end
        boxes[i]={Min=convert(b.Min),Max=convert(b.Max),IsValid=true}
    end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..spec.file,false,{SceneScale=100,bAllowExternalFiles=false})
    assert(v(data),"missing body GLB")
    local mesh=data:LoadStaticMesh(node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions=boxes})
    assert(v(mesh) and v(mesh.BodySetup) and #mesh.BodySetup.AggGeom.BoxElems==#boxes,"collision cook failed")
    local socketClass=StaticFindObject("/Script/Engine.StaticMeshSocket")
    local offsets={}
    for _,n in ipairs(spec.nodes) do
        if n.name=="Hood" or n.name=="FuelDoor" or n.name=="Steering" then offsets[n.name]=vec(n.x+origin.X,n.y+origin.Y,n.z+origin.Z) end
    end
    local count=0
    if v(source) then
        source.Sockets:ForEach(function(_,entry)
            local a=entry:get()
            if not v(a) then return end
            local sock=StaticConstructObject(socketClass,mesh)
            assert(v(sock))
            sock.SocketName=a.SocketName
            sock.RelativeLocation=offsets[a.SocketName:ToString()] or xyz(a.RelativeLocation)
            sock.RelativeRotation=rot(a.RelativeRotation)
            sock.RelativeScale=xyz(a.RelativeScale)
            mesh:AddSocket(sock)
            assert(v(mesh:FindSocket(a.SocketName)))
            count=count+1
        end)
    end
    log(model.." built "..#boxes.." boxes; sockets="..count)
    return mesh,cms.axles
end
function B.install(car,mesh,model)
    local base=car.VehicleMesh
    local old=base.StaticMesh
    assert(v(mesh) and v(base) and v(old) and not car:IsPlayerControlled())
    local vel=car:GetVelocity()
    assert(vel.X^2+vel.Y^2+vel.Z^2<625,"park first")
    local mass=base:GetMass()
    local wasVisible=base:IsVisible()
    local coll=car.StaticMesh_0:GetCollisionEnabled()
    local function change(asset)
        assert(base:SetStaticMesh(asset),"body rejected")
        base:SetMassOverrideInKg(FName("None"),mass,true)
        if not base:IsSimulatingPhysics(FName("None")) then base:SetSimulatePhysics(true) end
        base:SetVisibility(false,false)
    end
    local function undo()
        if v(old) and v(car) and v(base) then
            change(old)
            car.StaticMesh_0:SetCollisionEnabled(coll)
            base:SetVisibility(wasVisible,false)
        end
    end
    local ok,err=pcall(function()
        change(mesh)
        car.StaticMesh_0:SetCollisionEnabled(0)
        assert(base:IsSimulatingPhysics(FName("None")) and base:GetMass()>200,"chassis physics failed")
        assert(base.StaticMesh:GetAddress()==mesh:GetAddress(),"wrong body")
    end)
    if not ok then undo(); error(err) end
    log(model.." mass="..base:GetMass().." socket count "..#base:GetAllSocketNames())
    return undo
end
return B

