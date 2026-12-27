-- Jet8 v0.4-dev. All times are integer milliseconds on the host game clock.
-- The host adapter supplies authoritative IDs, attachment and driver checks.
-- This module touches no Unreal objects and does not persist UI/object names as IDs.
local Jet = {
    -- One continuous stereo file. Markers do not start or stop any audio.
    sound = "Audio/Jet8.wav", voice = 4200, whistle = 5730,
    launch = 6060, firstGone = 6630, question = 7580, gone = 8250,
    outro = 8740, duration = 8900,
    up_cm_s = 24000, forward_cm_s = 9500
}
local function id(v) return type(v)=="string" and #v>0 end
local function time(t) return math.type(t)=="integer" and t>=0 end
local function copy(x) local y={} for k,v in pairs(x) do y[k]=v end return y end

-- save(id, state) must commit the state before returning true.
-- A missing record is never considered a fresh item by the boost handler.
function Jet.host(save)
    assert(type(save)=="function", "host persistence is required")
    local records, mounted, active, busy = {}, {}, {}, {}
    local api={}
    local function commit(part, state)
        if busy[part] then return false end
        busy[part]=true
        local ok,written=pcall(save,part,state)
        if ok and written==true then records[part]=state end
        busy[part]=nil
        return ok and written==true
    end
    function api.add_new(part)
        if not id(part) or records[part] then return false end
        return commit(part,"charged")
    end
    function api.restore(part,state)
        if not id(part) or records[part] or busy[part] then return false end
        if state~="charged" and state~="spent" then return false end
        records[part]=state
        return true
    end
    function api.get(part)
        if active[part] then return "warming" end
        return records[part]
    end
    function api.mount(part,car)
        if not records[part] or mounted[part] or busy[part] or not id(car) then return false end
        for _,v in pairs(mounted) do if v==car then return false end end
        mounted[part]=car
        return true
    end
    function api.remove(part)
        if not mounted[part] or busy[part] then return false end
        -- An interrupted burn cannot transfer an impulse to another chassis.
        mounted[part],active[part]=nil,nil
        return true
    end
    function api.allow_refuel(part)
        return not records[part]  -- pass stock items through
    end
    function api.boost(part,car,driver_ok,t)
        if not records[part] then return "stock" end
        if driver_ok~=true or not id(car) or mounted[part]~=car or not time(t) then return "deny" end
        if busy[part] or records[part]~="charged" then return "deny" end
        -- Reserve once before sending any sound, particle or impulse.
        if not commit(part,"spent") then return "save_failed" end
        local event={part=part,car=car,start=t,sound=Jet.sound}
        active[part]=event
        return "ignite",copy(event)
    end
    function api.tick(part,car,t,fx,fy)
        local e=active[part]
        if not e or not time(t) or t-e.start<Jet.launch then return nil end
        if car~=e.car or mounted[part]~=car then
            active[part]=nil
            return nil
        end
        local len=math.sqrt(fx*fx+fy*fy)
        if not (len>0.001 and len<math.huge) then fx,fy,len=0,0,1 end
        active[part]=nil
        -- World Z, plus the car's horizontal heading. Apply once, on host only.
        return {part=part,car=car,x=Jet.forward_cm_s*fx/len,
                y=Jet.forward_cm_s*fy/len,z=Jet.up_cm_s}
    end
    return api
end

-- A peer only presents audio. Use synchronized server time, including late joins.
function Jet.listener()
    local seen={}
    return function(e,t)
        if type(e)~="table" or not id(e.part) or not id(e.car) or not time(t)
           or not time(e.start) or e.sound~=Jet.sound or seen[e.part] then return nil end
        local offset=t-e.start
        if offset<0 or offset>=Jet.duration then return nil end
        seen[e.part]=true
        return Jet.sound,offset
    end
end
return Jet

