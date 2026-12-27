local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function gap(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
local function log(s)print("[Pit-cap] "..s.."\n")end
function M.attach(root,r)
    local p=r.parts.Engine
    if not p or not v(p.item) then return function()end end
    local item,m=p.item,p.mesh
    local tank,cap,trigger=item.ItemTankComponent,item.Caps,item.CapsTriggerBox
    assert(v(tank) and v(cap) and v(m) and same(cap:GetAttachParent(),tank),"missing oil cap anchor")
    local b=tank.BaseTransform.Translation
    local home=vec(b.X,b.Y,b.Z)
    -- yaw -90: the oil filler is 9.3 cm left and 26.5 cm above Engine.
    local at=vec(9.3,0,26.5)
    local function mount()
        if not same(tank:GetAttachParent(),m) then
            assert(tank:K2_AttachToComponent(m,FName("None"),1,1,1,false))
        end
        tank:K2_SetRelativeLocation(at,false,{},true)
    end
    mount()
    if not tank.IsOpen then cap:K2_SetRelativeLocation(home,false,{},true) end
    if v(trigger) and same(trigger:GetAttachParent(),cap) then trigger:K2_SetRelativeLocation(vec(0,0,0),false,{},true) end
    local frames,worst,moves,prior=0,0,0,tank.IsOpen
    local function tick()
        if not v(tank) or not v(cap) or not v(m) then return end
        if not same(tank:GetAttachParent(),m) or gap(tank.RelativeLocation,at)>.05 then mount();moves=moves+1 end
        if not tank.IsOpen and not prior then worst=math.max(worst,gap(cap.RelativeLocation,home)) end
        if prior~=tank.IsOpen then log("open="..tostring(tank.IsOpen)) end
        prior=tank.IsOpen;frames=frames+1
        if frames==60 or frames==240 then log(("samples=%d cap local error=%.3f reanchors=%d"):format(frames,worst,moves))end
    end
    r.oilReport=function()log(("samples=%d cap local error=%.3f reanchors=%d open=%s"):format(frames,worst,moves,tostring(tank.IsOpen))) end
    return tick
end
function M.test(root,pc,r)
    if r.oilReport then r.oilReport();return end
    local tick=M.attach(root,r)
    local p=r.parts.Engine
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local c=r.car
    local steps=0
    r.matiz_motor=function()
        tick()
        steps=steps+1
        if steps%5~=1 or not v(p.mesh) or not same(c.CarMotorV2.AttachedCarEquipableActor,p.item) then return end
        local a=c:K2_GetActorLocation()
        local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local n=p.node
        local q=vec(a.X+x.X*n.x+y.X*n.y+z.X*n.z,a.Y+x.Y*n.x+y.Y*n.y+z.Y*n.z,a.Z+x.Z*n.x+y.Z*n.y+z.Z*n.z)
        if gap(p.mesh:K2_GetComponentLocation(),q)>.15 then
            p.mesh:K2_SetWorldLocationAndRotation(q,kl:ComposeRotators({Pitch=0,Yaw=-90,Roll=0},c:K2_GetActorRotation()),false,{},true)
            p.mesh:SetWorldScale3D(vec(1,1,1))
        end
        p.item.RootMeshComponent:SetHiddenInGame(true,false)
        p.mesh:SetHiddenInGame(false,false);p.mesh:SetVisibility(true,false)
    end
    r.oilReport()
end
return M
