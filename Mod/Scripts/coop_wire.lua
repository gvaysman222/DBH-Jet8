-- One replicated, non-rendering SceneComponent per actor. No client RPCs.
-- Socket name = immutable session, type and identity. The two transform
-- vectors replicate separately, so a record never spans the two fields.
local W={models={"LC200_game","Matiz_game","Priora_game"},slots=require("coop_slots"),
    heartbeat=2000,maxId=2097151}
local function reverse(t)
    local out={}
    for i,s in ipairs(t)do assert(not out[s]);out[s]=i end
    return out
end
W.model=reverse(W.models);W.slot=reverse(W.slots)
local limits={C={3},P={3,#W.slots,W.maxId,#W.slots},F={4095,4095,4095,255,255},
    D={3600,3000,16000,1000,300,255},J={W.maxId,4,99999999999}}
local function valid(k,id,r)
    local b=limits[k]
    if not b or #r~=#b or not id or id<1 or id>W.maxId then return false end
    for i,n in ipairs(r)do
        if not math.tointeger(n) or n<0 or n>b[i]then return false end
    end
    if k=="C" then return r[1]>0 end
    if k=="P"then return r[1]>0 and r[2]>0 and (r[3]==0)==(r[4]==0)end
    if k=="J"then return r[2]>0 and (r[2]==2 or r[2]==3)==(r[3]>0)end
    return true
end
function W.row(k,id,...)
    local r={...}
    assert(valid(k,id,r),"invalid Jet8 state "..k)
    r.kind=k;r.id=id
    return r
end
function W.name(epoch,q)
    return ("J8V2_%d_%s_%d_%d_%d"):format(epoch,q.kind,q.model or 0,q.slot or 0,q.id)
end
function W.parse(name)
    local e,k,m,s,i=name:match("^J8V2_(%d+)_([CPJ])_(%d+)_(%d+)_(%d+)$")
    if not e then return end
    e,m,s,i=tonumber(e),tonumber(m),tonumber(s),tonumber(i)
    if e<1 or e>2147483647 or i<1 or i>W.maxId then return end
    if (k=="J" and m~=0)or (k~="J" and not W.models[m]) then return end
    if (k=="P" and not W.slots[s])or (k~="P" and s~=0) then return end
    return {epoch=e,id=i,model=m,slot=s,kind=k}
end
-- UE 5.2 uses doubles. Store exact binary fractions in a child with no
-- geometry or collision. Alternate ranges to exceed UE's transform epsilon.
local unit=16777216
local function pack(pulse,x,y,z)
    local base=pulse and 4 or 2
    return {X=base+x/unit,Y=base+y/unit,Z=base+z/unit}
end
function W.encode(r,pulse,now)
    if r.kind=="P"then return pack(pulse,r[3],r[4],0)end
    if r.kind=="D"then
        return pack(pulse,r[1]+r[6]*4096,r[2]+r[5]*4096,r[3]+r[4]*16384)
    end
    if r.kind=="F"then
        return pack(pulse,r[1]*256+r[4],r[2]*256+r[5],r[3])
    end
    if r.kind=="J"then
        local age=r[3]==0 and 0 or math.min(2047,math.max(0,(now-r[3])//10))
        return pack(pulse,r[1]+r[2]*2097152,r[3]%unit,(r[3]//unit)*2048+age)
    end
end
function W.decode(meta,k,vec,now)
    if not vec then return end
    local b=math.floor(vec.X)
    if (b~=2 and b~=4)or math.floor(vec.Y)~=b or math.floor(vec.Z)~=b then return end
    local x,y,z=math.tointeger((vec.X-b)*unit),math.tointeger((vec.Y-b)*unit),math.tointeger((vec.Z-b)*unit)
    if not x or not y or not z then return end
    local r
    if k=="P"and z==0 then r={meta.model,meta.slot,x,y}
    elseif k=="D"then r={x%4096,y%4096,z%16384,z//16384,y//4096,x//4096}
    elseif k=="F"then r={x//256,y//256,z,x%256,y%256}
    elseif k=="J"then
        r={x%2097152,x//2097152,y+(z//2048)*unit}
        r.stamp=r[3]+(z%2048)*10
    end
    if not r or not valid(k,meta.id,r)then return end
    r.id=meta.id;r.kind=k;r.time=now
    return r
end
function W.equal(a,b)
    if a==b then return true end
    if not a or not b or a.kind~=b.kind or a.id~=b.id then return false end
    for i=1,#a do if a[i]~=b[i]then return false end end
    return true
end
return W
