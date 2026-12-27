-- Append-only sidecar per world. The host is the sole writer.
-- Only stable, canonical IDs from the runtime adapter may reach this module.
local M={}
local function valid(v)
    return type(v)=="string" and #v<=96 and v:match("^[a-z0-9_-]+$")~=nil
end
function M.open(folder,world)
    assert(valid(world),"bad world id")
    local path=folder.."/jet8-"..world..".log"
    local file,err=io.open(path,"a+b")
    if not file then return nil,err end
    assert(file:seek("set",0))
    local data=assert(file:read("a"))
    file:close()
    local records={}
    local bytes=0
    for row in data:gmatch("([^\n]*)\n") do
        local w,id,tag=row:match("^J8/1 ([^ ]+) ([^ ]+) ([CS])$")
        if w~=world or not valid(id) or
            (tag=="C" and records[id]) or (tag=="S" and records[id]~="charged") then
            return nil,"invalid ledger at byte "..bytes
        end
        bytes=bytes+#row+1
        records[id]=tag=="C" and "charged" or "spent"
    end
    if bytes~=#data then return nil,"incomplete ledger" end
    local failed=false
    local function save(id,state)
        if failed or not valid(id) then return false end
        local tag
        if state=="charged" and not records[id] then tag="C"
        elseif state=="spent" and records[id]=="charged" then tag="S"
        else return false end
        local line="J8/1 "..world.." "..id.." "..tag.."\n"
        failed=true
        local out=io.open(path,"r+b")
        if not out then return false end
        local ok=out:seek("end")==bytes and out:write(line) and out:flush()
        local closed=out:close()
        if not ok or not closed then return false end
        local check=io.open(path,"rb")
        if not check then return false end
        ok=check:seek("set",bytes)==bytes and check:read("a")==line
        check:close()
        if not ok then return false end
        records[id]=state
        bytes=bytes+#line
        failed=false
        return true
    end
    return save,records
end
return M
