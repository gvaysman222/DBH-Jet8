local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
-- Vehicle frame. The native pipe points backwards along +X in its own frame.
local endpts={Matiz_game={-163.25,44.08,19.65},LC200_game={-222.25,-46.46,37.75}}
function M.fit(c,model,s,log)
    local t=endpts[model]
    if not t or not v(c)or not v(s)then return end
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local function pos(back)
        local a,b,h=t[1]-back,t[2],t[3]
        return vec(p.X+x.X*a+y.X*b+z.X*h,p.Y+x.Y*a+y.Y*b+z.Y*h,p.Z+x.Z*a+y.Z*b+z.Z*h)
    end
    local function distance(o,q)
        local a=o:K2_GetComponentLocation()
        return math.sqrt((a.X-q.X)^2+(a.Y-q.Y)^2+(a.Z-q.Z)^2)
    end
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local rot=kl:MakeRotFromXZ(vec(-x.X,-x.Y,-x.Z),z)
    local target=pos(0)
    local before=distance(s,target)
    if before>.1 or log then
        s:K2_SetWorldLocationAndRotation(target,rot,false,{},true)
        local q=s.RelativeLocation
        s.BaseRelativeTransform.Translation=vec(q.X,q.Y,q.Z)
    end
    local m=s.ShapeComponent
    if v(m) and m:IsA(StaticFindObject("/Script/Engine.BoxComponent"))then
        local q=pos(9)
        if log or distance(m,q)>.1 then
            m:K2_SetWorldLocationAndRotation(q,rot,false,{},true)
            local a=m:K2_GetComponentScale()
            m:SetBoxExtent(vec(12/math.max(.01,math.abs(a.X)),5/math.max(.01,math.abs(a.Y)),5/math.max(.01,math.abs(a.Z))),false)
        end
    end
    if log then print(("[LC-pipe] %s error %.2f -> %.3f marker=%.2f\n"):format(model,before,distance(s,target),v(m) and distance(m,pos(9)) or -1))end
end
function M.attach(root,r)
    if not endpts[r.model]then return function()end end
    local s=r.car.CarExhaustPipeV2
    local count=0
    M.fit(r.car,r.model,s,true)
    return function()
        count=count+1
        if count%10==0 then M.fit(r.car,r.model,s,false)end
    end
end
return M
