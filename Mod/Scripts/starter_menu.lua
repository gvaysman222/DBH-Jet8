-- Extend only DBH's existing new-game UComboBoxString. No new UI, input or shortcuts.
local N=require("network")
local M={}
local labels={{"Daewoo Matiz","Matiz_game"},{"Lada Priora","Priora_game"},{"Land Cruiser 200","LC200_game"}}
local function valid(o)return (type(o)=="userdata"or type(o)=="table") and o:IsValid()end
local function str(v)return type(v)=="string" and v or v:ToString()end
local function log(s)print("[StartList] "..s.."\n")end
local function stock(label)
    local s=label:gsub("^%s+",""):gsub("%s+$","")
    return s:lower()=="dada"or s=="Дада"or s=="ДАДА"
end
-- Build 27519596. The actual child widget names in W_Home's widget tree
-- omit the generated class suffix. Don't match the other 54 combo boxes.
local function identity(box)
    if not valid(box)then return end
    local path=box:GetFullName()
    if path:find("Default__",1,true) or not path:find(".W_SessionCreation.",1,true)
        or not path:find(".W_SessionStartCar.",1,true) or not box:IsVisible() then return end
    local size=box:GetOptionCount()
    if size<1 or size>80 then return end
    local seen,index={}
    for i=0,size-1 do
        local name=str(box:GetOptionAtIndex(i))
        if stock(name)then
            if index~=nil then return end
            index=i
        end
        seen[name]=i
    end
    if index~=nil then return seen,index end
end
local function install(box,seen)
    local added={}
    local ok,err=pcall(function()
        for _,e in ipairs(labels)do
            if N.models[e[2]] and seen[e[1]]==nil then
                local i=box:GetOptionCount()
                box:AddOption(e[1])
                added[#added+1]=e[1]
                assert(box:GetOptionCount()==i+1 and str(box:GetOptionAtIndex(i))==e[1],"option rejected")
                seen[e[1]]=i
            end
        end
        if #added>0 then box:RefreshOptions()end
    end)
    if not ok then
        for i=#added,1,-1 do pcall(function()box:RemoveOption(added[i])end)end
        pcall(function()box:RefreshOptions()end)
        error(err)
    end
    if #added>0 then log("Dada + "..table.concat(added,", "))end
end
function M.open(root)
    local api={}
    local bound,box,dada,screen,playing,nextPoll
    local function preferNative(gi,model)
        if not package.loaded.donor_session then return end
        local n=model=="LC200_game"and "Roader" or "LadaCarNew"
        local cls=StaticFindObject("/Game/BP/CarsV2/"..n.."."..n.."_C")
        if not valid(cls)then log("class not loaded "..n);return end
        for _,widget in ipairs(FindAllOf("W_SessionCreation_C")or{})do
            if valid(widget) and valid(widget.W_SessionStartCar)then
                local w=widget.W_SessionStartCar.ComboBoxString_41
                if valid(w)and w:GetAddress()==box:GetAddress()then
                    widget.CurrentStartCar=cls
                    gi.StartCar=cls
                    log("native "..n)
                    return
                end
            end
        end
    end
    local function reset()
        api.pending=nil;api.newSignal=nil
    end
    function api:cancel()reset()end
    local function readChoice(gi)
        if not valid(box) then return end
        local choice=str(box:GetSelectedOption())
        if choice==""then return end
        if stock(choice) and valid(gi.StartCar)then dada=gi.StartCar end
        for _,e in ipairs(labels)do
            if N.models[e[2]] and e[1]==choice then
                if not api.pending or api.pending.model~=e[2]then
                    reset()
                    api.pending={model=e[2],defect="random",expires=os.time()+600}
                    log("selected "..e[2])
                    local ok,why=pcall(preferNative,gi,e[2])
                    if not ok then log("native fallback "..tostring(why))end
                end
                -- The class field is only a factory anchor. Never feed the
                -- native save routine a Lua string or a missing class.
                if valid(dada) and not valid(gi.StartCar)then gi.StartCar=dada end
                return
            end
        end
        reset()
    end
    local function bind()
        if bound or not RegisterHook then return end
        local path="/Game/BP/BP_GameInstance.BP_GameInstance_C:SaveGame"
        if not valid(StaticFindObject(path))then return end
        RegisterHook(path,function(ctx,_,_,_,fresh)
            pcall(function()
                if not fresh or fresh:get()~=true then return end
                local gi=ctx:get()
                if not valid(gi)then return end
                if not playing and valid(box) then readChoice(gi)end
                if not api.pending then return end
                local id=N.guid(gi.GUIDSaveActual)
                if id and (not api.newSignal or api.newSignal==id)then
                    api.newSignal=id;log("confirmed new save")
                end
            end)
        end)
        bound=true
    end
    local function poll(pc,gi)
        if api.pending and os.time()>api.pending.expires then reset()end
        if not valid(pc) or not valid(gi)then return end
        if not pc:HasAuthority()then reset();box=nil;return end
        local token=pc:GetAddress()
        if pc:GetFullName():find("L_MainLevel",1,true)then
            if playing and playing~=token then reset()end
            playing=token;box=nil;dada=nil
            return
        end
        if playing or screen and screen~=token then reset();box=nil;dada=nil end
        screen=token;playing=nil
        bind()
        if valid(box)then
            local seen=identity(box)
            if seen then install(box,seen);readChoice(gi);return end
            box=nil
        end
        local now=os.time()
        if nextPoll and now<nextPoll then return end
        nextPoll=now+1
        local match,entries
        for _,candidate in ipairs(FindAllOf("ComboBoxString")or{})do
            local ok,seen=pcall(identity,candidate)
            if not ok and api.lastProbe~=tostring(seen)then
                api.lastProbe=tostring(seen);log("lookup "..api.lastProbe)
            end
            if ok and seen then
                if match then reset();return end
                match,entries=candidate,seen
            end
        end
        if match then
            box=match
            install(box,entries)
            readChoice(gi)
        end
    end
    function api:tick(pc,gi)
        local ok,err=pcall(poll,pc,gi)
        if not ok then
            reset();box=nil
            if self.last~=tostring(err)then self.last=tostring(err);log(self.last)end
        end
    end
    function api:take(pc,gi,world,isNew)
        local p,id=self.pending,self.newSignal
        reset()
        if not p or not isNew or not valid(pc) or not pc:HasAuthority() or not valid(gi) or
           not N.id(world) or world~=id or world~=N.guid(gi.GUIDSaveActual) or
           not playing or playing~=pc:GetAddress() or os.time()>p.expires then return end
        return p
    end
    return api
end
return M
