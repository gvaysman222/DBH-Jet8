-- Only the local seated driver's head. PBO_None leaves physics and IK untouched.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function log(s)print("[Pit-eye] "..s.."\n")end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.eyeTick then return r.eyeTick end
    local helper=require("UEHelpers")
    local seat=r.car.CarSeatDriver
    local c=r.base or r.car
    local head=FName("head")
    local cls=StaticFindObject("/Script/Engine.SkinnedMeshComponent")
    local tracked,inside,hidden=nil,false,{}
    local function release()
        for _,m in ipairs(hidden)do
            if v(m) and m:IsBoneHiddenByName(head)then m:UnHideBoneByName(head)end
        end
        if inside then log("restored "..#hidden.." components")end
        hidden={};inside=false;tracked=nil
    end
    local function tick()
        local a=v(seat) and seat.AttachedCarEquipableActor or nil
        local player=v(a) and a.PlayerOnSeat or nil
        if not v(player) or not v(c) or not v(player.Mesh)then if inside then release()end;return end
        local pc=helper.GetPlayerController()
        if not v(pc) or not (same(pc.Pawn,c) or same(a.PlayerController,pc)) or not v(pc.PlayerCameraManager)then
            if inside then release()end;return
        end
        if inside and not same(tracked,player) then release()end
        local eye=pc.PlayerCameraManager:GetCameraLocation()
        local b=player.Mesh:GetSocketLocation(head)
        local d=(eye.X-b.X)^2+(eye.Y-b.Y)^2+(eye.Z-b.Z)^2
        if d>(inside and 42^2 or 31^2)then if inside then release()end;return end
        if not inside then
            tracked=player;inside=true
            for _,raw in ipairs(player:K2_GetComponentsByClass(cls))do
                local m=raw:get()
                if v(m) and m:IsVisible() and not m.bHiddenInGame and m:GetBoneIndex(head)>=0 and not m:IsBoneHiddenByName(head)then
                    hidden[#hidden+1]=m
                    m:HideBoneByName(head,0)
                end
            end
            log(("first person distance %.1f cm, hidden %d"):format(math.sqrt(d),#hidden))
        end
        for _,m in ipairs(hidden)do if v(m) and not m:IsBoneHiddenByName(head)then m:HideBoneByName(head,0)end end
    end
    r.eyeRelease=release
    r.eyeTick=function()
        local ok,err=pcall(tick)
        if not ok then pcall(release);error(err)end
    end
    return r.eyeTick
end
function M.test(root,pc,r)
    if not r.eyeTick then
        local tick=M.attach(root,r)
        local old=r.seating
        r.seating=function()if old then old()end;tick()end
    end
    r.eyeTick()
    log("Matiz camera guard active")
end
return M
