-- A slot says where a part is. Its actor (including while carried) says
-- which model it is. The table lasts for one connection, never a save.
local P={}
local function v(a)return a and a:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function destroy(m)if v(m)then m:K2_DestroyComponent(m)end end
function P.remove(p)
    pcall(destroy,p.mesh)
    for _,t in ipairs(p.hidden or {})do
        if v(t[1])then t[1]:SetVisibility(t[2],false);t[1]:SetHiddenInGame(t[3],false)end
    end
end
function P.new()
    local pool={}
    local held={}
    function pool.sweep(world)
        for id,g in pairs(held)do
            if not v(g.actor) or not same(g.actor:GetWorld(),world) then
                for _,p in pairs(g.nodes)do pcall(P.remove,p)end
                held[id]=nil
            else
                for _,p in pairs(g.nodes)do
                    for _,t in ipairs(p.hidden)do
                        if v(t[1]) and t[1]:IsVisible()then t[1]:SetVisibility(false,false)end
                    end
                end
            end
        end
    end
    function pool.owns(a)
        local g=held[a:GetAddress()]
        return g and same(g.actor,a)
    end
    function pool.keep(p,name)
        if not p.slot or not v(p.mesh) or not v(p.item) or not v(p.item.RootMeshComponent) then return false end
        local key=p.item:GetAddress()
        local g=held[key]
        if not g or not same(g.actor,p.item) then g={actor=p.item,nodes={}};held[key]=g end
        local m=p.mesh
        if not same(m:GetAttachParent(),p.item.RootMeshComponent) then
            if not m:K2_AttachToComponent(p.item.RootMeshComponent,FName("None"),0,0,0,false)then return false end
            m:K2_SetRelativeLocationAndRotation({X=0,Y=0,Z=0},{Pitch=0,Yaw=-90,Roll=0},false,{},true)
        end
        if p.displayScale then
            local s=p.displayScale
            m:SetRelativeScale3D({X=s,Y=s,Z=s})
        end
        g.nodes[name]=p
        return true
    end
    function pool.take(a,name,key)
        local id=a:GetAddress()
        local g=held[id]
        if not g or not same(a,g.actor)then return end
        local n=name
        if not g.nodes[n] and key:match("^CarSeat")then
            for k in pairs(g.nodes)do if k:match("^Seat_")then n=k;break end end
        end
        if not g.nodes[n]then
            local k,p=next(g.nodes)
            if p and p.slot==key and not next(g.nodes,k)then n=k end
        end
        local p=g.nodes[n]
        if p then
            g.nodes[n]=nil
            if not next(g.nodes)then held[id]=nil end
            if v(p.mesh)then return p end
            P.remove(p)
        end
    end
    function pool.close()
        for id,g in pairs(held)do
            for _,p in pairs(g.nodes)do pcall(P.remove,p)end
            held[id]=nil
        end
    end
    return pool
end
return P
