local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.attach(root,r)
    if r.model~="Matiz_game" or not r.glassData then return function()end end
    if r.rainTick then return r.rainTick end
    local boxes,sliders={},{}
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local function sheet(owner,parent,p,extent,edge)
        local m=owner:AddComponentByClass(cls,true,tm,false)
        m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
        assert(m:K2_AttachToComponent(parent,FName("None"),0,0,0,false))
        m:K2_SetRelativeLocation(p,false,{},true)
        m:SetBoxExtent(extent,false);m:SetCollisionObjectType(1)
        m:SetCollisionResponseToAllChannels(0)
        m:SetCollisionResponseToChannel(18,2)
        if edge then m:SetCollisionResponseToChannel(3,2)end
        m:SetCollisionEnabled(1)
        boxes[#boxes+1]=m
        return m
    end
    -- Close the thin gaps at the two roof headers. Leave the openings operable.
    sheet(r.car,r.car.VehicleMesh,vec(-115,0,132),vec(7.5,53,2),true)
    sheet(r.car,r.car.VehicleMesh,vec(31,0,130),vec(5,52,1.5),true)
    sheet(r.car,r.car.VehicleMesh,vec(-42,0,134),vec(75,54,4),false)
    for k,g in pairs(r.glassData)do
        for i,b in ipairs(g.boxes)do
            local t=b:GetScaledBoxExtent()
            local m=sheet(g.p.item,b,vec(0,0,2.4),vec(t.X+.6,t.Y+1.4,4.2),false)
            sliders[#sliders+1]={m=m,src=b,g=g}
        end
    end
    local function tick()
        for _,q in ipairs(sliders)do
            if v(q.m) and v(q.src) then
                local on=q.src:GetCollisionEnabled()==1
                if on~=q.on then q.m:SetCollisionEnabled(on and 1 or 0);q.on=on end
                if on and q.g.slider then
                    local t=q.src:GetScaledBoxExtent()
                    if q.h~=t.Y then q.m:SetBoxExtent(vec(t.X+.6,t.Y+.45,4.2),false);q.h=t.Y end
                end
            end
        end
    end
    r.rainScreens,r.rainTick=boxes,tick
    tick()
    return tick
end
return M
