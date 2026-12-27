local M={}
local function v(o)return o and o:IsValid()end
function M.test(root,pc,r)
    local f=io.open(root.."state/weather-m.txt","r")
    local op=f and f:read("l")
    if f then f:close()end
    if op=="fit" then require("rain_guard").test(root,pc,r);return end
    if op=="detail" then require("rain_details").run(root,pc,r);return end
    if op=="audit" then require("rain_test").run(root,pc,r);return end
    local function printname(s)
        local k=s:lower()
        if k:find("rain") or k:find("weather") or k:find("precip") or k:find("occlu") or k:find("puddle") or k:find("splash") then
            print("[Pit-wet] "..s.."\n")
        end
    end
    for _,cls in ipairs({"NiagaraComponent","ParticleSystemComponent","NiagaraSystem","BlueprintGeneratedClass"})do
        for _,q in ipairs(FindAllOf(cls) or {})do if v(q)then printname(q:GetFullName())end end
    end
    for _,entry in ipairs(r.car:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.ActorComponent")))do
        local c=entry:get()
        if v(c)then printname(c:GetFullName())end
    end
end
return M
