-- Only render-only child meshes are candidates. No extra actors, timers,
-- collision shapes, hidden duplicate geometry or new material instances.
local M={}
-- One cold GLB operation shared across the whole scheduler. A cached
-- restore does not spend the token. No limit on explicit teardown.
local available
function M.beginFrame() available=true end
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function idle()end
-- UE4SS objects may outlive the resource they wrapped. Check name as well as address.
local function identity(o)
    if type(o)=="table" and not o.GetFullName then return o end
    return o:GetFullName()
end
local function log(s)print("[DistanceLOD] "..s.."\n")end
local function parented(o,c)
    for i=1,5 do
        if not v(o) then return false end
        if same(o,c) then return true end
        o=o:GetAttachParentActor()
    end
    return false
end
local function safe(c,r,p,n)
    local m=p.mesh
    if not v(m) or not v(p.item) or not v(m.StaticMesh) or not p.node then return false end
    if same(m,c.VehicleMesh) or same(m,c.StaticMesh_0) or same(m,r.surfaceMesh) or
        m:GetCollisionEnabled()~=0 or m:IsSimulatingPhysics(FName("None")) then return false end
    if m:GetNumMaterials()~=#n.slots then return false end
    for i,slot in ipairs(n.slots)do if p.node.slots[i]~=slot then return false end end
    return true
