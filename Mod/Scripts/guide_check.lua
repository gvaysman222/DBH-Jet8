local T={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function T.test(root,pc,r)
    local f=io.open(root.."state/trim-test.txt","r")
    local cmd=f and f:read("l")
    if f then f:close()end
    if cmd=="fit" then require("bumper_query").attach(root,r)end
    if cmd=="read" then require("trim_read").test(root,pc,r)end
    local c=r.car
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local function pos(i,j,k)return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)end
    for _,pair in ipairs({{"Bumper_F",1},{"Bumper_R",-1}})do
        local key,s=table.unpack(pair)
        local a=r.parts[key]
        local d=a.item.MaterialDynComponent
        local rust=-1
        if v(d)then d.ListDynParam:ForEach(function(_,entry)
            local w=entry:get()
            if w.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()=="Rust and wear"then rust=w.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81 end
        end)end
        local o=a.item.RootMeshComponent
        local q=a.mesh:K2_GetComponentLocation()
        local function rel(b)return (q.X-p.X)*b.X+(q.Y-p.Y)*b.Y+(q.Z-p.Z)*b.Z end
        print(("[Pit-trim] %s %s %.5f root=%s type=%d mode=%d xyz %.1f %.1f %.1f\n"):format(key,a.item:GetFName():ToString(),rust,o:GetFName():ToString(),o:GetCollisionObjectType(),o:GetCollisionEnabled(),rel(x),rel(y),rel(z)))
        for _,k in ipairs({26,37,48})do
            local targets={}
            for _,j in ipairs({-56,-32,0,32,56})do
                local h,t={},{R=0,G=0,B=0,A=1}
                local name="-"
                if sys:LineTraceSingle(pc,pos(s*225,j,k),pos(s*129,j,k),0,false,{},0,h,true,t,t,0)then
                    local m=h.Component:get()
                    if v(m)then name=m:GetOwner():GetAddress()==a.item:GetAddress() and "yes" or m:GetOwner():GetClass():GetFName():ToString()end
                end
                targets[#targets+1]=name
            end
            print("[Pit-trim] z="..k.." "..table.concat(targets," ").."\n")
        end
    end
end
return T
