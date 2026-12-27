local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.test(root,pc,r)
    if not r.rainLoop then
        local old=r.glassguard
        r.glassguard=function()if old then old()end;r.rainTick()end
        r.rainLoop=true
    end
    local f=io.open(root.."state/extra-weather.txt","r")
    if f then local k=f:read("l");f:close()
        if k=="final"then require("track_trial").run(root,pc,r)end
    end
    local c=r.car
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local function pos(i,j,k)return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)end
    local ids={}
    local function add(o,n)if v(o) then ids[o:GetAddress()]=n end end
    for _,m in ipairs(r.roofData.layers)do add(m,"roof")end
    for k,g in pairs(r.glassData)do for _,m in ipairs(g.boxes)do add(m,k)end end
    add(r.surfaceMesh,"body");add(r.deck,"deck");add(c.VehicleMesh,"chassis")
    for _,m in ipairs(r.rainScreens or {})do add(m,"seal")end
    for _,channel in ipairs({0,3})do
        local results={}
        local function run(a,b)
            local h,t={},{R=0,G=0,B=0,A=1}
            local name="MISS"
            if sys:LineTraceSingle(pc,a,b,channel,false,{},0,h,true,t,t,0)then
                local o=h.Component:get()
                name=ids[o:GetAddress()] or o:GetOwner():GetClass():GetFName():ToString()
            end
            if name:find("Interior") or name=="MISS" then
                local function dot(a1,b1)return (a1.X-p.X)*b1.X+(a1.Y-p.Y)*b1.Y+(a1.Z-p.Z)*b1.Z end
                print(("[Pit-drop] %s %.1f %.1f %.1f"):format(name,dot(a,x),dot(a,y),dot(a,z)).."\n")
            end
            results[name]=(results[name] or 0)+1
        end
        for _,j in ipairs({-44,-23,0,23,44})do
            for i=-95,25,10 do run(pos(i,j,220),pos(i,j,115))end
            for _,s in ipairs({.13,.37,.65,1,1.4,1.9})do
                run(pos(165,j,97+145*s),pos(20,j,97))
                run(pos(-205,j,97+125*s),pos(-80,j,97))
            end
        end
        for _,j in ipairs({-1,1})do for _,i in ipairs({-90,-70,-50,-15,0,23})do run(pos(i,121*j,128),pos(i,30*j,91))end end
        local names={}
        for k,n in pairs(results)do names[#names+1]=k.."="..n end
        print("[Pit-flow] "..channel.." "..table.concat(names," ").."\n")
    end
end
return M
