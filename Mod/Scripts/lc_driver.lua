-- LC200 only. Run after seating, glassguard and the handbrake animation.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function sub(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
local function add(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function dist(a,b)local d=sub(a,b);return math.sqrt(dot(d,d))end
local function log(s)print("[LC-driver] "..s.."\n")end
local function point(c,n)
    local f,h,u=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local p=c:K2_GetActorLocation()
    return vec(p.X+n.x*f.X+n.y*h.X+n.z*u.X,p.Y+n.x*f.Y+n.y*h.Y+n.z*u.Y,p.Z+n.x*f.Z+n.y*h.Z+n.z*u.Z)
end
local function localRay(mesh,eye,dir,cabin)
    local x,y,z=mesh:GetForwardVector(),mesh:GetRightVector(),mesh:GetUpVector()
    local origin=mesh:K2_GetComponentLocation()
    local function localAxis(t)return vec(dot(t,x),dot(t,y),dot(t,z))end
    return localAxis(sub(eye,origin)),localAxis(dir),localAxis(sub(cabin,origin))
end
-- Use the same oriented bands as the glass query boxes. A ray through an
-- opening must be allowed, even if a different door on the car is closed.
local function through(b,p,d,inside,down)
    local a,bx,c=p.X-b[1],p.Y-b[2],p.Z-b[3]
    local div=d.X*b[7]+d.Y*b[8]+d.Z*b[9]
    if math.abs(div)<.001 then return false end
    -- Do not mask an open driver's window because the ray would eventually
    -- reach the far passenger glass behind a seat or the steering wheel.
    local eyeSide=a*b[7]+bx*b[8]+c*b[9]
    local cabinSide=(inside.X-b[1])*b[7]+(inside.Y-b[2])*b[8]+(inside.Z-b[3])*b[9]
    if eyeSide*cabinSide>=0 then return false end
    local t=-eyeSide/div
    if t<0 or t>325 then return false end
    a,bx,c=a+t*d.X,bx+t*d.Y,c+t*d.Z
    if math.abs(a*b[10]+bx*b[11]+c*b[12])>b[4]+.20 then return false end
    local y=a*b[13]+bx*b[14]+c*b[15]
    local cut=math.max(0,down-b[16])/math.max(.001,b[15])
    return y>=-b[5]+cut-.2 and y<=b[5]+.2
end
local function windowGuard(root,r,state)
    local c=r.car
    local character=StaticFindObject("/Script/Engine.Character")
    local primitive=StaticFindObject("/Script/Engine.PrimitiveComponent")
    local panes=assert(loadfile(root.."Platforms/Glass.lua","t",{}))().LC200_game
    local slots={"CarDashboardV2","CarRadioV2","CarHandbrakeV2","CarGearShifterV2","CarSteeringWheelV2",
        "CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2","CarBanquetteLadaRear",
        "CarPedalBrake","CarPedalClutch","CarPedalSpeed"}
    local hidden={}
    local function release()
        for _,k in pairs(hidden)do
            local o=k[1]
            if v(o) and o:GetCollisionEnabled()==k[3]then o:SetCollisionEnabled(k[2])end
        end
        hidden={}
        state.blocked=nil
    end
    local function block(o)
        if not v(o)then return end
        local mode=o:GetCollisionEnabled()
        if mode~=1 and mode~=3 then return end
        local to=mode==3 and 2 or 0
        hidden[o:GetAddress()]={o,mode,to}
        o:SetCollisionEnabled(to)
    end
    local function hit(pc)
        if not v(pc) or not v(pc.Pawn) or not pc.Pawn:IsA(character) or not v(pc.PlayerCameraManager) then return end
        local cm=pc.PlayerCameraManager
        local eye=cm:GetCameraLocation()
        local delta=sub(eye,c:K2_GetActorLocation())
        if dot(delta,delta)>530*530 or dot(delta,c:GetActorUpVector())>190 then return end
        local rot=cm:GetCameraRotation()
        local pitch,yaw=math.rad(rot.Pitch),math.rad(rot.Yaw)
        local d=vec(math.cos(pitch)*math.cos(yaw),math.cos(pitch)*math.sin(yaw),math.sin(pitch))
        local cabin=point(c,{x=-32,y=0,z=110})
        for key,bands in pairs(panes)do
            local e=r.glassData and r.glassData[key]
            local part=(e and e.p) or r.parts[key]
            if part and v(part.mesh) and v(part.item) and (not e or e.live) and part.mesh:IsVisible() and not part.mesh.bHiddenInGame then
                local p,dir,inside=localRay(part.mesh,eye,d,cabin)
                for i,b in ipairs(bands)do
                    local box=e and e.boxes[i]
                    if (not v(box) or box:GetCollisionEnabled()~=0) and through(b,p,dir,inside,e and e.down or 0)then return key end
                end
            end
        end
    end
    local function guard(pc)
        local key=hit(pc)
        if not key then if state.blocked then release()end;return end
        if not state.blocked then
            state.blocked=key
            for _,name in ipairs(slots)do
                local s=c[name]
                if v(s) then
                    block(s.ShapeComponent)
                    local a=s.AttachedCarEquipableActor
                    if v(a)then
                        for _,x in ipairs(a:K2_GetComponentsByClass(primitive))do block(x:get())end
                    end
                end
            end
        end
        state.blocked=key
    end
    return guard,release
end
local function headGuard(r,state)
    local seat=r.car.CarSeatDriver
    local bone=FName("head")
    local cls=StaticFindObject("/Script/Engine.SkinnedMeshComponent")
    local hidden,who={}
    local function release()
        for _,m in ipairs(hidden)do
            if v(m) and m:IsBoneHiddenByName(bone)then m:UnHideBoneByName(bone)end
        end
        hidden={};who=nil;state.firstPerson=false
    end
    local function update(pc)
        local chair=v(seat) and seat.AttachedCarEquipableActor
        local avatar=v(chair) and chair.PlayerOnSeat
        if not(v(pc) and v(avatar) and v(avatar.Mesh) and v(pc.PlayerCameraManager) and
            (same(pc.Pawn,r.base or r.car) or same(chair.PlayerController,pc)))then
            if who then release()end;return
        end
        if who and not same(who,avatar)then release()end
        local eye=pc.PlayerCameraManager:GetCameraLocation()
        local gap=dist(eye,avatar.Mesh:GetSocketLocation(bone))
        if gap>(who and 42 or 35) then if who then release()end;return end
        if not who then
            who=avatar;state.firstPerson=true
            for _,raw in ipairs(avatar:K2_GetComponentsByClass(cls))do
                local m=raw:get()
                if v(m) and m:IsVisible() and not m.bHiddenInGame and m:GetBoneIndex(bone)>=0 and not m:IsBoneHiddenByName(bone)then
                    hidden[#hidden+1]=m
                end
            end
            log(("driver eye %.1f cm, hidden head bones %d"):format(gap,#hidden))
        end
        for _,m in ipairs(hidden)do if v(m) and not m:IsBoneHiddenByName(bone)then m:HideBoneByName(bone,0)end end
    end
    return update,release
end
local function steering(r,state)
    local c,p=r.car,r.parts.Steering
    local s=c.CarSteeringWheelV2
    if not p or not p.node or not v(s)then return function()end end
    local center=FName("WheelPos")
    local left,right=FName("LeftHandWheel"),FName("RightHandWheel")
    local prev,done
    return function()
        local a=s.AttachedCarEquipableActor
        if not same(a,p.item) or not v(p.mesh) then
            if prev then s:SetRelativeScale3D(prev);prev=nil end
            done=false;return
        end
        local root=a.RootMeshComponent
        if not v(root) or not root:DoesSocketExist(left) or not root:DoesSocketExist(right)then return end
        local target=point(c,p.node)
        local span=dist(root:GetSocketLocation(left),root:GetSocketLocation(right))
        local hasPivot=root:DoesSocketExist(center)
        local function pivot()
            if hasPivot then return root:GetSocketLocation(center)end
            local m=add(root:GetSocketLocation(left),root:GetSocketLocation(right))
            return vec(m.X*.5,m.Y*.5,m.Z*.5)
        end
        if not done or dist(pivot(),target)>.55 or dist(p.mesh:K2_GetComponentLocation(),target)>.55 then
            -- Radius measured at the centre of the leather, not the outer seam.
            if span>21 and span<50 and math.abs(span-32.6)>.18 then
                local scale=s.RelativeScale3D
                prev=prev or vec(scale.X,scale.Y,scale.Z)
                local factor=32.6/span
                s:SetRelativeScale3D(vec(scale.X*factor,scale.Y*factor,scale.Z*factor))
            end
            local delta=sub(target,pivot())
            s:K2_SetWorldLocation(add(s:K2_GetComponentLocation(),delta),false,{},true)
            p.mesh:SetWorldScale3D(vec(1,1,1))
            p.mesh:K2_SetWorldLocation(target,false,{},true)
            state.span=dist(root:GetSocketLocation(left),root:GetSocketLocation(right))
            state.centerError=dist(pivot(),target)
            if not done then log(("rim %.2f => %.2f, axis error %.2f"):format(span,state.span,state.centerError))end
            done=true
        end
    end
end
-- Give removable interaction targets their own query-only regions, including
-- when the active chassis was built without simple collision on visual parts.
local function targetBoxes(r)
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local controls={
        {"Steering","CarSteeringWheelV2",vec(0,0,0),vec(8.7,3.8,5.1),{Pitch=0,Yaw=0,Roll=25.496}},
        {"Shifter","CarGearShifterV2",vec(0,.03,10.3),vec(3.2,3.2,3.5)},
        {"Handbrake","CarHandbrakeV2",vec(0,16.3,3.45),vec(2.4,8.6,2.4),{Pitch=0,Yaw=0,Roll=-12.25}}
    }
    return function()
        for _,k in ipairs(controls)do
            local p=r.parts[k[1]]
            local s=r.car[k[2]]
            if p and v(p.item) and v(p.mesh) and v(s) then
                local installed=same(s.AttachedCarEquipableActor,p.item)
                local src=p.item.RootMeshComponent
                if installed and not k.active and v(src) then
                    if not v(k.box) then
                        local b=p.item:AddComponentByClass(cls,true,tm,false)
                        assert(v(b),k[1].." query")
                        b:SetCollisionEnabled(0)
                        b:SetGenerateOverlapEvents(false)
                        assert(b:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
                        b:K2_SetRelativeLocationAndRotation(k[3],k[5] or {Pitch=0,Yaw=0,Roll=0},false,{},true)
                        b:SetBoxExtent(k[4],false)
                        b:SetCollisionObjectType(16)
                        b:SetCollisionResponseToAllChannels(0)
                        b:SetCollisionResponseToChannel(3,2)
                        k.box=b
                    end
                    k.saved=src:GetCollisionResponseToChannel(3)
                    k.query=p.mesh:GetCollisionResponseToChannel(3)
                    src:SetCollisionResponseToChannel(3,0)
                    p.mesh:SetCollisionResponseToChannel(3,0)
                    k.box:SetCollisionEnabled(1)
                    k.active=true
                elseif not installed and k.active then
                    if v(k.box) then k.box:SetCollisionEnabled(0)end
                    if v(src)then src:SetCollisionResponseToChannel(3,k.saved)end
                    p.mesh:SetCollisionResponseToChannel(3,k.query)
                    k.active=false
                end
            end
        end
    end
end
function M.attach(root,r)
    if r.model~="LC200_game" then return function()end end
    if r.lcDriverTick then return r.lcDriverTick end
    local helper=require("UEHelpers")
    local state={};r.lcDriver=state
    local head,restore=headGuard(r,state)
    local window,release=windowGuard(root,r,state)
    local grip=steering(r,state)
    local boxes=targetBoxes(r)
    local steps=0
    local function tick()
        if not v(r.car)then restore();release();return end
        local pc=helper.GetPlayerController()
        steps=steps+1
        if steps%3==1 then
            grip()
            boxes()
            -- seating.lua owns all seat heights and the actual gear-hand
            -- socket. Preserve the seat slider, vertical offset and gear pose.
            local s=r.car.CarSeatDriver
            if v(s)then
                local cam=s.VehicleCameraOffset
                if math.abs(cam.X-14)+math.abs(cam.Y+2.9)+math.abs(cam.Z-110)>.1 then
                    s.VehicleCameraOffset=vec(14,-2.9,110)
                end
            end
        end
        head(pc)
        window(pc)
        return state
    end
    r.lcDriverTick=function()
        local ok,result=pcall(tick)
        if not ok then pcall(restore);pcall(release);error(result) end
        return result
    end
    state.release=function()restore();release()end
    return r.lcDriverTick
end
return M
