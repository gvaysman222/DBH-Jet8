-- World identity is the DBH GUID. No client spawner, name filter or manual roster.
-- All calls run on the existing DBH game-thread scheduler.
local N=require("network")
local M={}
function M.open(root,opts)
    opts=opts or {}
    local api={enabled=true,role="off",reason="off"}
    local ue=opts.ue or require("network_ue")
    local session,peer,token,allowed,vehicles,controller
    local charged,played={},{}
    local failed
    local function status(s)
        if api.reason~=s then
            api.reason=s
            print("[Jet8-mode] "..api.role.." "..s.."\n")
        end
    end
    function api:clientFast()
        if self.role=="client" and peer and peer.fast then peer:fast()end
    end
    function api:host()
        if allowed and session and ue.valid(controller) and controller:HasAuthority()
            and not session.closed and not session.failed then return session end
    end
    function api:canSpawn(pc,gi)
        if self.role=="client" or not self:host() then return false end
        if pc then
            if not ue.same(pc,controller) or not pc:HasAuthority() then return false end
            local s=ue.context(pc,gi)
            return not not (N.admit(s) and s.ready and s.token==token and s.role==api.role and s.world==api.world)
        end
        return true
    end
    function api:close()
        allowed=false
        if peer then pcall(peer.close,peer);peer=nil end
        if session then
            local ok,res,why=pcall(session.close,session)
            if not ok or why then status("close "..tostring(why or res))end
            session=nil
        end
        token=nil;controller=nil;api.world=nil;api.role="off";api.reason="off"
        charged={};played={}
    end
    function api:registerJet(actor)
        if not self:canSpawn() or not ue.valid(actor) or not ue.same(actor:GetWorld(),controller:GetWorld()) then return false end
        local id=ue.jet(actor,true)
        if not id then return false end
        charged[id]=true
        return id
    end
    -- Called only by the authoritative adapter after a committed ignition.
    -- This is a local notification, not an invented network RPC.
    function api:jetEvent(e)
        if not self:canSpawn() or type(e)~="table" or e.world~=api.world or not charged[e.part] or played[e.part] or
            math.type(e.start)~="integer" or e.start<0 or e.sound~=require("jet8").sound then return false end
        played[e.part]=true
        if opts.onJetEvent then opts.onJetEvent(e,self)end
        return true
    end
    local function step(pc,gi)
        local state=ue.context(pc,gi)
        if not state then
            allowed=false
            if token and not ue.valid(controller) then api:close()end
            return false
        end
        if token and (state.token~=token or state.role~=api.role or state.world~=api.world or not ue.same(pc,controller)) then
            api:close()
        end
        local ok,reason=N.admit(state)
        if not ok then
            if token then api:close()end
            api.reason=reason
            return false
        end
        if failed==state.token or not state.ready then allowed=false;return false end
        token=state.token;controller=pc;api.role=state.role;api.world=state.world
        vehicles=vehicles or opts.vehicles or require("standalone")
        if state.role=="client" then
            if not peer then peer=(opts.peer or require("network_peer")).open(root,ue,vehicles,api.jet) end
            peer:update(pc)
            status(peer.error or (next(peer.cars) and "observer" or "waiting for replicated vehicles"))
            return true
        end
        if not session then
            session=assert(vehicles.open(root,pc,state.world,{role=state.role,autosave=20}))
            local count,fail=session:restore()
            assert(count,fail)
            if type(fail)=="table" and next(fail)then error("incomplete restore; no spawner")end
            allowed=true
            if opts.onReady then opts.onReady(session,api,pc,state.world,opts.jet,root)end
        end
        allowed=true
        local updated,problem=session:update()
        if not updated and problem then
            allowed=false
            status("session blocked "..tostring(problem))
            return false
        end
        if opts.onTick then opts.onTick(session,api,pc,state.world,opts.jet,root)end
        status("ready")
        return true
    end
    function api:update(pc,gi)
        local ok,result=pcall(step,pc,gi)
        if not ok then
            allowed=false
            if peer then pcall(peer.close,peer);peer=nil end
            -- Prevent retries of uncertain spawns within this world.
            failed=token
            status("stopped "..tostring(result))
            return false
        end
        return result
    end
    return api
end
return M