end
local function set(m,mesh,mats)
    assert(m:SetStaticMesh(mesh),"static mesh")
    assert(m:GetNumMaterials()==#mats,"slot count")
    for j,a in ipairs(mats) do
        if not same(m:GetMaterial(j-1),a) then m:SetMaterial(j-1,a) end
        assert(same(a,m:GetMaterial(j-1)),"material")
    end
end
local function replace(q,mesh)
    local m=q.p.mesh
    local old=m.StaticMesh
    if same(old,mesh) then return end
    local mats={}
    -- Current MIDs, including paint applied *after* changing distance.
    for i=1,#q.n.slots do
        mats[i]=m:GetMaterial(i-1)
        assert(v(mats[i]),"missing material")
    end
    local ok,err=pcall(set,m,mesh,mats)
    if not ok then
        if not same(m.StaticMesh,old) then pcall(set,m,old,mats) end
        error(err)
    end
end
local function choose(prev,d)
    -- cm from camera. Separate thresholds avoid reloads on boundary jitter.
    if d<700 or (prev==1 and d<900) then return 1 end
    if d>=2400 or (prev==3 and d>=2000) then return 3 end
    return 2
end
function M.attach(root,r)
    if r.model~="LC200_game" and r.model~="Matiz_game" and r.model~="Priora_game" then return idle end
    if r.distanceLOD then return r.distanceLOD.tick end
    local cfg=assert(loadfile(root.."Platforms/DistanceLOD.lua","t",{}))()[r.model]
    local c=r.base or r.car
    local h=require("UEHelpers")
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local assets,parts,names={},{},{}
    local s={enabled=true,target=1,level=1,loads=0,files=0,swaps=0,errors=0}
    for _,n in ipairs(cfg.parts) do
        local p=r.parts[n.name]
        if p and safe(c,r,p,n) then
            parts[#parts+1]={n=n,p=p,display=p.mesh,owner=p.item,cache={p.mesh.StaticMesh},ids={identity(p.mesh.StaticMesh)},level=1}
        end
    end
    s.parts=parts
    local function prepare(q,level)
        local m=q.cache[level]
        if v(m) and q.ids[level]==identity(m) then return m,false end
        -- UE may collect an unused mesh. Restore from the same corrected
        -- source and exact node, never an old donor or another paint layout.
        local file=level==1 and q.n.source or cfg.prefix..(level==2 and "Mid" or "Far")
        local idx=level==1 and q.n.near or q.n.mesh
        if available==false and s.enabled then return nil,true end
        if available and s.enabled then available=false end
        local data=assets[file]
        if not v(data) or names[file]~=identity(data) then
            data=lib:glTFLoadAssetFromFilename(root.."Cars/"..file..".glb",false,{SceneScale=100,bAllowExternalFiles=false})
            assert(v(data),"missing "..file)
            assets[file]=data;names[file]=identity(data)
            s.files=s.files+1
            if available==false and s.enabled then return nil,true end
        end
        m=data:LoadStaticMesh(idx,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
        assert(v(m),"missing "..file.." mesh "..idx)
        s.loads=s.loads+1
        q.cache[level]=m;q.ids[level]=identity(m)
        return m,true
    end
    local function change(q,want)
        if q.pause or q.level==want then return false end
        local p=q.p
        if r.parts[q.n.name]~=p or not same(q.display,p.mesh) or not same(q.owner,p.item)
            or not safe(c,r,p,q.n) or not same(p.mesh.StaticMesh,q.cache[q.level]) then
            -- Another module or the game took ownership. Do not write to it.
            q.pause=true
            return false
        end
        local mesh,cold=prepare(q,want)
        if not mesh then return true end
        replace(q,mesh)
        q.level=want;q.failures=0
        s.swaps=s.swaps+1
        return cold
    end
    local function switch(q,want)
        local ok,result=pcall(change,q,want)
        if not ok then
            s.errors=s.errors+1
            -- A bad optional asset must not strand a previously reduced
            -- panel on the vehicle or prevent other panels from restoring.
            if want~=1 and q.level~=1 then pcall(change,q,1) end
            q.cache[want]=nil;q.ids[want]=nil
            assets={};names={}
            q.failures=(q.failures or 0)+1
            q.pause=q.failures>=2
            log(r.model.." "..q.n.name.." "..tostring(result))
        end
        return ok and result
    end
    local names={"near","mid","far"}
    local cursor,age=1,0
    local function tick()
        if not s.enabled or not v(c) or #parts==0 then return end
        local pc=h.GetPlayerController()
        if not v(pc) or not v(pc.PlayerCameraManager) then return end
        local a,b=pc.PlayerCameraManager:GetCameraLocation(),c:K2_GetActorLocation()
        local driving=same(pc.Pawn,c) or c:IsPlayerControlled()
        s.distance=math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)
        local want=driving and 1 or choose(s.target,s.distance)
        if want~=s.target then
            -- Cancel the previous warm-up. No async requests can outlive it.
            s.target=want;s.level=0
            cursor,age=1,0
        end
        age=age+1
        if s.level==1 and want==1 then return 1 end
        -- On detach restore a full-detail item even if the car stays far away.
        if age%4==1 or v(pc.ItemBaseInHand) then
            for _,q in ipairs(parts) do
                if q.level~=1 and not q.pause and not parented(q.owner,c) and switch(q,1) then
                    return 0
                end
            end
        end
        if s.level==want and age%8~=1 then return want end
        local count,applied=0,0
        while count<#parts do
            local q=parts[cursor]
            cursor=cursor%#parts+1
            count=count+1
            if not q.pause and q.level~=want and (want==1 or parented(q.owner,c)) then
                local cold=switch(q,want)
                applied=applied+1
                -- At most one GLB mesh build per tick. Cached restores are cheap.
                if cold or (not driving and applied>=(want==1 and 5 or 3)) then
                    s.level=0
                    return 0
                end
            end
        end
        if s.level~=want then
            s.level=want
            log(("%s %s %.1fm parts=%d builds=%d swaps=%d errors=%d"):format(
                r.model,names[want],s.distance/100,#parts,s.loads,s.swaps,s.errors))
        end
        return want
    end
    local function stop()
        s.enabled=false
        s.target=1
        for _,q in ipairs(parts) do
            if not q.pause and v(c) then switch(q,1) end
            q.cache[2]=nil;q.cache[3]=nil
        end
        assets={}
        s.level=1
    end
    s.tick,s.stop=tick,stop
    r.distanceLOD=s
    log(r.model.." eligible="..#parts)
    return tick
end
return M
