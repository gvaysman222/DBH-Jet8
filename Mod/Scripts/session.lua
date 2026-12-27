local Jet=require("jet8")
local Ledger=require("ledger")
local M={}
-- One session per authoritative world. The adapter must verify every physical
-- attachment and pass a trusted driver decision. Never accept IDs from clients.
function M.open(folder,world,iofx,limits)
    local save,db=Ledger.open(folder,world)
    if not save then return nil,db end
    local host=Jet.host(save)
    for id,state in pairs(db) do assert(host.restore(id,state)) end
    local active={}
    local api={get=host.get,allow_refuel=host.allow_refuel,
        register=host.add_new,mount=host.mount}
    function api.detach(part)
        if not host.remove(part) then return false end
        active[part]=nil
        return true
    end
    function api.press(part,car,driver,t)
        local result,event=host.boost(part,car,driver,t)
        if event then
            event.world=world
            active[part]={car=car,start=t}
            iofx.ignite(event)
        end
        return result
    end
    function api.update(t)
        for part,task in pairs(active) do
            local car,x,y=iofx.attachment(part)
            if car~=task.car or t<task.start or t-task.start>=Jet.duration then
                api.detach(part)
            elseif t-task.start>=Jet.launch then
                active[part]=nil
                if type(x)~="number" or type(y)~="number" then
                    host.remove(part)
                else
                    local v=host.tick(part,car,t,x,y)
                    if v then
                        v.x,v.y,v.z=v.x*limits.forward/Jet.forward_cm_s,
                            v.y*limits.forward/Jet.forward_cm_s,limits.up
                        iofx.impulse(v)
                    end
                end
            end
        end
    end
    return api
end
function M.peer(world,play)
    local receive=Jet.listener()
    return function(e,now)
        if type(e)~="table" or e.world~=world then return false end
        local sound,offset=receive(e,now)
        if not sound then return false end
        play(sound,offset,e)
        return true
    end
end
return M
