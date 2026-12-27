-- A non-interactive information panel on the existing new-game car screen.
-- No writes to GameInstance.StartCar, no mouse focus or input mode changes.
local M={}
local N=require("network")
local models={false,"Priora_game","LC200_game"}
local cars={"Dada","Lada Priora","Land Cruiser 200"}
local faults={"random","empty_fuel","no_oil","rust","loose"}
local labels={"Случайная","Пустой бак","Без масла","Ржавчина","Незакреплённая деталь"}
local function v(o)return (type(o)=="userdata"or type(o)=="table") and o:IsValid()end
local function log(s)print("[StarterUI] "..s.."\n")end
local function str(o)return type(o)=="string"and o or o:ToString()end
local function name(o)return str(o:GetFName())end
local function cls(o)return name(o:GetClass())end
local function call(fn,...)
    local ok,val=pcall(fn,...)
    if ok then return val end
end
local function clean(s)return (s:lower():gsub("[^%a%d]",""))end
local function starts(s)
    return s:find("startcar",1,true) or s:find("startercar",1,true)
        or s:find("carstart",1,true) or s:find("startvehicle",1,true)
        or s:find("firstcar",1,true) or s:find("startingcar",1,true)
end
local function choose(s)
    return s:find("selectcar",1,true) or s:find("carselect",1,true)
        or s:find("choosecar",1,true) or s:find("selectvehicle",1,true)
end
local function create(s)
    return s:find("newgame",1,true) or s:find("newsave",1,true) or s:find("creategame",1,true)
        or s:find("newworld",1,true) or s:find("createsave",1,true)
        or s:find("createworld",1,true) or s:find("createparty",1,true)
end
local function isDada(s)
    s=clean(s or "")
    return s:find("ladacarnew",1,true) or s:find("dada",1,true)
end
local function shown(o)
    if not v(o) or name(o):find("Default__",1,true) then return false end
    local p=o
    for j=1,12 do
        if not v(p) then break end
        local is=call(function()return p:IsVisible()end)
        if is==false or (is==nil and (p.Visibility==1 or p.Visibility==2)) then return false end
        local up=call(function()return p:GetParent()end)
        if not v(up)then break end
        if up:IsA(StaticFindObject("/Script/UMG.WidgetSwitcher")) then
            local active=up:GetActiveWidget()
            if not v(active) or active:GetAddress()~=p:GetAddress() then return false end
        end
        p=up
    end
    return true
end
local function visible(o)
    if not v(o) then return false end
    return call(shown,o)==true
end
local function stock(gi)
    local a=gi.StartCar
    return v(a)and name(a)or ""
