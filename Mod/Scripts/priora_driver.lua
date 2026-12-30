-- Priora only. Run after seating, glassguard and the handbrake animation.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function sub(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
local function add(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function dist(a,b)local d=sub(a,b);return math.sqrt(dot(d,d))end
local function log(s)print("[Priora-driver] "..s.."\n")end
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
local function through(b,p,d,inside,down,top)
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
    if top and c+b[3]>top+.15 then return false end
    local cut=math.max(0,down-b[16])/math.max(.001,b[15])
    return y>=-b[5]+cut-.2 and y<=b[5]+.2
end
local function windowGuard(root,r,state)
    local c=r.car
    local character=StaticFindObject("/Script/Engine.Character")
    local primitive=StaticFindObject("/Script/Engine.PrimitiveComponent")
    local panes=assert(loadfile(root.."Platforms/Glass.lua","t",{}))().Priora_game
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
        if dot(delta,delta)>530*530 or dot(delta,c:GetActorUpVector())>159 then return end
        local rot=cm:GetCameraRotation()
        local pitch,yaw=math.rad(rot.Pitch),math.rad(rot.Yaw)
        local d=vec(math.cos(pitch)*math.cos(yaw),math.cos(pitch)*math.sin(yaw),math.sin(pitch))
        local cabin=point(c,{x=-40,y=0,z=77})
        for key,bands in pairs(panes)do
            local e=r.glassData and r.glassData[key]
            local part=(e and e.p) or r.parts[key]
            if part and v(part.mesh) and v(part.item) and (not e or e.live) and part.mesh:IsVisible() and not part.mesh.bHiddenInGame then
                local p,dir,inside=localRay(part.mesh,eye,d,cabin)
                for i,b in ipairs(bands)do
                    local box=e and e.boxes[i]
                    if (not v(box) or box:GetCollisionEnabled()~=0) and through(b,p,dir,inside,e and e.down or 0,r.tracks and r.tracks[key] and r.tracks[key].top)then return key end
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
-- Guests use the driver's local camera and head visibility logic only.
function M.peer(root,r)
    local seat=r.car.CarSeatDriver
    if not v(seat) then return end
    local state={camera=vec(11.5,6.5,72.8)}
    local view=require("priora_view").attach(root,{model=r.model,car=r.car,prioraState=state})
    local head,release=headGuard(r,state)
    local original
    local function restore()
        if original then
            if v(seat)then
                local a,b=seat.VehicleCameraOffset,state.camera
                if dist(a,b)<.06 then seat.VehicleCameraOffset=original end
            end
            original=nil
        end
        release()
    end
    local function update(pc)
        if not v(pc)or not v(seat) or not v(r.car) or not same(pc.Pawn,r.car)then
            if original then restore()end
            return
        end
        if not original then
            local p=seat.VehicleCameraOffset
            original=vec(p.X,p.Y,p.Z)
        end
        view()
        head(pc)
    end
    return update,restore
end
local function targetBoxes(r)
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local controls={
        {"Steering","CarSteeringWheelV2",vec(0,0,0),vec(9.2,3.8,5.6),{Pitch=0,Yaw=0,Roll=10.74}},
        {"Shifter","CarGearShifterV2",vec(-.07,1.72,7.6),vec(3.2,3.2,3.5)},
        {"Handbrake","CarHandbrakeV2",vec(0,13.3,5.32),vec(2.4,8.6,2.4),{Pitch=0,Yaw=0,Roll=-19.1}}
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
    local helper=require("UEHelpers")
    local state=r.prioraState
    local head,restore=headGuard(r,state)
    local window,release=windowGuard(root,r,state)
    local boxes=targetBoxes(r)
    local function cleanup()restore();release()end
    r.eyeRelease=cleanup
    state.release=cleanup
    return function()
        if not v(r.car)then cleanup();return end
        local pc=helper.GetPlayerController()
        local s=r.car.CarSeatDriver
        if v(s)then
            local cam=s.VehicleCameraOffset
            local cfg=state.camera
            if math.abs(cam.X-cfg.X)+math.abs(cam.Y-cfg.Y)+math.abs(cam.Z-cfg.Z)>.1 then
                s.VehicleCameraOffset=vec(cfg.X,cfg.Y,cfg.Z)
            end
        end
        if state.tick%4==1 then boxes()end
        head(pc)
        window(pc)
    end
end
return M
