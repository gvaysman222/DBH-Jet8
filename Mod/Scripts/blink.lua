local B={}
local function v(o)return o and o:IsValid()end
function B.read(car)
    if not v(car) or not v(car.CarBatteryV2) then return false,false end
    local b=car.CarBatteryV2.AttachedCarEquipableActor
    if not v(b) or b.CapacityLeft<=0 or not car.IsLightBlink then return false,false end
    local side=car["Light Indicator"]
    if car["Is Light Warnings"] or side==3 then return true,true end
    local slot=car.CarDashboardV2
    local a=v(slot) and slot.AttachedCarEquipableActor
    if a and v(a) and a.IsIndicatorLeftOn~=a.IsIndicatorRightOn then
        return a.IsIndicatorLeftOn==true,a.IsIndicatorRightOn==true
    end
    return side==1,side==2
end
function B.attach(root,r)
    local update=require("indicators").attach(root,r)
    return function()return update(B.read(r.car))end
end
return B
