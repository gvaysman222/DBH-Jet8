local M={}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function delta(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
local function at(p,x,y,z,i,j,k)
    return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)
end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.markers then return r.markers end
    local c,org=r.car,r.origin
    local cfg=assert(loadfile(root.."Platforms/Matiz_game.lua","t",{}))()
    local defs=assert(loadfile(root.."Platforms/MatizSlots.lua","t",{}))()
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local points,seen={},{}
    local function register(s,name,base)
        if not v(s) or not defs[name] then return end
        local function add(m)
            if not v(m) or not m:IsA(box) or seen[m:GetAddress()] or m:GetAddress()==s:GetAddress()then return end
            seen[m:GetAddress()]=true
            points[#points+1]={m=m,s=s,name=name,b=defs[name],base=base,wheel=name:find("^Wheel_"),
                service=name=="Engine" or name=="Battery" or name=="Radiator"}
        end
        add(s.ShapeComponent);add(s.Shape)
    end
    for _,q in ipairs(cfg.mounts)do
        if q.part>=0 and q.key~="CarStarterV2" and q.node~="JET" and q.node~="FuelDoor" then
            local name=q.node
            local base
            if name=="Hood" or name=="Hatch" or name:find("^Door_")then base=r.parts[name]
            elseif name=="HatchGlass" or name=="Plate_R" then base=r.parts.Hatch end
            register(c[q.key],name,base)
        end
    end
    for _,k in ipairs({"FL","FR","RL","RR"})do
        local d=r.parts["Door_"..k]
        if d and v(d.item)then
            register(d.item.CarEquipableV2,"Glass_Door_"..k,d)
            if k:sub(1,1)=="F"then register(d.item.CarEquipableV3,"Mirror_"..k:sub(2),d)end
        end
    end
    local turn=0
    local function fit(audit)
        turn=turn+1
        if not v(c)then return end
        local all=audit or turn==1 or turn%24==0
        local p,x,y,z=c:K2_GetActorLocation(),c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local rot=c:K2_GetActorRotation()
        local count,worst,extent=0,0,0
        for _,q in ipairs(points)do
            local b,m,s,d=q.b,q.m,q.s,q.base
            if v(m) and v(s) and (all or d or q.service or q.wheel or not v(s.AttachedCarEquipableActor))then
                local i,j,k=b[1]+org.X,b[2]+org.Y,b[3]+org.Z
                local target,angle=at(p,x,y,z,i,j,k),rot
                local moving=d and v(d.mesh) and v(d.item) and (d~=r.parts[q.name] or v(s.AttachedCarEquipableActor))
                if moving then
                    local n,h=d.node,d.mesh
                    local u,f,w=h:GetRightVector(),h:GetForwardVector(),h:GetUpVector()
                    target=at(h:K2_GetComponentLocation(),u,f,w,i-n.x,n.y-j,k-n.z)
                    angle=kl:MakeRotFromXZ(u,w)
                elseif q.wheel then target=s:K2_GetComponentLocation()end
                local shift=delta(m:K2_GetComponentLocation(),target)
                if not q.ready or shift>.08 or q.moving~=moving then
                    m:K2_SetWorldLocationAndRotation(target,angle,false,{},true)
                end
                local size=vec(b[4],b[5],b[6])
                if not q.ready or delta(size,m:GetScaledBoxExtent())>.05 then
                    local t=m:K2_GetComponentScale()
                    local function h(i,f)return b[i]/math.max(.001,math.abs(f))end
                    m:SetBoxExtent(vec(h(4,t.X),h(5,t.Y),h(6,t.Z)),false)
                end
                q.ready,q.moving=true,moving
                if audit then
                    count=count+1
                    local e=delta(m:K2_GetComponentLocation(),target)
                    worst=math.max(worst,e)
                    extent=math.max(extent,delta(size,m:GetScaledBoxExtent()))
                    if e>.15 or q.name=="Door_FL" or q.name=="HatchGlass"then
                        print(("[Pit-slots] %s offset %.2f -> %.3f cm\n"):format(q.name,shift,e))
                    end
                end
            end
        end
        if audit then print(("[Pit-slots] checked=%d maxDelta=%.3f sizeError=%.3f cm\n"):format(count,worst,extent))end
    end
    r.markers,r.mountTargets=fit,points
    return fit
end
function M.test(root,pc,r)
    if not r.markers then
        local update=M.attach(root,r)
        local old=r.clearance
        r.clearance=function()if old then old()end;update()end
    end
    r.markers(true)
end
return M
