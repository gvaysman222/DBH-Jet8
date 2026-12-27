local M={channel=18}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function world(c)
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    return function(i,j,k)return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)end
end
function M.attach(root,r,channel)
    if r.model~="Matiz_game" or not r.glassData or not r.roofData then return function()end end
    channel=channel or M.channel
    if not channel then return function()end end
    for _,m in ipairs(r.roofData.layers)do if v(m) then m:SetCollisionResponseToChannel(channel,2)end end
    for _,g in pairs(r.glassData)do
        for _,m in ipairs(g.boxes)do if v(m) then m:SetCollisionResponseToChannel(channel,2)end end
    end
    r.weatherChannel=channel
    return function()end
end
local function probe(pc,r)
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local pos=world(r.car)
    local t={R=0,G=0,B=0,A=1}
    local function hit(i,j,k,x,y,z)
        local h={}
        if sys:LineTraceSingle(pc,pos(i,j,k),pos(x,y,z),3,false,{},0,h,true,t,t,0)then
            local obj=h.Component:get()
            if v(obj) then
                local owner=obj:GetOwner()
                for n=1,5 do
                    if not v(owner) then break end
                    if owner:GetAddress()==r.car:GetAddress()then return 1 end
                    owner=owner:GetAttachParentActor()
                end
            end
        end
        return 0
    end
    local roof,front,back,side=0,0,0,0
    for _,j in ipairs({-44,-23,0,23,44})do
        for i=-95,25,10 do roof=roof+hit(i,j,220,i,j,115)end
        for _,s in ipairs({.13,.37,.65,1,1.4,1.9})do
            front=front+hit(165,j,97+145*s,20,j,97)
            back=back+hit(-205,j,97+125*s,-80,j,97)
        end
    end
    for _,j in ipairs({-1,1})do for _,i in ipairs({-90,-70,-50,-15,0,23})do side=side+hit(i,121*j,128,i,30*j,91)end end
    print(("[Pit-water] ch=%s roof %d/65 front %d/30 rear %d/30 sides %d/12\n"):format(tostring(r.weatherChannel),roof,front,back,side))
end
function M.test(root,pc,r)
    if not r.weatherChannel then
        local ch=M.channel
        print("[Pit-water] trace=3 channel="..tostring(ch).."\n")
        probe(pc,r)
        M.attach(root,r,ch)
    end
    local f=io.open(root.."state/wet-edge.txt","r")
    if f then local k=f:read("l");f:close()
        if k=="edge" then require("rain_edge").attach(root,r)
        elseif k=="flow" then require("rain_flow").test(root,pc,r) end
    end
    probe(pc,r)
end
return M
