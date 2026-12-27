local M={}
local function v(o)return o and o:IsValid()end
-- UE performs this test in the view that is actually drawing each primitive.
-- The assembled items and collision do not change. No distance fade on panels.
local small={Handbrake=1150,Shifter=1250,PedalBrake=900,PedalClutch=900,PedalGas=900,Radio=1350,
    Steering=1900,Console=1800,EngineBay=2300,Plate_F=4200,Plate_R=4200,FuelNeck=1600,
    Wipers=3100,Wiper_R=3100,Seat_Rear_R=2400,Seat_Rear_L=2400,Seat_L=2700,Seat_R=2700}
function M.attach(root,r)
    if r.detailCull then return r.detailCull end
    local n=0
    local function limit(m,d)
        if v(m)then m:SetCullDistance(d);n=n+1 end
    end
    for name,q in pairs(r.parts)do
        if small[name]then limit(q.mesh,small[name])end
    end
    for _,q in ipairs(r.lcRustSurfaces or {})do
        limit(q.m,3200)
        if v(q.m)then q.m:SetCastShadow(false)end
    end
    for _,q in ipairs(r.views and r.views.list or {})do limit(q.plate,410)end
    local panel=r.lcRadio
    if panel then limit(panel.mesh,900)end
    print("[LC-draw] detail limits "..n.."\n")
    r.detailCull=function()end
    return r.detailCull
end
function M.test(root,pc,r)
    M.attach(root,r)
    r.sampler()
end
return M
