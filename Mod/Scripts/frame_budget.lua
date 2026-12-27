-- Shared budget for the local view. No driver extensions or graphics setting changes.
local M={}
local profiles={
    {width=288,range=16000,lod=1.6},
    {width=224,range=10000,lod=2.5},
    {width=176,range=7500,lod=3.5}
}
local function v(o)return o and o:IsValid()end
function M.new()
    return {tier=1,avg=nil,slow=0,fast=0}
end
function M.sample(s,dt,elapsed)
    if not dt or dt<=0 or dt>.16 or elapsed<=0 or elapsed>.75 then
        s.fast,s.slow=0,0
        return s.tier
    end
    s.avg=(s.avg or dt)+(dt-(s.avg or dt))*(1-math.exp(-elapsed/.85))
    local low=s.tier==1 and .023 or .032
    local high=s.tier==3 and .024 or .0175
    s.slow=s.tier<3 and s.avg>low and s.slow+elapsed or 0
    s.fast=s.tier>1 and s.avg<high and s.fast+elapsed or 0
    if s.slow>=2.2 or s.fast>=9 then
        s.tier=s.tier+(s.slow>=2.2 and 1 or -1)
        s.slow,s.fast=0,0
    end
    return s.tier
end
function M.apply(q,model,tier)
    if not v(q.cam) or not v(q.rt) or q.appliedTier==tier then return end
    local cfg=profiles[tier]
    local lc=model=="LC200_game"
    q.cam.MaxViewDistanceOverride=math.min(cfg.range,lc and 9500 or 24000)
    q.cam.LODDistanceFactor=math.max(cfg.lod,lc and 3 or 1)
    q.aspect=q.aspect or q.h/q.w
    if q.w~=cfg.width and not q.fixedResolution then
        local height=math.max(1,math.floor(cfg.width*q.aspect+.5))
        local ok=pcall(function()
            local renderer=StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
            renderer:ResizeRenderTarget2D(q.rt,cfg.width,height)
            assert(q.rt.SizeX==cfg.width and q.rt.SizeY==height)
        end)
        if ok then q.w,q.h=cfg.width,height else q.fixedResolution=true end
    end
    q.appliedTier=tier
end
function M.bind(r,update)
    if r.budgetUpdate then return r.budgetUpdate end
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local car=r.base or r.car
    local s=M.new()
    r.mirrorBudget=s
    local last
    local function adapt()
        local now=clock:GetTimeSeconds(car)
        if last and now>=last and now-last<.065 then return end
        local dt=clock:GetWorldDeltaSeconds(car)
        local before=s.tier
        M.sample(s,dt,last and now-last or .1)
        last=now
        for _,q in ipairs(r.views.list)do
            if q.appliedTier~=s.tier then M.apply(q,r.model,s.tier)end
        end
        if before~=s.tier then
            local q=r.views.list[1]
            print(("[Budget] %s tier=%d %.1fms width=%d\n"):format(r.model,s.tier,1000*s.avg,q and q.w or 0))
        end
    end
    r.budgetUpdate=function()
        local n,manual=update()
        if n and n>0 and not s.failed then
            local ok,err=pcall(adapt)
            if not ok then s.failed=true;print("[Budget] fixed fallback "..tostring(err).."\n")end
        else
            last=nil;s.slow=0;s.fast=0;s.avg=nil
        end
        return n,manual
    end
    r.views.update=r.budgetUpdate
    return r.budgetUpdate
end
return M
