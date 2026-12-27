-- Positions are centimetres in the vehicle frame. The GLB nodes in rig.parts
-- already include the body origin. Never accumulate offsets on a reload.
local S={}
local function v(o) return o and o:IsValid() end
local function same(a,b) return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function d(a,b) return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2) end
local function world(c,x,y,z)
    local p=c:K2_GetActorLocation()
    local f,r,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    return vec(p.X+x*f.X+y*r.X+z*u.X,p.Y+x*f.Y+y*r.Y+z*u.Y,p.Z+x*f.Z+y*r.Z+z*u.Z)
end
-- Centroids of the top four cm of each knob, relative to its exported pivot.
local grip={Priora_game={1.72,.07,8.04},Matiz_game={.12,.07,25.27},LC200_game={.03,0,11.46},Fielder_game={-1,0,17}}
local function seat(s,z,drive)
    if not v(s) then return end
    local cam=vec(drive and 14 or 10,drive and -2.9 or 0,110)
    if d(s.VehicleCameraOffset,cam)>.05 then s.VehicleCameraOffset=cam end
    local l=s.RelativeLocation
    if math.abs(l.Z-z)>.10 then
        s:K2_SetRelativeLocation(vec(l.X,l.Y,z),false,{},true)
    end
end
function S.attach(root,rig)
    local car=rig.car
    local offset=assert(grip[rig.model])
    local knob=rig.parts.Shifter
    local rightHand=FName("GearLevierRightHand")
    local leftHand=rig.model=="Fielder_game" and FName("GearLevierLeftHand")
    local prev,neutral,lastError
    local rear={}
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local function hideDonor(s)
        if not v(s) then return end
        local item=s.AttachedCarEquipableActor
        local key=s:GetAddress()
        local old=rear[key]
        if old and not same(old.item,item) then
            for _,p in ipairs(old.list) do
                if v(p[1]) then p[1]:SetHiddenInGame(p[2],false) end
            end
            rear[key]=nil
        end
        if not v(item) then return end
        if not rear[key] then
            local list={}
            for _,x in ipairs(item:K2_GetComponentsByClass(sc)) do
                local m=x:get()
                if v(m) and v(m.StaticMesh) and not m.StaticMesh:GetFullName():find("/Engine/Transient") then
                    list[#list+1]={m,m.bHiddenInGame}
                end
            end
            rear[key]={item=item,list=list}
        end
        for _,p in ipairs(rear[key].list) do
            if v(p[1]) and not p[1].bHiddenInGame then p[1]:SetHiddenInGame(true,false) end
        end
    end
    local function seats()
        -- With the native seated pelvis offset of 13.9, the avatar rests
        -- at 82.9, about 8 cm over the LC cushion. Retain seat slider XY.
        seat(car.CarSeatDriver,69.02,true)
        seat(car.CarSeatPassenger,69.02)
        seat(car.CarSeatPassenger1,68.26)
        seat(car.CarSeatPassenger2,68.26)
        local slot=car.CarBanquetteLadaRear
        local bench=v(slot) and slot.AttachedCarEquipableActor
        if v(bench) then
            seat(bench.LeftSeat,21.85)
            seat(bench.RightSeat,21.85)
        end
        -- Both visible rear shells belong to the bench. Do not retain a
        -- second set of Roader seats piercing them. Restore on detachment.
        if rig.parts.Seat_Rear_L and same(bench,rig.parts.Seat_Rear_L.item) then
            hideDonor(car.CarSeatPassenger1)
            hideDonor(car.CarSeatPassenger2)
        else
            for k,entry in pairs(rear) do
                for _,p in ipairs(entry.list) do
                    if v(p[1]) then p[1]:SetHiddenInGame(p[2],false) end
                end
                rear[k]=nil
            end
        end
    end
    local function update()
        if not v(car) then return end
        if rig.model=="LC200_game" then seats() end
        if rig.model=="Fielder_game" then
            -- The driver's slot is already at Y=+37. Keep the camera over
            -- that seat and align its centre with the right-hand wheel.
            for _,key in ipairs({"CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2"}) do
                local s=car[key]
                if v(s) then
                    local target=key=="CarSeatDriver" and vec(10,9,81) or vec(2,0,79)
                    if d(s.VehicleCameraOffset,target)>.05 then s.VehicleCameraOffset=target end
                end
            end
        end
        if rig.model=="Priora_game" and not rig.prioraState and v(car.CarSeatDriver) then
            local view=car.CarSeatDriver.VehicleCameraOffset
            if math.abs(view.X-5)+math.abs(view.Y)+math.abs(view.Z-76)>.05 then
                car.CarSeatDriver.VehicleCameraOffset=vec(5,0,76)
            end
        end
        local slot=car.CarGearShifterV2
        if not knob or not v(slot) or not v(knob.mesh) then return end
        local item=slot.AttachedCarEquipableActor
        if not same(item,knob.item) then prev=nil;return end
        local hand=item.RootMeshComponent
        if not v(hand) then return end
        local socket=leftHand and hand:DoesSocketExist(leftHand) and leftHand or rightHand
        if not hand:DoesSocketExist(socket) then return end
        local n=knob.node
        local pos=world(car,n.x,n.y,n.z)
        local target=world(car,n.x+offset[1],n.y+offset[2],n.z+offset[3])
        local src=hand:GetSocketLocation(socket)
        local err=d(src,target)
        local moved=not neutral or d(slot.RelativeLocation,neutral)>.20
        -- The slot, hand target and visible knob all move together when
        -- shifting. Only recalibrate at rest or after a slot reset.
        if not same(prev,item) or moved or (err>1 and not car:IsPlayerControlled()) then
            local a=slot:K2_GetComponentLocation()
            slot:K2_SetWorldLocation(vec(a.X+target.X-src.X,a.Y+target.Y-src.Y,a.Z+target.Z-src.Z),false,{},true)
            knob.mesh:K2_SetWorldLocation(pos,false,{},true)
            local l=slot.RelativeLocation
            neutral=vec(l.X,l.Y,l.Z)
            local after=d(hand:GetSocketLocation(socket),target)
            if not same(prev,item) or not lastError or math.abs(lastError-after)>.25 then
                print(("[DBH-seat] %s knob error %.2f -> %.2f cm\n"):format(rig.model,err,after))
            end
            prev,lastError=item,after
            return after
        end
        return err
    end
    return update
end
return S
