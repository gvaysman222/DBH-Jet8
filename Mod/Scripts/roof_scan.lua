local A={}
local function v(m)return m and m:IsValid()end
function A.run(root,pc,r)
    local f=io.open(root.."state/roof-check.txt","r")
    local op=f and f:read("l")
    if f then f:close()end
    if op=="fit" then require("roof_fit").test(root,pc,r) end
    if op=="guide" then require("guide_check").test(root,pc,r);return end
    if op=="glass" then require("pane_check").test(root,pc,r);return end
    local c=r.car
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    local function rel(q,a)return (q.X-p.X)*a.X+(q.Y-p.Y)*a.Y+(q.Z-p.Z)*a.Z end
    local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
    local known,seen={},{}
    local primitive=StaticFindObject("/Script/Engine.PrimitiveComponent")
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local static=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local peak,qty=0,0
    for _,m in ipairs(r.roofData.layers)do
        if v(m) and m:GetCollisionResponseToChannel(2)==2 then
            known[m:GetAddress()]=true;qty=qty+1
            peak=math.max(peak,rel(m:K2_GetComponentLocation(),z)+m:GetScaledBoxExtent().Z)
        end
    end
    local function scan(o,key)
        if not v(o) or seen[o:GetAddress()]then return end
        seen[o:GetAddress()]=true
        for _,raw in ipairs(o:K2_GetComponentsByClass(primitive)) do
            local m=raw:get()
            if v(m) and not known[m:GetAddress()] and (m:GetCollisionEnabled()==1 or m:GetCollisionEnabled()==3) and m:GetCollisionResponseToChannel(2)==2 then
                local q=m:K2_GetComponentLocation()
                local hi=rel(q,z)
                local name=m:GetFName():ToString()
                local a,b,d=m:GetForwardVector(),m:GetRightVector(),m:GetUpVector()
                if m:IsA(box)then
                    local t=m:GetScaledBoxExtent()
                    hi=hi+math.abs(dot(a,z)*t.X)+math.abs(dot(b,z)*t.Y)+math.abs(dot(d,z)*t.Z)
                elseif m:IsA(static) and v(m.StaticMesh)then
                    local bb=m.StaticMesh:GetBoundingBox()
                    local t=m:K2_GetComponentScale()
                    local function h(u,k)return math.max(dot(u,z)*bb.Min[k]*t[k],dot(u,z)*bb.Max[k]*t[k])end
                    hi=hi+h(a,"X")+h(b,"Y")+h(d,"Z")
                    name=name.."/"..m.StaticMesh:GetFName():ToString()
                else hi=999 end
                if hi>124 then print(("[Pit-roof] %s.%s xyz %.1f %.1f %.1f maxZ %.1f\n"):format(key,name,rel(q,x),rel(q,y),rel(q,z),hi))end
            end
        end
    end
    scan(c,"car")
    for k,t in pairs(r.parts)do if v(t.item) and v(t.item:GetAttachParentActor())then scan(t.item,k)end end
    local j=c.FlightReactor.ShapeComponent
    print(("[Pit-roof] %d layers peak=%.2f marker=%s pawn=%s z=%.2f\n"):format(qty,peak,tostring(j:GetCollisionEnabled()),tostring(j:GetCollisionResponseToChannel(2)),rel(j:K2_GetComponentLocation(),z)))
end
return A
