-- Drive only the visible assembly. The AVS slot owns the actual brake and
-- input. Its donor pivot is intentionally not an ancestor of the fitted mesh.
local H={}
local function v(o) return o and o:IsValid() end
local function same(a,b) return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
-- Relative to each GLB node, centimetres in the vehicle X/Z plane:
-- centre of the base pin, centre of the grip tip, down and up angles.
-- The Fielder lever sits on the driver's side of the centre tunnel.
local profiles={
    LC200_game={1.1,-.8,23.7,4.92,12,35},
    Matiz_game={.7,2,29.3,15.7,13,35},
    Priora_game={0,.5,20.8,7.7,10,34},
    Fielder_game={0,0,44.9,14.4,15,32}
}
local yaw={Pitch=0,Yaw=-90,Roll=0}
function H.attach(root,rig)
    local car,p=rig.car,rig.parts.Handbrake
    local cfg=profiles[rig.model]
    if not p or not cfg or not p.node then return function() end end
    local dx,dz,tx,tz,low,high=table.unpack(cfg)
    local rest=math.deg(math.atan(tz-dz,tx-dx))
    local pin=vec(p.node.x+dx,p.node.y,p.node.z+dz)
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local from,goal,start,shown,installed
    local function update()
        if not v(car) or not v(p.item) or not v(p.mesh) then return end
        local m=p.mesh
        local slot=car.CarHandbrakeV2
        if not v(slot) or not same(slot.AttachedCarEquipableActor,p.item) then
            if installed and v(p.item.RootMeshComponent) then
                if m:K2_AttachToComponent(p.item.RootMeshComponent,FName("None"),0,0,0,false) then
                    m:K2_SetRelativeLocationAndRotation(vec(0,0,0),yaw,false,{},true)
                    m:SetWorldScale3D(vec(1,1,1))
                    installed,goal,shown=false,nil,nil
                end
            end
            return
        end
        if not same(m:GetAttachParent(),car.VehicleMesh) then
            if not m:K2_AttachToComponent(car.VehicleMesh,FName("None"),0,0,0,false) then return end
            m:SetRelativeScale3D(vec(1,1,1))
            shown=nil
        end
        installed=true
        local target=(car.HandbrakeApplied and high or low)-rest
        if goal==target and shown==goal then return shown+rest end
        local now=clock:GetTimeSeconds(type(car)=="table" and car.actor or car)
        if goal~=target then
            from,goal,start=shown or target,target,now
        end
        local t=math.max(0,math.min(1,(now-start)/.20))
        shown=t>=1 and goal or from+(goal-from)*t*t*(3-2*t)
        -- Translate the mesh origin by the *rotated* pin offset so the pin
        -- remains fixed. Compose pitch in the vehicle frame after GLB yaw.
        local c,s=math.cos(math.rad(shown)),math.sin(math.rad(shown))
        local pos=vec(pin.X-dx*c+dz*s,pin.Y,pin.Z-dx*s-dz*c)
        local rot=kl:ComposeRotators(yaw,{Pitch=shown,Yaw=0,Roll=0})
        m:K2_SetRelativeLocationAndRotation(pos,rot,false,{},true)
        return shown+rest
    end
    return update
end
return H
