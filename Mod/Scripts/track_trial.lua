local M={}
function M.run(root,pc,r)
    local panes={}
    local test={model=r.model,parts={},car=r.car}
    local result=0
    for k,t in pairs(r.tracks)do
        local native=t.w.item
        if native:IsValid() and t.installed then
            local item={RootMeshComponent={RelativeLocation={Z=0}}}
            function item.RootMeshComponent:IsValid()return true end
            function item:IsValid()return native:IsValid()end
            function item:GetAddress()return native:GetAddress()end
            local w={mesh=t.w.mesh,item=item,node=t.w.node}
            test.parts[t.key]=w;test.parts["Door_"..k]=t.door
            panes[#panes+1]={m=t.w.mesh,item=item,mat=t.w.mesh:GetMaterial(0),saved=t.w.mesh.StaticMesh,shown=t.w.mesh:IsVisible(),tag=k}
        end
    end
    local ok,err=pcall(function()
        local tick=require("pane_tracks").attach(root,test)
        for _,s in ipairs({0,12,24,36,48,24,0})do
            for _,p in ipairs(panes)do p.item.RootMeshComponent.RelativeLocation.Z=-34.55*s/48 end
            tick()
            for _,p in ipairs(panes)do
                local m=p.m
                assert(m:IsVisible()==(s<48),"visibility")
                if s<48 then
                    local b=m.StaticMesh:GetBoundingBox()
                    local a=p.tag:sub(1,1)=="F"
                    local expected=(a and 60.196 or 60.314)-s/48*(a and 51.26 or 44.65)
                    assert(math.abs(b.Max.Z-expected)<.09,"top "..p.tag.." "..b.Max.Z.." expected "..expected)
                    assert(m:GetMaterial(0):GetAddress()==p.mat:GetAddress(),"changed glass")
                end
                result=result+1
            end
        end
    end)
    for _,p in ipairs(panes)do
        p.m:SetStaticMesh(p.saved)
        p.m:SetMaterial(0,p.mat)
        p.m:SetVisibility(p.shown,false)
    end
    print(("[Pit-travel] windows=%d passes=%d result=%s error=%s\n"):format(#panes,result,tostring(ok),tostring(err)))
end
return M
