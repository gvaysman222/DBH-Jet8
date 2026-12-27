-- Plain-text, versioned sidecar. Never evaluate persisted data as Lua.
local M={models={Matiz_game=true,LC200_game=true,Priora_game=true}}
M.tags={Matiz_game="4a384d31",Priora_game="4a385031",LC200_game="4a384c31"}
function M.id(s)return type(s)=="string" and #s==32 and s:match("^%x+$") and not s:match("^0+$")end
function M.guid(g)
    if not g then return end
    local s=("%08x%08x%08x%08x"):format(g.A&0xffffffff,g.B&0xffffffff,g.C&0xffffffff,g.D&0xffffffff)
    if M.id(s)then return s end
end
function M.struct(id)
    assert(M.id(id),"invalid vehicle or part ID")
    local function n(i)
        local x=tonumber(id:sub(i,i+7),16)
        return x>=0x80000000 and x-0x100000000 or x
    end
    return {A=n(1),B=n(9),C=n(17),D=n(25)}
end
function M.class(path)
    return type(path)=="string" and #path<360 and path:match("^/Game/BP/CarsV2/System/Actors/[%w_/]+%.[%w_]+_C$")~=nil
end
local function number(x)
    x=assert(tonumber(x),"invalid number")
    assert(math.abs(x)<1e10,"coordinate out of range")
    return x
end
local function sorted(map)
    local keys={}
    for k in pairs(map)do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end
local function encode(records,world)
    local lines={"J8AVS2 "..world}
    for _,id in ipairs(sorted(records))do
        local r=records[id];local p=r.pos
        lines[#lines+1]=("car %s %s %.8f %.8f %.8f %.6f"):format(id,r.model,p.X,p.Y,p.Z,r.yaw)
        if r.starter then lines[#lines+1]="starter "..r.starter end
        if r.garagePart then
            local a=r.garagePart
            lines[#lines+1]=("garage %s %s %.6f %.6f %.6f"):format(a.key,a.id,a.pos.X,a.pos.Y,a.pos.Z)
        end
        for _,key in ipairs(sorted(r.items))do
            local a=r.items[key]
            lines[#lines+1]=table.concat({"part",key,a.class,a.id,tostring(a.quantity or "-"),tostring(a.charge or "-")}," ")
        end
        for _,k in ipairs(sorted(r.wear or {})) do lines[#lines+1]=("wear %s %.5f"):format(k,r.wear[k])end
        lines[#lines+1]="end"
    end
    return table.concat(lines,"\n").."\ncomplete\n"
end
local function decode(data,world)
    assert(data:len()<16*1024*1024 and data:sub(-10)=="\ncomplete\n","incomplete registry")
    local found,used,current,header,done={},{},nil,false,false
    for line in data:gmatch("([^\n]*)\n") do
        assert(not done,"trailing record")
        if not header then assert(line=="J8AVS2 "..world,"world mismatch");header=true
        elseif line=="complete" then assert(not current,"unclosed car");done=true
        elseif line=="end" then assert(current,"missing car");current=nil
        elseif line:sub(1,8)=="starter "then
            local defect=line:sub(9)
            assert(current and not current.starter and ({rust=true,empty_fuel=true,no_oil=true,loose=true})[defect],"invalid starter")
            current.starter=defect
        elseif line:sub(1,7)=="garage "then
            local k,id,x,y,z=line:match("^garage (%w+) (%x+) (%S+) (%S+) (%S+)$")
            assert(current and current.starter=="loose" and not current.garagePart and k=="CarBatteryV2" and M.id(id),"invalid garage part")
            current.garagePart={id=id,key=k,pos={X=number(x),Y=number(y),Z=number(z)}}
        elseif line:sub(1,5)=="wear "then
            local k,w=line:match("^wear (%w+) (%S+)$")
            assert(current and k and number(w)>=0 and number(w)<=1,"invalid wear")
            current.wear=current.wear or {};current.wear[k]=number(w)
        elseif line:sub(1,4)=="car " then
            local id,name,x,y,z,yaw=line:match("^car (%x+) ([%w_]+) (%S+) (%S+) (%S+) (%S+)$")
            assert(not current and M.id(id) and not found[id] and M.models[name],"invalid car")
            current={id=id,model=name,pos={X=number(x),Y=number(y),Z=number(z)},yaw=number(yaw),items={}}
            found[id]=current
        else
            local k,c,id,q,f=line:match("^part ([%w_.]+) (%S+) (%x+) (%S+) (%S+)$")
            assert(current and M.id(id) and not used[id] and not current.items[k] and M.class(c),"invalid part")
            used[id]=true
            local a={class=c,id=id}
            if q~="-" then a.quantity=number(q)end
            if f~="-" then a.charge=number(f)end
            current.items[k]=a
        end
    end
    assert(done,"no completion marker")
    return found
end
local function read(file)
    local f,err,no=io.open(file,"rb")
    if not f then assert(no==2,err);return end
    local data=assert(f:read("a"));f:close()
    return data
end
function M.load(path,world)
    local data=read(path) or read(path..".bak")
    return data and decode(data,world) or {},data==nil
end
function M.save(path,world,records)
    local text=encode(records,world)
    decode(text,world)
    local old=read(path)
    if old==text then return true end
    if old then decode(old,world) end
    local tmp=path..".new"
    local f=assert(io.open(tmp,"wb"))
    local ok,err=f:write(text)
    assert(f:close() and ok,err)
    assert(read(tmp)==text,"verification failed")
    local backup=path..".bak"
    if old then
        if read(backup) then assert(os.remove(backup))end
        assert(os.rename(path,backup))
    end
    local committed,msg=os.rename(tmp,path)
    if not committed and old then os.rename(backup,path) end
    assert(committed,msg)
    return true
end
M.encode,M.decode=encode,decode
return M
