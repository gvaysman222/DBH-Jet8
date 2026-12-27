local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a)and v(b)and a:GetAddress()==b:GetAddress()end
function M.attach(root,r)
    if r.model~="LC200_game"then return function()end end
    if r.hatchTick then return r.hatchTick end
    local c=r.car
    local seat=c.CarMovableBoot
    local h=r.parts.Hatch
    if not h or not v(h.mesh)then return function()end end
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local axis={Pitch=0,Yaw=-90,Roll=0}
    local last,angle,on
    local function mount(m,parent,pt,rot)
        if not same(m:GetAttachParent(),parent)then
            assert(m:K2_AttachToComponent(parent,FName("None"),0,0,0,false))
            m:SetWorldScale3D(vec(1,1,1))
        end
        m:K2_SetRelativeLocationAndRotation(pt,rot,false,{},true)
    end
    for _,k in ipairs({"HatchLamp_L","HatchLamp_R","Plate_R","Wiper_R","HatchGlass"})do
        local p=r.parts[k]
        if p and v(p.mesh)and v(p.item)then
            local n,b=p.node,h.node
            mount(p.mesh,h.mesh,vec(b.y-n.y,n.x-b.x,n.z-b.z),{Pitch=0,Yaw=0,Roll=0})
        end
    end
    local function tick()
        if not v(h.item)or not v(h.mesh)or not v(seat) then return end
        if not same(seat.AttachedCarEquipableActor,h.item)then
            if on then mount(h.mesh,h.item.RootMeshComponent,vec(0,0,0),axis);on=false;angle=nil;last=nil end
            return
        end
        local pitch=math.min(100,math.abs(seat.RelativeRotation.Pitch)*100/89)
        local now=clock:GetTimeSeconds(r.base or c)
        if last and angle then
            local dt=math.min(.065,math.max(0,now-last))
            pitch=angle+math.max(-165*dt,math.min(165*dt,pitch-angle))
        end
        last=now
        if on and angle==pitch and same(h.mesh:GetAttachParent(),c.VehicleMesh)then return end
        local n=h.node
        mount(h.mesh,c.VehicleMesh,vec(n.x,n.y,n.z),kl:ComposeRotators(axis,{Pitch=-pitch,Yaw=0,Roll=0}))
        on=true;angle=pitch
        r.lcHatchAngle=pitch
    end
    r.hatchTick=tick
    -- The running session already owns the 15 ms loop.
    if r.lcLive and r.hood then local old=r.hood;r.hood=function()old();tick()end end
    return tick
end
return M
