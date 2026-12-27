local M={}
function M.attach(root,r)
    if r.model~="LC200_game" or not r.views then return function()end end
    for _,q in ipairs(r.views.list)do
        if q.cam:IsValid()then
            q.cam.MaxViewDistanceOverride=9500
            q.cam.LODDistanceFactor=3
            q.cam.bAlwaysPersistRenderingState=true
        end
    end
    -- mirror_motion owns the two capture flags. Never call CaptureScene twice.
    print(("[LC-mirrors] views=%d native seated, LOD=3\n"):format(#r.views.list))
    return function()end
end
return M
