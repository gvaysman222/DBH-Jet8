local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[Pit-shell] "..s.."\n")end
function M.run(root,pc,r)
    local c=r.car
    local function scan(n,m)
        if not v(m)then return end
        local ch={}
        for i=0,25 do if m:GetCollisionResponseToChannel(i)==2 then ch[#ch+1]=i end end
        log(("%s %s type=%d mode=%d mask=%s"):format(n,m:GetFName():ToString(),m:GetCollisionObjectType(),m:GetCollisionEnabled(),table.concat(ch,",")))
    end
    local m=c.StaticMesh_0
    local l,t=m.RelativeLocation,m.RelativeRotation
    log(("stock xyz %.2f %.2f %.2f yaw %.2f parent %s mesh=%s"):format(l.X,l.Y,l.Z,t.Yaw,m:GetAttachParent():GetFName():ToString(),m.StaticMesh:GetFName():ToString()))
    require("roofcheck").test(pc,r)
    scan("chassis",c.VehicleMesh);scan("stock",c.StaticMesh_0);scan("guard",r.roofData.layers[1]);scan("JET",c.FlightReactor.ShapeComponent)
    for _,k in ipairs({"Body","Roof","Hood","Door_FL","Chassis"})do
        local a=r.parts[k]
        if a and v(a.item)then
            scan(k,a.mesh)
            local d=a.item.MaterialDynComponent
            if v(d)then d.ListDynParam:ForEach(function(_,entry)
                local x=entry:get()
                if x.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()=="Rust and wear" then log(k.." rust="..x.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81)end
            end)end
        end
    end
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local function pos(i,j,k)return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)end
    local function check(n,a,b)
        local h,t={},{R=0,G=0,B=0,A=1}
        if sys:LineTraceSingle(pc,a,b,0,false,{},0,h,true,t,t,0) then
            local q=h.ImpactPoint
            log(n.." "..(v(h.Component)and h.Component:get():GetFName():ToString()or "-").." z="..("%.1f"):format((q.X-p.X)*z.X+(q.Y-p.Y)*z.Y+(q.Z-p.Z)*z.Z))
        else log(n.." miss")end
    end
    for _,i in ipairs({-105,-65,-30,15})do check("roof "..i,pos(i,10,224),pos(i,10,106))end
    for _,i in ipairs({-135,118})do for _,s in ipairs({-1,1})do check("fender "..i.."/"..s,pos(i,120*s,66),pos(i,42*s,66))end end
end
return M
