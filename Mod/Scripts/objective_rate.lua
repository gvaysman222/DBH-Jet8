-- DBH build 27519596 only. Reuse the existing *display* delegate. Never
-- schedule a new task on a widget with a missing, paused or changed timer.
local M={}
local target,old
local fn="CustomEvent"
local period=.05
local function sys()return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")end
local function interval(lib,o)
    if not o or not o:IsValid()or not lib:K2_IsTimerActive(o,fn)then return end
    return lib:K2_GetTimerElapsedTime(o,fn)+lib:K2_GetTimerRemainingTime(o,fn)
end
local function near(a,b)return a and math.abs(a-b)<.00001 end
function M.restore()
    if not target then return end
    local lib=sys()
    if near(interval(lib,target),period)then lib:K2_SetTimer(target,fn,old,true,0,0)end
    target,old=nil,nil
end
function M.start(pc)
    if target and target:IsValid()then return false end
    target,old=nil,nil
    local lib=sys()
    if not pc or not pc:IsValid()or not lib:IsStandalone(pc)then return false end
    local found
    for _,o in ipairs(FindAllOf("WP_Objectifs_C")or {})do
        if o:IsValid()and o:GetFullName():match("%.HUD_C_%d+%.WidgetTree_%d+%.WP_Objectifs$")and near(interval(lib,o),.008333)then
            if found then return false end
            found=o
        end
    end
    if not found then return false end
    target,old=found,interval(lib,found)
    lib:K2_SetTimer(found,fn,period,true,0,0)
    if not near(interval(lib,found),period)then M.restore();return false end
    return true
end
return M
