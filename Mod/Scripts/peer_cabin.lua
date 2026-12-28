-- Guest-only visuals. Never move a replicated socket, change a collision
-- response or write to the vehicle's steering or inventory state.
local M={}
local tilt={LC200_game=25.496,Priora_game=10.74,Matiz_game=9.826}
local function v(x)return x and x:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(r,msg)print("[Jet8-cockpit] "..r.model.." "..msg.."\n")end
function M.pose(model,yaw)
    local a=math.rad(tilt[model])
    local x,y,z=require("donor_marker").hub(model)
    local t=math.rad(yaw-(model=="LC200_game" and 180 or 0))
    local c,s=math.cos(t),math.sin(t)
    local i,k=-math.cos(a),math.sin(a)
    -- Rodrigues rotation of the glTF up and forward vectors around the column.
    local up=vec(i*k*(1-c),-i*s,c+k*k*(1-c))
    local front=vec(k*s,-c,-i*s)
    if model=="Matiz_game"then x=x+2.5;z=z-.4 end
    return vec(x,y,z),up,front
end
local function wheel(r)
    local p=r.parts.Steering
    if not p or not v(p.mesh)or not v(p.item)then return end
    local src=p.item.RootMeshComponent
    if not v(src)or not v(r.car.VehicleMesh)then return end
    local yaw=src.RelativeRotation.Yaw
    if r.telemetry and not r.car:IsLocallyControlled()then
        local target=r.telemetry[1]/10-180
        if p.lastYaw then
            local diff=(target-p.lastYaw+180)%360-180
            if math.abs(diff)<.05 then return end
            local dt=StaticFindObject("/Script/Engine.Default__GameplayStatics"):GetWorldDeltaSeconds(r.car)
            yaw=p.lastYaw+diff*(1-math.exp(-dt/.045))
        else yaw=target end
    end
    if p.lastYaw==yaw then return end
    local pos,z,x=M.pose(r.model,yaw)
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local rotation=kl:MakeRotFromZX(z,x)
    if not p.lastYaw then
        assert(p.mesh:K2_AttachToComponent(r.car.VehicleMesh,FName("None"),0,0,0,false))
        p.mesh:SetRelativeScale3D(vec(1,1,1))
        log(r,"steering tilt="..tilt[r.model].." yaw="..yaw)
    end
    p.mesh:K2_SetRelativeLocationAndRotation(pos,rotation,false,{},true)
    p.lastYaw=yaw
end
local function destroy(m)
    if v(m)then m:K2_DestroyComponent(m)end
end
local function stopViews(r)
    if r.views then
        if r.views.stop then pcall(r.views.stop)end
        for _,q in ipairs(r.views.list)do pcall(destroy,q.cam);pcall(destroy,q.plate)end
        r.views=nil;r.budgetUpdate=nil;r.mirrorBudget=nil
    end
end
function M.open(root,r)
    local state,errors={},{}
    local function run(k,fn,...)
        if not fn then return end
        local ok,x=pcall(fn,...)
        if ok then errors[k]=nil;return x end
        if errors[k]~=x then log(r,k.." "..tostring(x));errors[k]=x end
    end
    local dials,fast,dispose,radio,lcd,views,left,right,active
    local function instruments()
        if not dials then
            if not r.sockets.CarDashboardV2 or not r.sockets.CarDashboardV2.AttachedCarEquipableActor then return end
            dials,fast,dispose=require("instruments").attach(root,r.car,r.model,r.origin,r)
        end
        local entry=dials()
        if r.model=="LC200_game" then
            lcd=lcd or require("lc_cabin").attach(root,r)
            lcd(entry)
        end
        if active~=entry then
            active=entry
            log(r,entry and ("cluster "..entry.sourceModel)or "cluster detached")
        end
    end
    local function media()
        if not radio and r.parts.Radio then
            if r.model=="LC200_game"then radio=require("lc_cabin").peerRadio(root)
            elseif r.model=="Priora_game"then radio=require("priora_cabin").peerRadio(root)end
        end
        if radio then radio(r.parts.Radio)end
    end
    local function mirrors()
        local l,h=r.parts.Mirror_L,r.parts.Mirror_R
        if left~=l or right~=h then
            stopViews(r);views=nil
            left,right=l,h
        end
        if state.near and not views and (l or h) then views=require("sideview").attach(root,r)end
        if views then views()end
    end
    function state.refresh(pc)
        state.near=true
        if v(pc.PlayerCameraManager) then
            local p,q=pc.PlayerCameraManager:GetCameraLocation(),r.car:K2_GetActorLocation()
            state.near=(p.X-q.X)^2+(p.Y-q.Y)^2+(p.Z-q.Z)^2<1800^2
        end
        run("wheel",wheel,r)
        run("instruments",instruments)
        run("radio",media)
        run("mirrors",mirrors)
    end
    local frame=0
    function state.step()
        if not state.near or not r.donorPeer or not v(r.car)then return end
        frame=frame+1
        run("wheel",wheel,r)
        run("needles",fast)
        if frame%5==0 then
            if dials then run("instruments",instruments)end
            run("views",views)
        end
    end
    function state.close()
        stopViews(r)
        run("radio",radio,nil)
        run("release",dispose)
    end
    return state
end
return M
