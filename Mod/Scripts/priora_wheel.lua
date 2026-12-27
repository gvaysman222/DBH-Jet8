-- Only on the supplied 2170 steering wheel. A local mesh carries sockets at
-- the centre of its leather rim in the steering-joint frame (+X = right).
local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function distance(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
function M.attach(root,r)
    if r.prioraWheel then return r.prioraWheel end
    local c,s,p=r.car,r.car.CarSteeringWheelV2,r.parts.Steering
    if not p or not v(p.item) or not v(p.mesh) or not v(s)then return function()end end
    local src=p.item.RootMeshComponent
    local old=src.StaticMesh
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/Priora_game.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    local hub=data:LoadStaticMesh(p.node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,
        BoxCollisions={{Min=vec(-20.45,-20.4,-2.6),Max=vec(20.45,20.4,2.6),IsValid=true}}})
    assert(v(hub) and not same(old,hub),"independent wheel mesh")
    local cls=StaticFindObject("/Script/Engine.StaticMeshSocket")
    local function socket(name,x)
        local k=FName(name)
        local o=StaticConstructObject(cls,hub)
        local b=old:FindSocket(k)
        o.SocketName=k
        o.RelativeLocation=vec(x,0,0)
        if v(b)then local q=b.RelativeRotation;o.RelativeRotation={Pitch=q.Pitch,Yaw=q.Yaw,Roll=q.Roll}end
        o.RelativeScale=vec(1,1,1)
        hub:AddSocket(o)
        assert(v(hub:FindSocket(k)),name)
    end
    socket("WheelPos",0);socket("LeftHandWheel",-18.76);socket("RightHandWheel",18.76)
    local x,y,z=37.90,-37.27,72.25
    local mounted
    local lock=c.CarStarterV2
    local function ignition()
        if not v(lock)then return end
        local l=lock.RelativeLocation
        if l.X>42 and l.X<70 and l.Y>-35 and l.Y<0 and
           (math.abs(l.X-51.5)>.1 or math.abs(l.Y+20.4)>.1 or math.abs(l.Z-61.5)>.1)then
            local dest=vec(51.5,-20.4,61.5)
            lock:K2_SetRelativeLocation(dest,false,{},true)
            lock.BaseRelativeTransform.Translation=dest
        end
    end
    local function tick()
        ignition()
        if not v(p.item) or not v(src) or not v(p.mesh) or not v(s)then return end
        if not same(s.AttachedCarEquipableActor,p.item)then
            if mounted and v(old) and same(src.StaticMesh,hub)then src:SetStaticMesh(old)end
            mounted=false
            return
        end

        if src:IsSimulatingPhysics(FName("None")) or not v(hub)then return end
        if not same(src.StaticMesh,hub)then
            assert(src:SetStaticMesh(hub),"wheel socket mount")
            src:SetVisibility(false,false);src:SetHiddenInGame(true,false)
        end
        p.node.x=x;p.node.y=y;p.node.z=z
        local pos=c:K2_GetActorLocation()
        local a,b,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local target=vec(pos.X+a.X*x+b.X*y+u.X*z,pos.Y+a.Y*x+b.Y*y+u.Y*z,pos.Z+a.Z*x+b.Z*y+u.Z*z)
        if mounted and same(src.StaticMesh,hub) and distance(src:K2_GetComponentLocation(),target)<.45 then return end
        local angular=math.rad(10.74)
        local co,si=math.cos(angular),math.sin(angular)
        local axis=vec(-co*a.X+si*u.X,-co*a.Y+si*u.Y,-co*a.Z+si*u.Z)
        local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
        s:K2_SetWorldRotation(kl:MakeRotFromZX(axis,b),false,{},true)
        s:SetRelativeScale3D(vec(1,1,1))
        local pivot=s:K2_GetComponentLocation()
        local centre=src:K2_GetComponentLocation()
        s:K2_SetWorldLocation(vec(pivot.X+target.X-centre.X,pivot.Y+target.Y-centre.Y,pivot.Z+target.Z-centre.Z),false,{},true)
        local relative=s.RelativeLocation
        s.BaseRelativeTransform.Translation=vec(relative.X,relative.Y,relative.Z)
        local orientation=kl:MakeTransform(vec(0,0,0),s.RelativeRotation,vec(1,1,1))
        local rotation=orientation.Rotation
        s.BaseRelativeTransform.Rotation={X=rotation.X,Y=rotation.Y,Z=rotation.Z,W=rotation.W}
        -- The Lada item has zero yaw in neutral (unlike the LC's 180 degrees).
        p.mesh:SetWorldScale3D(vec(1,1,1))
        p.mesh:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=180,Roll=79.26},false,{},true)
        r.steeringId=p.item:GetAddress()
        if mounted then return end
        mounted=true
        local a=src:GetSocketLocation(FName("LeftHandWheel"))
        local b=src:GetSocketLocation(FName("RightHandWheel"))
        local e=distance(src:GetSocketLocation(FName("WheelPos")),target)
        print(("[Priora-wheel] centre %.3f span %.3f\n"):format(e,distance(a,b)))
    end
    r.prioraWheel=tick
    return tick
end
return M
