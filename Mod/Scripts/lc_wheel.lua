local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function log(s)print("[LC-wheel] "..s.."\n")end
function M.attach(root,r)
    if r.wheelTick then return r.wheelTick end
    local c=r.car
    local p=r.parts.Steering
    if not p or not v(p.item)then return function()end end
    local s=c.CarSteeringWheelV2
    local source=p.item.RootMeshComponent
    local old=source.StaticMesh
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/LC200_game.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    local hub=data:LoadStaticMesh(p.node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false,BoxCollisions={{Min=vec(-18,-18,-2),Max=vec(18,18,2),IsValid=true}}})
    assert(v(hub))
    local cls=StaticFindObject("/Script/Engine.StaticMeshSocket")
    local function socket(name,x)
        local k=FName(name)
        local t=StaticConstructObject(cls,hub)
        local b=old:FindSocket(k)
        t.SocketName=k
        t.RelativeLocation=vec(x,0,0)
        if v(b)then local q=b.RelativeRotation;t.RelativeRotation={Pitch=q.Pitch,Yaw=q.Yaw,Roll=q.Roll}end
        t.RelativeScale=vec(1,1,1)
        hub:AddSocket(t)
        assert(v(hub:FindSocket(k)),name)
    end
    socket("WheelPos",0);socket("LeftHandWheel",16.3);socket("RightHandWheel",-16.3)
    local x,y,z=76.1,-42.4,120.65
    local mounted
    local function tick()
        if not v(p.item) or not v(source)or not v(p.mesh)or not v(s)then return end
        if not same(s.AttachedCarEquipableActor,p.item)then
            if mounted and v(old)then source:SetStaticMesh(old);mounted=false end
            return
        end
        if mounted and same(source.StaticMesh,hub)then return end
        if source:IsSimulatingPhysics(FName("None"))then return end
        if not same(source.StaticMesh,hub)then
            assert(source:SetStaticMesh(hub),"hub refused")
            source:SetVisibility(false,false);source:SetHiddenInGame(true,false)
        end
        s:SetRelativeScale3D(vec(1,1,1))
        p.node.x=x;p.node.y=y;p.node.z=z
        local pos=c:K2_GetActorLocation()
        local a,b,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local target=vec(pos.X+a.X*x+b.X*y+u.X*z,pos.Y+a.Y*x+b.Y*y+u.Y*z,pos.Z+a.Z*x+b.Z*y+u.Z*z)
        local off=s:K2_GetComponentLocation()
        local src=source:K2_GetComponentLocation()
        s:K2_SetWorldLocation(vec(off.X+target.X-src.X,off.Y+target.Y-src.Y,off.Z+target.Z-src.Z),false,{},true)
        p.mesh:SetWorldScale3D(vec(1,1,1))
        p.mesh:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=0,Roll=64.504},false,{},true)
        mounted=true
        for _,q in ipairs(r.mountTargets or {})do
            if q.name=="Steering" then q.b[1]=x-r.origin.X;q.b[2]=y;q.b[3]=z-r.origin.Z;q.ready=false end
        end
        log("new pivot fitted")
    end
    r.wheelTick=tick
    return tick
end
function M.test(root,pc,r)
    local fn=M.attach(root,r)
    if not r.lcLive.active.wheel then r.lcLive.order[#r.lcLive.order+1]="wheel";r.lcLive.active.wheel=fn end
    fn()
end
return M
