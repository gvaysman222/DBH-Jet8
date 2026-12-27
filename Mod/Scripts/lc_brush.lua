local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function level(o)
    local dyn=o.MaterialDynComponent
    if not v(dyn)then return end
    local wear
    dyn.ListDynParam:ForEach(function(_,entry)
        local e=entry:get()
        if e.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()=="Rust and wear"then wear=e.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81 end
    end)
    return wear
end
function M.attach(root,r)
    if r.lcBrush then return r.lcBrush end
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local helper=require("UEHelpers")
    local t={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local list={}
    for _,tag in ipairs({"L","R"})do
        local p=r.parts["Mirror_"..tag]
        if p and v(p.item)and v(p.mesh) then
            local q=p.item:AddComponentByClass(cls,true,t,false)
            q:SetCollisionEnabled(0);q:SetGenerateOverlapEvents(false)
            assert(q:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
            q:K2_SetRelativeLocation(vec(tag=="L"and 14.5 or -14.5,-6,7.9),false,{},true)
            q:SetBoxExtent(vec(13.2,9.3,10.4),false)
            q:SetCollisionObjectType(16);q:SetCollisionResponseToAllChannels(0)
            q:SetCollisionResponseToChannel(3,2);q:SetCollisionResponseToChannel(16,2)
            list[#list+1]={m=q,p=p,tag=tag}
        end
    end
    local function tick(audit)
        local pc=helper.GetPlayerController()
        local hand=v(pc)and pc.ItemBaseInHand
        local brush=hand and v(hand)and hand:GetClass():GetFName():ToString():find("RustBrush",1,true)~=nil or false
        for _,q in ipairs(list)do
            if v(q.m)and v(q.p.item)then
                local act=brush and v(q.p.item:GetAttachParentActor())
                if act~=q.active then q.m:SetCollisionEnabled(act and 1 or 0);q.active=act end
                if audit or act then
                    local wear=level(q.p.item)
                    if audit or (wear and (not q.level or math.abs(wear-q.level)>.08))then
                        print(("[LC-brush] %s %s wear=%s active=%s\n"):format(q.tag,q.p.item:GetFName():ToString(),tostring(wear),tostring(act)))
                        q.level=wear
                    end
                end
            end
        end
    end
    r.lcBrush=tick;r.brushTargets=list
    return tick
end
function M.test(root,pc,r)
    local fn=M.attach(root,r)
    local state=r.lcLive
    if not state.active.brush then state.order[#state.order+1]="brush";state.active.brush=fn end
    fn(true)
end
return M
