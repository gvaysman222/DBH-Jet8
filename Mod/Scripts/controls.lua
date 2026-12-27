local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[DBH-control] "..s.."\n")end
function M.driver(r)
    for _,k in ipairs({"CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2"})do
        local slot=r.sockets[k]
        local isDriver=k=="CarSeatDriver"
        if v(slot) then
            slot.IsDriverSeat=isDriver
            local item=slot.AttachedCarEquipableActor
            if v(item) then item.IsDriverSeat=isDriver end
        end
    end
    local s=r.sockets.CarSeatDriver
    log(r.model.." driver="..tostring(s.IsDriverSeat).." right="..tostring(s.RelativeLocation.Y>0))
end
function M.rack(r)
    local s=r.sockets.CarSteeringWheelV2
    local a=s.AttachedCarEquipableActor
    if not v(a) then return end
    local m=a.RootMeshComponent
    local c=r.base
    local n=r.parts.Steering.node
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local ang=math.rad(({Fielder_game=19.96,Matiz_game=9.826,Priora_game=10.74,LC200_game=25.496})[r.model])
    local axis=vec(-math.cos(ang)*x.X+math.sin(ang)*z.X,-math.cos(ang)*x.Y+math.sin(ang)*z.Y,-math.cos(ang)*x.Z+math.sin(ang)*z.Z)
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    s:K2_SetWorldRotation(kl:MakeRotFromZX(axis,y),false,{},true)
    local b=s:K2_GetComponentLocation()
    local t=m:K2_GetComponentLocation()
    local goal=vec(p.X+n.x*x.X+n.y*y.X+n.z*z.X,p.Y+n.x*x.Y+n.y*y.Y+n.z*z.Y,p.Z+n.x*x.Z+n.y*y.Z+n.z*z.Z)
    s:K2_SetWorldLocation(vec(b.X+goal.X-t.X,b.Y+goal.Y-t.Y,b.Z+goal.Z-t.Z),false,{},true)
    local visible=r.parts.Steering.mesh
    visible:K2_SetWorldLocationAndRotation(goal,kl:ComposeRotators({Pitch=0,Yaw=-90,Roll=0},c:K2_GetActorRotation()),false,{},true)
    local q=visible:K2_GetComponentLocation()
    log(("wheel center error %.2f"):format(math.sqrt((q.X-goal.X)^2+(q.Y-goal.Y)^2+(q.Z-goal.Z)^2)))
end
function M.adjust(r,front,rear)
    assert(not r.base:IsPlayerControlled(),"occupied")
    for _,w in ipairs(r.wheels)do
        local p=w.RelativeLocation
        local q=vec(p.X,p.Y,w.WheelEnum<=1 and front or rear)
        w:SetWheelPosition(q,w.RelativeRotation)
        w.NewTransform.Translation=q
    end
    log("front and rear "..front.." "..rear)
end
function M.attach(root,pc,r,F)
    M.driver(r)
    if r.base:IsPlayerControlled() then return end
    M.adjust(r,4.35,8.28)
    M.rack(r)
end
return M
