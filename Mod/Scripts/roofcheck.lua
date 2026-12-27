-- Read-only one-shot test. TraceTypeQuery1 is Visibility; the Pawn profile
-- is checked separately because Pawn is an object type, not a trace type.
local T={}
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function v(o) return o and o:IsValid() end
local function log(s) print("[DBH-roof-test] "..s.."\n") end
local color={R=0,G=1,B=0,A=1}
function T.test(pc,rig)
    local data=rig.roofData
    if not data then log(rig.model.." no roofData");return false end
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local c=rig.car
    local p=c:K2_GetActorLocation()
    local f,r,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local function point(x,y,z)
        return vec(p.X+x*f.X+y*r.X+z*u.X,p.Y+x*f.Y+y*r.Y+z*u.Y,p.Z+x*f.Z+y*r.Z+z*u.Z)
    end
    local ids,profiles={},0
    local split=v(rig.deck) and v(rig.surfaceMesh)
    if split then
        ids[rig.surfaceMesh:GetAddress()]=true
        if rig.deck:GetCollisionResponseToChannel(2)~=2 then return false end
    end
    for _,m in ipairs(data.layers) do
        if v(m) then
            ids[m:GetAddress()]=true
            if m:GetCollisionEnabled()==1 and ((split and m:GetCollisionResponseToChannel(18)==2) or (m:GetCollisionResponseToChannel(2)==2 and m:GetCollisionResponseToChannel(3)==2)) then
                profiles=profiles+1
            end
        end
    end
    local function probe(x,y,z,capsule)
        local hit={}
        local yes
        if capsule then
            yes=sys:CapsuleTraceSingle(pc,point(x,y,z+132),point(x,y,z+51),30,84,0,false,{},0,hit,true,color,color,0)
        else
            yes=sys:LineTraceSingle(pc,point(x,y,z+26),point(x,y,z-52),0,false,{},0,hit,true,color,color,0)
        end
        if not yes then return false,"miss" end
        local ok,m=pcall(function() return hit.Component:get() end)
        if not ok or not v(m) then return false,"component unavailable" end
        if not ids[m:GetAddress()] then return false,m:GetFullName() end
        return true
    end
    local boxes=data.boxes
    local mid=boxes[math.ceil(#boxes/2)]
    local first,last=boxes[1],boxes[#boxes]
    local points={{first[1],0,first[3]},{last[1],0,last[3]},{mid[1],0,data.jet[2]},
        {mid[1],-38,data.jet[2]},{mid[1],38,data.jet[2]}}
    local counts={0,0}
    for k=1,2 do
        for i,b in ipairs(points) do
            local ok,yes,why=pcall(probe,b[1],b[2],b[3],k==2)
            if ok and yes then counts[k]=counts[k]+1
            else
                log(("%s %s point=%d %s"):format(rig.model,k==1 and "ray" or "capsule",i,tostring(ok and why or yes)))
                if not ok then break end
            end
        end
    end
    log(("%s surface=%d/%d ray=%d/%d capsule=%d/%d"):format(rig.model,profiles,#boxes,counts[1],#points,counts[2],#points))
    return profiles==#boxes and counts[1]==#points and counts[2]==#points
end
return T
