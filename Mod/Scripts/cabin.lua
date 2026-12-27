local L={}
local function v(o) return o and o:IsValid() end
local function same(a,b) return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
function L.new(car,cut)
    local pc=require("UEHelpers")
    local slot=car.CarMotorV2
    local initial=slot.CanBeRemoved
    local disabled={}
    local lastId
    local function release()
        if v(slot) then slot.CanBeRemoved=initial end
        for _,k in ipairs(disabled) do
            if v(k[1]) then k[1]:SetCollisionEnabled(k[2]) end
        end
        disabled={};lastId=nil
    end
    local function inside(p)
        if not v(p) or not v(car) then return false end
        if same(p.Pawn,car) then return true end
        for _,key in ipairs({"CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2"}) do
            local s=car[key]
            if v(s) then
                local a=s.AttachedCarEquipableActor
                if v(a) and (same(a.PlayerController,p) or same(a.PlayerOnSeat,p.Pawn)) then return true end
            end
        end
        if not v(p.PlayerCameraManager) then return false end
        local a=car:K2_GetActorLocation()
        local q=p.PlayerCameraManager:GetCameraLocation()
        local function dot(b) return (q.X-a.X)*b.X+(q.Y-a.Y)*b.Y+(q.Z-a.Z)*b.Z end
        local x=dot(car:GetActorForwardVector())
        return x<cut-2 and x>-155 and math.abs(dot(car:GetActorRightVector()))<(cut>100 and 91 or 76)
            and dot(car:GetActorUpVector())<(cut>100 and 191 or 150)
    end
    local function update()
        if not v(car) or not v(slot) then return end
        local p=pc.GetPlayerController()
        if not inside(p) then if lastId then release() end;return false end
        local motor=slot.AttachedCarEquipableActor
        local id=v(motor) and motor:GetAddress() or -1
        if lastId~=id then
            if lastId then release() end
            local function collect(m)
                if v(m) then local z=m:GetCollisionEnabled()
                    if z==1 or z==3 then disabled[#disabled+1]={m,z,z==1 and 0 or 2} end
                end
            end
            collect(slot.ShapeComponent)
            if v(motor) then
                for _,x in ipairs(motor:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.PrimitiveComponent"))) do collect(x:get()) end
            end
            lastId=id
        end
        slot.CanBeRemoved=false
        for _,k in ipairs(disabled) do if v(k[1]) and k[1]:GetCollisionEnabled()~=k[3] then k[1]:SetCollisionEnabled(k[3]) end end
        return true,#disabled
    end
    return update,release
end
return L
