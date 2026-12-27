-- Observer only: no actor spawn, writes to game state, RPC, files or impulses.
local P={}
local N=require("network")
function P.open(root,ue,vehicles)
    local peer={cars={},jets={},tick=0}
    local defs=N.layouts(root)
    local candidates,actors={},{}
    local function remove(key)
        local p=peer.cars[key]
        if p then vehicles.unbind(p.rig);peer.cars[key]=nil end
    end
    local function hide(id)
        if peer.jets[id]then peer.jets[id].release();peer.jets[id]=nil end
    end
    function peer:close()
        for id in pairs(self.jets)do hide(id)end
        for k in pairs(self.cars)do remove(k)end
        self.tick=0;candidates={};actors={}
    end
    function peer:update(pc)
        local world=pc:GetWorld()
        if self.tick%8==0 then
            candidates=ue.discover(pc,defs)
            actors=ue.jets(pc)
            for k,p in pairs(self.cars)do
                local m=candidates[k]
                if not m or m.model~=p.model or m.id~=p.id or not ue.same(m.base,p.base) then remove(k) end
            end
            for id in pairs(self.jets)do if not actors[id]then hide(id)end end
        end
        self.tick=self.tick+1
        for key,m in pairs(candidates)do
            if not ue.car(m.base,world) then remove(key);candidates[key]=nil
            else
                local p=self.cars[key]
                local slots=ue.slots(m)
                if not next(slots) then remove(key)
                elseif not p then
                    local rig,err=vehicles.bind(root,m.base,m.model,slots,m.id or "local-"..tostring(key),true)
                    if rig then
                        self.cars[key]={rig=rig,base=m.base,slots=slots,model=m.model,id=m.id}
                        self.error=nil
                        print(("[Jet8-peer] %s matched %d mounts\n"):format(m.model,m.score))
                    else self.error=err end
                else
                    for k in pairs(p.slots)do if not slots[k]then p.slots[k]=nil end end
                    for k,v in pairs(slots)do p.slots[k]=v end
                    p.rig.refresh()
                end
            end
        end
        for id,a in pairs(actors)do
            if ue.jet(a,false)~=id or not ue.same(world,a:GetWorld()) then hide(id);actors[id]=nil
            else
                local parent=a:GetAttachParentActor()
                local p=ue.valid(parent) and self.cars[parent:GetAddress()]
                local car=p and p.base
                local old=self.jets[id]
                if old and (not ue.same(a,old.actor) or (car and not ue.same(old.car,car)) or (not car and old.car)) then hide(id)end
                if not self.jets[id] then
                    local release=ue.showJet(root,a,car,p and p.model)
                    if release then self.jets[id]={actor=a,car=car,release=release} end
                end
            end
        end
    end
    return peer
end
return P
