-- Only the pinned LuaRaw build uses this optional Lua C module.
-- All UObject calls stay in Lua on the game thread. No DLL needed to run the mod.
local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function put(t,k,v)t[k],t[k+1],t[k+2]=v.X,v.Y,v.Z end
local function loadNative(root)
    if _VERSION~="Lua 5.4" or string.packsize("j")~=8 or string.packsize("n")~=8 or not package.loadlib then return end
    local f=io.open(root.."../../UE4SS.log","rb")
    if not f then return end
    local header=f:read(1600)or "";f:close()
    if not header:find("Git SHA #35126df9",1,true)or not header:find("Game__Shipping__Win64",1,true) then return end
    local init=package.loadlib(root.."Scripts/jet8fit.dll","luaopen_jet8fit")
    if not init then return end
    local fn=init()
    local frame={0,0,0,5,7,9,1,0,0,0,1,0,0,0,1}
    local p={1,2,3,7,5,4,0,0,0,0,0,0,0,0,0,1,0,0,0,0,1,7,5,4,0,0}
    local a={0,0,0,0,0,0,0,0,0}
    if fn(frame,p,a,1,1)==1 and a[1]==6 and a[2]==9 and a[3]==12 and a[7]==1 and a[8]==1 then return fn end
end
function M.load(root)
    if M.tried then return M.fn end
    M.tried=true
    local ok,f=pcall(loadNative,root)
    if ok then M.fn=f end
    print("[Jet8-native] "..(M.fn and "C++ self-test passed" or "using Lua fallback").."\n")
    return M.fn
end
function M.create(root,r)
    local f=M.load(root)
    if not f then return end
    local c=r.car
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local frame,inputs,out,rows,axes={}, {}, {}, {},{}
    for k=1,576 do out[k]=0 end
    local function addFrame(id,m)
        local k=4+id*12
        if id==0 then
            put(frame,k,c:K2_GetActorLocation());put(frame,k+3,c:GetActorForwardVector())
            put(frame,k+6,c:GetActorRightVector());put(frame,k+9,c:GetActorUpVector())
        else
            local x,z=m:GetRightVector(),m:GetUpVector()
            put(frame,k,m:K2_GetComponentLocation());put(frame,k+3,x)
            put(frame,k+6,m:GetForwardVector());put(frame,k+9,z)
            axes[id]={x,z}
        end
    end
    local zero=vec(0,0,0)
    local function run(points,all,measure)
        if #points>64 then return false end
        local n,nf,ids=0,1,{}
        put(frame,1,r.origin);addFrame(0)
        for _,q in ipairs(points)do
            local m,d,b=q.m,q.base,q.b
            if v(m) and v(q.s) and (all or not q.ready or d or q.service or q.hub or not v(q.s.AttachedCarEquipableActor))then
                local id=0
                if d and v(d.mesh) and v(d.item)then
                    local owner=q.own and q.s or c[d.slot or "CarMovableBoot"]
                    if v(owner) and same(owner.AttachedCarEquipableActor,d.item)then
                        if not ids[d]then ids[d]=nf;addFrame(nf,d.mesh);nf=nf+1 end
                        id=ids[d]
                    end
                end
                local k=n*26+1
                for j=1,6 do inputs[k+j-1]=b[j]end
                if id>0 then inputs[k+6],inputs[k+7],inputs[k+8]=d.node.x,d.node.y,d.node.z else put(inputs,k+6,zero)end
                put(inputs,k+9,q.hub and q.hub:K2_GetComponentLocation() or zero)
                put(inputs,k+12,m:K2_GetComponentLocation())
                if q.ball then
                    put(inputs,k+15,zero);put(inputs,k+18,zero)
                    inputs[k+21],inputs[k+22],inputs[k+23]=m:GetScaledSphereRadius(),0,0
                else
                    put(inputs,k+15,m:GetForwardVector());put(inputs,k+18,m:GetUpVector());put(inputs,k+21,m:GetScaledBoxExtent())
                end
                inputs[k+24]=(id>0 and 1 or 0)+(q.hub and 2 or 0)+(q.ball and 4 or 0)+(q.ready and 8 or 0)+(q.moving and 16 or 0)
                inputs[k+25]=id
                n=n+1;rows[n]=q
            end
        end
        if n==0 then return true,0,0 end
        if f(frame,inputs,out,nf,n)~=n then return false end
        local rot,maximum=nil,0
        for i=1,n do
            local k=(i-1)*9+1
            local q=rows[i];local m=q.m
            local id=inputs[i*26]
            maximum=math.max(maximum,out[k+8])
            if not measure then
                if out[k+6]==1 then
                    rot=rot or c:K2_GetActorRotation()
                    local a=rot
                    if id>0 then a=kl:MakeRotFromXZ(axes[id][1],axes[id][2])end
                    m:K2_SetWorldLocationAndRotation(vec(out[k],out[k+1],out[k+2]),a,false,{},true)
                end
                if out[k+7]==1 then
                    local t=m:K2_GetComponentScale()
                    local x,y,z=math.abs(t.X),math.abs(t.Y),math.abs(t.Z)
                    if math.min(x,y,z)>.001 then
                        if q.ball then m:SetSphereRadius(out[k+3]/math.min(x,y,z),false)
                        else m:SetBoxExtent(vec(out[k+3]/x,out[k+4]/y,out[k+5]/z),false) end
                    end
                end
                q.ready,q.moving=true,id>0
            end
        end
        return true,n,maximum
    end
    return run
end
return M
