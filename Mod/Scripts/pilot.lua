local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    local c=r.car
    local s=c.CarSeatDriver
    local seat=r.parts.Seat_L
    local done,attempts=false,0
    local function apply()
        if not v(c) or not v(s) or done or c:IsPlayerControlled() then return end
        local a=s.AttachedCarEquipableActor
        if not v(a) or v(a.PlayerOnSeat)then return end
        local q=s.RelativeLocation
        if math.abs(q.X+11.82)<7 and math.abs(q.Y+36.72)<2 then
            local dest=vec(1.7,-30.1,q.Z)
            s:K2_SetRelativeLocation(dest,false,{},true)
            s.BaseRelativeTransform.Translation=dest
            if seat and v(seat.mesh)then
                local n=seat.node
                local p=c:K2_GetActorLocation()
                local f,t,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
                seat.mesh:K2_SetWorldLocation(vec(p.X+f.X*n.x+t.X*n.y+u.X*n.z,p.Y+f.Y*n.x+t.Y*n.y+u.Y*n.z,p.Z+f.Z*n.x+t.Z*n.y+u.Z*n.z),false,{},true)
            end
        end
        local w=c.CarSteeringWheelV2
        if v(w) then
            local l=w.RelativeLocation
            if math.abs(l.X-48.1)<2 then w:K2_SetRelativeLocation(vec(43.1,l.Y,l.Z+2.3),false,{},true) end
        end
        attempts=attempts+1
        if attempts>=4 then done=true end
    end
    apply();return apply
end
function M.run(root,pc,r,live)
    live.updates.matizPilot=M.attach(root,r)
    print("[M100-test] driver setup active\n")
end
return M
