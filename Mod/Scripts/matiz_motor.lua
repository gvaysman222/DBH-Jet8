local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[M-motor] "..s.."\n")end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function origin(c,a,b,d)
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    return vec(p.X+x.X*a+y.X*b+z.X*d,p.Y+x.Y*a+y.Y*b+z.Y*d,p.Z+x.Z*a+y.Z*b+z.Z*d)
end
local function gap(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.motorTick then return r.motorTick end
    local c=r.car
    local slot=c.CarMotorV2
    local item=slot.AttachedCarEquipableActor
    if not v(item) then return function()end end
    local source=item.RootMeshComponent
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local cfg=assert(loadfile(root.."Cars/MatizMotor.lua","t",{}))()
    local data=lib:glTFLoadAssetFromFilename(root.."Cars/"..cfg.file,false,{SceneScale=100,bAllowExternalFiles=false})
    local n=cfg.nodes[1]
    local asset=data:LoadStaticMesh(n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
    assert(v(asset))
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local m=item:AddComponentByClass(sc,true,tm,false)
    m:SetMobility(2);m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
    assert(m:SetStaticMesh(asset));require("paint_mesh")(m,n,cfg.palette)
    assert(m:K2_AttachToComponent(source,FName("None"),0,0,0,false))
    local old=r.parts.Engine
    if old and v(old.mesh)then old.mesh:SetHiddenInGame(true,false)end
    n.x=n.x+r.origin.X;n.z=n.z+r.origin.Z
    r.parts.Engine={mesh=m,item=item,node=n,slot="CarMotorV2"}
    local oil=require("oil_mount").attach(root,r)
    local steps=0
    local mounted=false
    local function fit()
        if not v(c) or not v(item) or not v(m) or not v(source)then return end
        oil()
        steps=steps+1
        if not same(slot.AttachedCarEquipableActor,item) then
            if mounted then
                m:SetWorldScale3D(vec(1,1,1))
                mounted=false
            end
            return
        end
        if mounted and steps%6~=0 then return end
        local q=origin(c,n.x,n.y,n.z)
        local g=origin(c,n.x,-14,73.5+r.origin.Z)
        if not mounted or gap(q,m:K2_GetComponentLocation())>.12 or math.abs(m:K2_GetComponentScale().X-1)>.01 then
            m:K2_SetWorldLocationAndRotation(q,kl:ComposeRotators({Pitch=0,Yaw=-90,Roll=0},c:K2_GetActorRotation()),false,{},true)
            m:SetWorldScale3D(vec(1,1,1))
        end
        source:SetHiddenInGame(true,false)
        m:SetHiddenInGame(false,false);m:SetVisibility(true,false)
        if not mounted then log(("attached %s scale=%.2f error=%.2f oil=%.2f"):format(item:GetFName():ToString(),m:K2_GetComponentScale().X,gap(q,m:K2_GetComponentLocation()),v(item.Caps) and gap(g,item.Caps:K2_GetComponentLocation()) or -1))end
        mounted=true
    end
    fit();r.motorTick=fit
    return fit
end
function M.run(root,pc,r,live)live.updates.matizMotor=M.attach(root,r)end
return M
