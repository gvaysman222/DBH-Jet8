-- Recognition uses only DBH actors and their actual slot layout.
local N={base="AVS_Template_Vehicle_C",jetPrefix=0x4A384A31}
N.markers={["4a384d31"]="Matiz_game",["4a385031"]="Priora_game",["4a384c31"]="LC200_game"}
N.models={Matiz_game=true,Priora_game=true,LC200_game=true}
function N.id(k)
    return type(k)=="string" and #k==32 and k:match("^[a-f0-9]+$") and not k:match("^0+$") and k or nil
end
function N.guid(g)
    if type(g)=="string" then return N.id(g)end
    if not g or (type(g)~="table"and type(g)~="userdata")then return end
    -- UE4SS returns a TrivialObject for some unavailable properties.
    if type(g.A)~="number" or type(g.B)~="number" or type(g.C)~="number" or type(g.D)~="number"then return end
    return N.id(("%08x%08x%08x%08x"):format(g.A&0xffffffff,g.B&0xffffffff,g.C&0xffffffff,g.D&0xffffffff))
end
function N.admit(s)
    if not s or not s.level or not s.token then return false,"outside gameplay" end
    if s.role=="client" then return s.standalone==false,"passive client" end
    if not N.id(s.world) then return false,"world not ready"end
    return (s.role=="host" and s.standalone==false)or(s.role=="solo" and s.standalone==true),"role mismatch"
end
-- Match exact component class + body-space location, one-to-one. An
-- ambiguity, a contradictory model prefix or a missing group fails closed.
function N.layouts(root)
    local defs={}
    for name in pairs(N.models) do
        local def=assert(loadfile(root.."Platforms/"..name..".lua","t",{}))()
        require("standalone_layout").prepare(root,def)
        local index={}
        for _,q in ipairs(def.mounts) do
            local class=q.class:match("%.([%w_]+)$")
            index[class]=index[class] or {}
            table.insert(index[class],q)
        end
        defs[name]=index
    end
    return defs
end
local function match(def,components,marked)
    local slots,score,doors,wheels,cabin,front,rear={},0,0,0,0,0,0
    for _,item in ipairs(components)do
        local group=def[item.class]
        if group then
            local best,diff=nil,math.huge
            local p=item.pos
            for _,q in ipairs(group)do
                local x,y,z=p.X-q.pos[1],p.Y-q.pos[2],p.Z-q.pos[3]
                local wheel=q.key:match("^Vehicle_Wheel") or q.key:match("^CarWheel")
                -- Suspension can move vertically. Never use a wheel alone for identification.
                local d=x*x+y*y+(wheel and math.max(0,math.abs(z)-24)^2 or z*z)
                if d<=1.25^2 and d<diff then best,diff=q,d end
            end
            if best then
                local k=best.key
                if slots[k] then return end
                slots[k]=item.slot
                score=score+1
                if k:match("^CarDoor") then doors=doors+1 end
                if k:match("^CarWheel") or k:match("^Vehicle_Wheel") then wheels=wheels+1 end
                if k:match("^CarSeat") or k:match("^CarPedal") then cabin=cabin+1 end
                if k=="CarMovableHood" or k=="CarGlassFront" or k=="CarBatteryV2" then front=front+1 end
                if k=="CarMovableBoot" or k=="CarGlassBack" or k=="CarTankGasV2" then rear=rear+1 end
            end
        end
    end
    if marked and score>=12 and doors>=2 and cabin>=2 and front>=1 and rear>=1 then return slots,score end
    if score>=24 and doors==4 and wheels>=4 and cabin>=4 and front>=2 and rear>=2 then return slots,score end
end
function N.recognize(defs,guid,components)
    local prefix=guid and guid:sub(1,8)
    local marked=N.markers[prefix]
    local result
    for name,def in pairs(defs)do
        local slots,score=match(def,components,name==marked)
        if slots then
            if result or (marked and marked~=name) then return end
            result={model=name,slots=slots,score=score,marked=not not marked}
        end
    end
    return result
end
return N
