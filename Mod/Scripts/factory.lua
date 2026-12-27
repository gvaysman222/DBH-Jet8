local F={active={}}
local P=require("platform_parts")
local function v(o)return o and o:IsValid() end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[DBH-factory] "..s.."\n")end
-- Explicit handles for components made after construction. No reflection edits
-- and no assumption that a Blueprint owns properties named after those slots.
local function view(r)
    local o=r.car
    local h={actor=o}
    for _,k in ipairs({"IsValid","GetAddress","GetActorUpVector","GetActorRightVector","GetActorForwardVector",
        "K2_GetActorLocation","K2_GetActorRotation","GetVelocity","GetWorld","GetFName","GetClass","GetFullName",
        "K2_GetComponentsByClass","AddComponentByClass","IsPlayerControlled","IsLocallyControlled","HasAuthority"}) do
        h[k]=function(_,...)return o[k](o,...)end
    end
    return setmetatable(h,{__index=function(_,k)
        if r.sockets[k] then return r.sockets[k] end
        return o[k]
    end})
end
F.view=view
function F.equip(root,r)
    local jobs
    if r.standalone then
        if not r.network then
            r.park_idle=require("park_idle").attach(root,r)
            r.park_wheels=require("park_wheels").attach(root,r)
        end
        -- Shared modules plus only the relevant independent car-specific bindings.
        jobs={"engine_sound","glassguard","physical","fuelcaps","roofguard","handbrake","seating","optics","blink","finish","instruments","sideview","distance_lod"}
        local extra={Matiz_game={"matiz_shell","matiz_radio","matiz_grip","oil_mount","matiz_finish","innerglass","seat_view","seat_look","body_surface","roof_fit","bumper_query","mount_points","pane_tracks","rain_guard","rain_edge"},
            LC200_game={"lc_shell","lc_hatch","lc_hinge","lc_glass","lc_lights","lc_satin","lc_cabin","lc_mount","lc_wheel","lc_driver","lc_rust","lc_brush","lc_mirrors"},
            Priora_game={"priora_body","priora_mount","priora_systems"}}
        for _,name in ipairs(extra[r.model])do jobs[#jobs+1]=name end
    end
    for _,n in ipairs(jobs) do
        local ok,fn=pcall(function()
            local m=require(n)
            local f,fast=(m.attach or m.install)(root,r)
            if n=="instruments" then r.needles=fast end
            f()
            return f
        end)
        if ok then r.updates[n]=fn else log(r.model.." "..n.." "..tostring(fn)) end
    end
end
function F.destroy(r)
    if r.eyeRelease then pcall(r.eyeRelease)end
    if r.wheelIdle then pcall(r.wheelIdle.reset)end
    if r.base then r.car=r.base end
    P.dispose(r)
end
function F.fast()
    for _,r in pairs(F.active)do
        if r.needles and not r.skipParked and v(r.base)then
            local ok,e=pcall(r.needles)
            if not ok then log("needles "..tostring(e));r.needles=nil end
        end
    end
end
local pass=0
local function runIdle(r)
    if not r.park_idle then return false end
    local pc=require("UEHelpers").GetPlayerController()
    local hand=v(pc)and pc.ItemBaseInHand
    r.inHand=hand and v(hand)or false
    r.phase=r.phase or (r.base:GetAddress()//16)%9
    local skip=r.park_idle(pc,nil,pass)
    if r.park_wheels then r.park_wheels()end
    return skip
end
function F.update()
    pass=pass+1
    for id,r in pairs(F.active) do
        if not v(r.base) then if r.eyeRelease then pcall(r.eyeRelease)end;F.active[id]=nil
        else
            r.skipParked=runIdle(r)
            for k,fn in pairs(r.updates) do
                if not r.skipParked or k=="settle" or k=="distance_lod" or k=="engine_sound" then
                    local ok,e=pcall(fn)
                    if not ok then log(k.." "..tostring(e));r.updates[k]=nil end
                end
            end
        end
    end
end
function F.show(r)
    for _,o in ipairs(r.owned) do if v(o) then o:SetActorHiddenInGame(false) end end
    r.base:SetActorHiddenInGame(false)
    r.schedulerId=r.base:GetAddress()
    F.active[r.schedulerId]=r
end
return F
