local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function mix(t)return t*t*(3-2*t)end
function M.attach(root,r)
    if r.model~="Priora_game"then return function()end end
    local c,seat=r.car,r.car.CarSeatDriver
    local helper=require("UEHelpers")
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local slide=0
    local function update()
        local state=r.prioraState
        if not state or not v(c)or not v(seat)then return end
        local pc=helper.GetPlayerController()
        local target=0
        if state.firstPerson and v(pc)and v(pc.PlayerCameraManager)and v(pc.Pawn)and pc.Pawn:GetAddress()==c:GetAddress()then
            local delta=(pc.PlayerCameraManager:GetCameraRotation().Yaw-c:K2_GetActorRotation().Yaw+180)%360-180
            target=mix(math.min(1,math.max(0,(-delta-15)/43)))
        end
        local dt=math.max(.002,math.min(.1,clock:GetWorldDeltaSeconds(c)))
        slide=slide+(target-slide)*(1-math.exp(-dt*23))
        if math.abs(slide-target)<.002 then slide=target end
        local x,y,z=11.5+14*slide,6.5-2*slide,72.8+8.8*slide
        local a=seat.VehicleCameraOffset
        state.camera.X=x;state.camera.Y=y;state.camera.Z=z
        if math.abs(x-a.X)+math.abs(y-a.Y)+math.abs(z-a.Z)>.04 then seat.VehicleCameraOffset=vec(x,y,z)end
    end
    return update
end
return M
