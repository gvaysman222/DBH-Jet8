-- Mirrors are live only for a local occupant looking out of this cabin.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local seats={"CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2","CarBanquetteLadaRear"}
local limits={Matiz_game={-132,95,78,149},LC200_game={-178,127,99,194},Priora_game={-164,107,91,157},Fielder_game={-174,121,96,164}}
local function localSeat(r,c,pc)
    if same(pc.Pawn,c)or c:IsPlayerControlled()then return true end
    for _,key in ipairs(seats)do
        local slot=r.car[key]
        local item=v(slot)and slot.AttachedCarEquipableActor
        if v(item)then
            if same(item.PlayerController,pc)or same(item.PlayerOnSeat,pc.Pawn)then return true end
            if key=="CarBanquetteLadaRear"then
                for _,k in ipairs({"LeftSeat","RightSeat"})do
                    local a=item[k]
                    if v(a) and (same(a.PlayerController,pc)or same(a.PlayerOnSeat,pc.Pawn)) then return true end
                end
            end
        end
    end
    return false
end
local function mounted(item,car)
    for i=1,4 do
        if not v(item)then break end
        item=item:GetAttachParentActor()
        if same(item,car) then return true end
    end
    return false
end
local function mode(q,on)
    local m=q.cam
    if v(m)then
        if m.bCaptureOnMovement then m.bCaptureOnMovement=false end
        if q.inCabin~=on or m.bCaptureEveryFrame~=on then
            m.bCaptureEveryFrame=on
            m:SetComponentTickEnabled(on)
            q.inCabin=on
        end
    end
    if v(q.plate)and q.plate:IsVisible()~=on then q.plate:SetVisibility(on,false)end
end
function M.attach(root,r)
    local view=r.views
    local h=require("UEHelpers")
    local car=r.base or r.car
    local bounds=limits[r.model] or limits.LC200_game
    local function stop()
        for _,q in ipairs(view.list)do mode(q,false)end
        view.continuous=0;view.occupied=false
        return 0,0
    end
    local function update()
        local pc=h.GetPlayerController()
        if not v(pc)or not v(car)or not v(pc.PlayerCameraManager)then return stop()end
        local cm=pc.PlayerCameraManager
        local eye=cm:GetCameraLocation()
        local p=car:K2_GetActorLocation()
        local dx,dy,dz=eye.X-p.X,eye.Y-p.Y,eye.Z-p.Z
        local function along(a)return dx*a.X+dy*a.Y+dz*a.Z end
        if dx*dx+dy*dy+dz*dz>295^2 or not localSeat(r,car,pc)then
            if view.occupied==false then return 0,0 end
            return stop()
        end
        local x,z=along(car:GetActorForwardVector()),along(car:GetActorUpVector())
        if x<bounds[1]or x>bounds[2]or z>bounds[4]or z<18 or math.abs(along(car:GetActorRightVector()))>bounds[3]then return stop()end
        local rot=cm:GetCameraRotation()
        local a,b=math.rad(rot.Yaw),math.rad(rot.Pitch)
        local xx,yy,zz=math.cos(a)*math.cos(b),math.sin(a)*math.cos(b),math.sin(b)
        local count=0
        for _,q in ipairs(view.list)do
            local show=false
            if v(q.cam) and v(q.plate) and mounted(q.item,car)then
                local pt=q.cam:K2_GetComponentLocation()
                local i,j,k=pt.X-eye.X,pt.Y-eye.Y,pt.Z-eye.Z
                show=xx*i+yy*j+zz*k>.48*math.sqrt(i*i+j*j+k*k)-14
            end
            mode(q,show)
            if show then count=count+1 end
        end
        view.occupied=true;view.continuous=count
        return count,0
    end
    view.stop=stop;view.update=update
    stop()
    return update
end
return M
