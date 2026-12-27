local M={}
local function v(o)return o and o:IsValid()end
local function log(s)print("[Pit-eye] "..s.."\n")end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.lookTick then return r.lookTick end
    local helper=require("UEHelpers")
    local seat=r.car.CarSeatDriver
    local car=r.base or r.car
    local neck=FName("neck_01")
    local head=FName("head")
    local hidden
    local prior=r.eyeRelease
    local function restore()
        if v(hidden) and hidden:IsBoneHiddenByName(neck)then hidden:UnHideBoneByName(neck)end
        if hidden then log("neck released")end
        hidden=nil
    end
    r.eyeRelease=function()restore();if prior then prior()end end
    local seen=false
    local function update()
        if not v(car) or not v(seat)then restore();return end
        local offset=seat.VehicleCameraOffset
        if math.abs(offset.X-10)+math.abs(offset.Y-4.4)+math.abs(offset.Z-80.5)>.03 then
            seat.VehicleCameraOffset={X=10,Y=4.4,Z=80.5}
        end
        local a=seat.AttachedCarEquipableActor
        if not v(a) or not v(a.PlayerOnSeat)then restore();seen=false;return end
        local m=a.PlayerOnSeat.Mesh
        local pc=helper.GetPlayerController()
        if not v(m) or not v(pc) or not v(pc.Pawn) or pc.Pawn:GetAddress()~=car:GetAddress() or not v(pc.PlayerCameraManager)then restore();return end
        local eye=pc.PlayerCameraManager:GetCameraLocation()
        local h=m:GetSocketLocation(head)
        local d=(eye.X-h.X)^2+(eye.Y-h.Y)^2+(eye.Z-h.Z)^2
        if d>34^2 then restore();seen=false;return end
        if hidden and (not v(hidden) or hidden:GetAddress()~=m:GetAddress()) then restore()end
        if m:GetBoneIndex(neck)>=0 and not m:IsBoneHiddenByName(neck)then
            hidden=m
            m:HideBoneByName(neck,0)
        end
        if not seen then
            log(("driver offset applied distance=%.2f neck=%s"):format(math.sqrt(d),tostring(m:IsBoneHiddenByName(neck))))
            seen=true
        end
    end
    r.lookTick=update
    return update
end
function M.test(root,pc,r)
    if not r.lookTick then
        local old=r.seating
        local update=M.attach(root,r)
        r.seating=function()if old then old()end;update()end
    end
    r.lookTick()
    local q=r.car.CarSeatDriver.VehicleCameraOffset
    log(("camera set %.1f %.1f %.1f"):format(q.X,q.Y,q.Z))
end
return M
