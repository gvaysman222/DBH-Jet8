-- Existing Lada chassis only. Run after glassguard, seating and dials.
local M={}
function M.attach(root,r)
    if r.model~="Priora_game" then return function()end end
    if r.prioraState then return r.prioraState.update end
    local state={camera={X=11.5,Y=6.5,Z=72.8},tick=0,errors={}}
    r.prioraState=state
    local updates={}
    local function fail(k,e)
        state.errors[k]=tostring(e)
        print("[Priora] "..k.." "..tostring(e).."\n")
        if k=="driver" and state.release then pcall(state.release)end
    end
    for _,k in ipairs({"wheel","glass","cabin","driver"}) do
        local ok,fn=pcall(function()return require("priora_"..k).attach(root,r)end)
        if ok then updates[#updates+1]={k,fn} else fail(k,fn)end
    end
    local function update()
        state.tick=state.tick+1
        for _,pair in ipairs(updates)do
            if pair[2] then
                local ok,e=pcall(pair[2])
                if not ok then pair[2]=nil;fail(pair[1],e)end
            end
        end
        return state
    end
    state.update=update
    return update
end
return M
