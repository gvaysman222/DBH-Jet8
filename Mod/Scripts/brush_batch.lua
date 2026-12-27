local T={brushes={}}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function T.run(root,pc,r)
    local cls=StaticFindObject("/Game/BP/Items/Movable/Tools/RustBrush.RustBrush_C")
    local pawn=pc.Pawn
    local walking=pawn:IsA(StaticFindObject("/Script/Engine.Character"))
    local p=pawn:K2_GetActorLocation()
    local yaw=pc.PlayerCameraManager:GetCameraRotation().Yaw
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    assert(v(cls))
    for _,angle in ipairs({0,90,-90,180}) do
        local a=math.rad(yaw+angle)
        for row=1,3 do
            for i=-2,2 do
                if #T.brushes>=10 then break end
                local d,s=(walking and 74 or 264)+row*49,i*52
                local x,y=p.X+d*math.cos(a)-s*math.sin(a),p.Y+d*math.sin(a)+s*math.cos(a)
                local h,t={},{R=0,G=0,B=0,A=1}
                if sys:LineTraceSingle(pc,vec(x,y,p.Z+185),vec(x,y,p.Z-260),0,false,{},0,h,true,t,t,0) and h.ImpactNormal.Z>.9 and math.abs(h.ImpactPoint.Z-p.Z+(walking and 96 or 12))<28 then
                    local b=pc:GetWorld():SpawnActor(cls,vec(x,y,h.ImpactPoint.Z+15),{Pitch=0,Yaw=yaw+angle+90,Roll=0})
                    if v(b) then table.insert(T.brushes,b)end
                end
            end
        end
    end
    local count,near,far=0,999,0
    for _,o in ipairs(T.brushes)do if v(o)then
        local q=o:K2_GetActorLocation()
        local d=math.sqrt((p.X-q.X)^2+(p.Y-q.Y)^2)/100
        count=count+1;near=math.min(near,d);far=math.max(far,d)
    end end
    print(("[Pit-brush] new=%d valid=%d distance %.2f-%.2fm\n"):format(#T.brushes,count,near,far))
end
return T
