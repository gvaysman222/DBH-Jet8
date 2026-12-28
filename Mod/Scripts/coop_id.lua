local I={}
local W=require("coop_wire")
function I.valid(a)return (type(a)=="table" or type(a)=="userdata")and a:IsValid()end
local v=I.valid
function I.same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
function I.clock(pc)
    return math.floor(StaticFindObject("/Script/Engine.Default__GameplayStatics"):GetTimeSeconds(pc)*1000+.5)
end
function I.position(pc)
    local p=pc.PlayerControlled
    if not v(p)then p=pc.Pawn end
    if v(p)then return p:K2_GetActorLocation()end
end
function I.near(a,b,cm)
    return a and b and (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2<cm*cm
end
function I.marker(actor,epoch)
    if not v(actor) then return end
    local sc=StaticFindObject("/Script/Engine.SceneComponent")
    if not v(sc)then return end
    local found,component,info
    for _,e in ipairs(actor:K2_GetComponentsByClass(sc))do
        local c=e:get()
        if v(c) and I.same(c:GetClass(),sc) and I.same(c:GetOwner(),actor)then
            local socket=c.AttachSocketName
            local meta=socket and W.parse(socket:ToString())
            if meta and (not epoch or meta.epoch==epoch)then
                if found then return end
                found,component,info=meta.id,c,meta
            end
        end
    end
    return found,component,info
end
function I.publish(actor,epoch,q)
    assert(v(actor) and actor:HasAuthority())
    local parent=actor.RootComponent
    if not v(parent)then return end
    local t={Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}}
    local c=actor:AddComponentByClass(StaticFindObject("/Script/Engine.SceneComponent"),true,t,false)
    if not v(c)then return end
    local ok=pcall(function()
        assert(c:K2_AttachToComponent(parent,FName(W.name(epoch,q)),0,0,0,false))
        c:SetIsReplicated(true)
        assert(c.bReplicates~=false)
    end)
    if not ok then c:K2_DestroyComponent(c);return end
    pcall(function()actor:FlushNetDormancy();actor:ForceNetUpdate()end)
    return c
end
return I