end
local function inspect(pc,gi,diagnostic,own)
    local top,found,labelsSeen={},{},{}
    local car=call(stock,gi) or ""
    local selected,dada,starting,newGame,load=false,false,false,false,false
    local anchor
    local function record(n)
        local s=clean(n)
        if starts(s) then starting=true end
        if choose(s) then selected=true end
        if create(s) then newGame=true end
        if s:find("loadgame") or s:find("loadsave") then load=true end
    end
    for _,w in ipairs(FindAllOf("UserWidget") or {})do
        if visible(w) then
            local key=cls(w)
            local viewport=call(function()return w:IsInViewport()end)
            if viewport then top[#top+1]=key end
            if not found[key] then found[key]=true;record(key) end
        end
    end
    -- Limit traversal to the menu. Never log user-entered text or saves.
    for _,kind in ipairs({"TextBlock","RichTextBlock"}) do
      for _,w in ipairs(FindAllOf(kind)or{}) do
        if visible(w) and (not v(own) or own:GetAddress()~=w:GetAddress()) then
            local key=name(w)
            local s=clean(key)
            local text=call(function()return str(w:GetText())end) or ""
            local caption=text:lower()
            if caption:match("^%s*dada[%s%d%-]*$") or text:match("^%s*Дада%s*$") or text:match("^%s*ДАДА%s*$") then
                dada=true;anchor=w
            end
            if starts(s) or choose(s) or caption:find("starting car",1,true)
                or caption:find("starter car",1,true) or text:find("Стартовая маш",1,true)
                or text:find("СТАРТОВАЯ МАШ",1,true) or text:find("Стартовый авт",1,true)
                or text:find("СТАРТОВЫЙ АВТ",1,true) then starting=true;anchor=anchor or w end
            if diagnostic and #labelsSeen<32 and (s:find("car")or s:find("save")or s:find("start")or s:find("vehic")or s:find("new")) then
                labelsSeen[#labelsSeen+1]=key
            end
        end
      end
    end
    local keys={}
    for k in pairs(found)do keys[#keys+1]=k end
    table.sort(keys);table.sort(top)
    local screen=table.concat(top,",")
    local active=starting or (selected and (dada or newGame or isDada(car))) or (dada and not load) or (newGame and isDada(car) and not load)
    local info=("top=%s StartCar=%s dada=%s active=%s widgets=%s fields=%s"):format(
        screen,car,tostring(dada),tostring(not not active),table.concat(keys,","):sub(1,1000),table.concat(labelsSeen,","):sub(1,360))
    return {auto=not not active,anchor=anchor,screen=screen,stock=car,diagnosis=info,loaded=load and not newGame and not starting,ready=next(found)~=nil}
end
local function remove(view)
    if view and v(view.obj) then
        if v(view.sys) then pcall(function()view.sys:RemoveWidget(view.obj)end)
        else pcall(function()view.obj:RemoveFromParent()end) end
    end
end
local function place(pc,anchor)
    -- Viewport positions use logical UI units. Prefer a spot near the native
    -- car selector; retain the corner placement if a geometry lookup fails.
    local slot={Anchors={Minimum={X=0,Y=0},Maximum={X=0,Y=0}},Alignment={X=0,Y=0},
        Offsets={Left=24,Top=104,Right=485,Bottom=152},ZOrder=2200,bAutoRemoveOnWorldRemoved=true}
    if v(anchor) then
        pcall(function()
            local helper=StaticFindObject("/Script/UMG.Default__SlateBlueprintLibrary")
            local layout=StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
            local size=layout:GetViewportSize(pc)
            local scale=layout:GetViewportScale(pc)
            local h,w=size.Y/scale,size.X/scale
            local pt={}
            helper:LocalToViewport(pc,anchor:GetCachedGeometry(),{X=0,Y=0},{},pt)
            if pt.X<=0 or pt.Y<=0 or w<700 or h<450 then return end
            local x=pt.X>540 and pt.X-510 or pt.X+210
            local y=math.max(20,math.min(h-175,pt.Y-44))
            if x>0 and x+490<w then slot.Offsets.Left=x;slot.Offsets.Top=y end
        end)
    end
    return slot
end
local function draw(pc,anchor,old,caption)
    if old and v(old.obj) and v(old.text) and v(old.sys) and old.sys:IsWidgetAdded(old.obj) then
        if caption~=old.caption then old.text:SetText(FText(caption));old.caption=caption end
        return old
    end
    local system=FindFirstOf("GameViewportSubsystem")
    assert(v(system),"GameViewportSubsystem unavailable")
    local border=StaticConstructObject(StaticFindObject("/Script/UMG.Border"),pc)
    assert(v(border),"border unavailable")
    border:SetVisibility(3)
    border:SetBrushColor({R=.013,G=.019,B=.024,A=.91})
    border:SetPadding({Left=17,Top=11,Right=15,Bottom=11})
    local text=StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"),border)
    assert(v(text),"text unavailable")
    text:SetVisibility(3)
    pcall(function()local font=text.Font;font.Size=14;text:SetFont(font)end)
    pcall(function()text:SetColorAndOpacity({SpecifiedColor={R=1,G=.82,B=.55,A=1},ColorUseRule=0})end)
    text:SetText(FText(caption))
    border:SetContent(text)
    local panel={sys=system,obj=border,text=text,caption=caption}
    local ok,err=pcall(function()
        system:AddWidget(border,place(pc,anchor))
        assert(system:IsWidgetAdded(border),"panel not added")
    end)
    if not ok then remove(panel);error(err) end
    return panel
end
local function adapter()
    local helper=require("UEHelpers")
    return {
        clock=os.time,inspect=inspect,draw=draw,remove=remove,
        info=function(pc,gi)
            if not v(pc)or not v(gi)then return end
            local level=pc:GetFullName()
            return {play=level:find("L_MainLevel",1,true)~=nil,authority=pc:HasAuthority(),
                token=pc:GetAddress(),world=N.guid(gi.GUIDSaveActual),save=call(str,gi.SaveName)or""}
        end,
        bind=function(key,fn)
            RegisterKeyBind(Key[key],{ModifierKey.CONTROL,ModifierKey.ALT},function()
                ExecuteInGameThread(function()fn(helper.GetPlayerController(),helper.GetGameInstance())end)
            end)
        end,
        hook=function(api)
            local path="/Game/BP/BP_GameInstance.BP_GameInstance_C:SaveGame"
            if not RegisterHook or not v(StaticFindObject(path))then return false end
            RegisterHook(path,function(ctx,_,_,_,fresh)
                if not api.pending then return end
                pcall(function()
                    if fresh and fresh:get()==true then
                        local gi=ctx:get()
                        local id=v(gi) and N.guid(gi.GUIDSaveActual)
                        if id then api.newSignal=id;log("SaveGame NewSave=true") end
                    end
                end)
            end)
            return true
        end
    }
end
function M.open(root,env)
    local u=env or adapter()
    local api={car=1,fault=1}
    local diagnosed={}
    local function hide()
        if api.panel then u.remove(api.panel);api.panel=nil end
    end
    local function clear()
        api.car=1;api.fault=1;api.pending=nil;api.newSignal=nil;api.manual=false
    end
    local function prompt()
        local ok=api.pending and "   •   Выбрано" or ""
        local defect=api.car==1 and "Штатная" or labels[api.fault]
        return "JET8   /   Стартовая машина"..ok.."\nCtrl+Alt+K     "..cars[api.car]..
            "\nCtrl+Alt+O     "..defect.."\nCtrl+Alt+U     "..(api.pending and "Отменить" or "Подтвердить")..
            "\nНовый мир   •   Jet8Solo или Jet8Coop"
    end
    local function sync(pc,gi,key)
        local now=u.clock()
        if api.pending and now>api.pending.expires then clear()end
        local state=u.info(pc,gi)
        if not state then hide();return end
        if state.play then
            hide()
            if api.pending and api.pending.game and api.pending.game~=state.token then clear() end
            if api.pending then api.pending.game=state.token end
            api.manual=false
            return
        end
        if api.pending and api.pending.game then clear()end
        if not state.authority then hide();return end
        if not key and api.next and now<api.next then return end
        api.next=now+1
        local detail=u.inspect(pc,gi,not api.checked or key=="I",api.panel and api.panel.text)
        local mode=detail.screen..tostring(detail.auto)
        if (detail.ready and not diagnosed[mode])or key=="I"then
            diagnosed[mode]=true;api.checked=true;log(detail.diagnosis)
        end
        if detail.loaded then hide();clear();return end
        if api.manual and api.manual~=detail.screen then api.manual=false end
        if key=="K" and not detail.auto then api.manual=detail.screen end
        if not detail.auto and not api.manual then hide();return end
        if not detail.ready then hide();return end
        if key=="K"then
            api.car=api.car%#models+1;api.pending=nil;api.newSignal=nil
        elseif key=="O" and api.car>1 then
            api.fault=api.fault%#faults+1;api.pending=nil;api.newSignal=nil
        elseif key=="U"then
            if api.pending or api.car==1 then clear()
            elseif api.panel and api.panel.caption==prompt() then
                api.pending={model=models[api.car],defect=faults[api.fault],expires=now+300}
                log("armed "..api.pending.model.." "..api.pending.defect)
            end
        end
        if not api.hooked and u.hook then api.hooked=call(u.hook,api) end
        api.panel=u.draw(pc,detail.anchor,api.panel,prompt())
    end
    function api:tick(pc,gi,key)
        local ok,err=pcall(sync,pc,gi,key)
        if not ok then
            hide()
            if key=="U" then clear() end
            if self.err~=tostring(err)then self.err=tostring(err);log("menu "..self.err) end
        end
    end
    function api:take(pc,gi,world,isNew)
        local p=self.pending
        if not p then return nil,"no selection" end
        local state=u.info(pc,gi)
        local signal=self.newSignal
        clear();hide()
        if isNew~=true then return nil,"existing or unknown world" end
        if u.clock()>p.expires or not state or not state.play or not state.authority then return nil,"inactive" end
        if not N.id(world) or state.world~=world or (p.game and p.game~=state.token)then return nil,"world mismatch" end
        if not (state.save:match("^Jet8Solo%d*$") or state.save:match("^Jet8Coop%d*$")) then return nil,"wrong save" end
        if signal and signal~=world then return nil,"different new save" end
        return {model=p.model,defect=p.defect,newSignal=signal==world}
    end
    function api:cancel()clear();hide()end
    function api:diagnose(pc,gi)self:tick(pc,gi,"I")end
    for _,k in ipairs({"K","O","U","I"})do
        u.bind(k,function(pc,gi)api:tick(pc,gi,k)end)
    end
    return api
end
return M
