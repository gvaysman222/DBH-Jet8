local M={}
local function v(o)return o and o:IsValid()end
function M.test(root,pc,r)
    local f=assert(io.open(root.."state/clear-m.txt","r"))
    local cmd=f:read("l");f:close()
    if cmd=="trial" then require("track_trial").run(root,pc,r);return end
    if cmd=="final" then require("pane_finish").test(root,pc,r);return end
    if cmd=="inspect"then
        for _,q in ipairs(FindAllOf("MaterialInstanceConstant")or{})do
            if v(q) and q:GetFName():ToString():lower():find("glass") then
                local names={}
                q.ScalarParameterValues:ForEach(function(_,entry)
                    local a=entry:get()
                    names[#names+1]=a.ParameterInfo.Name:ToString().."="..("%.3f"):format(a.ParameterValue)
                end)
                q.VectorParameterValues:ForEach(function(_,entry)
                    local a=entry:get()
                    local t=a.ParameterValue
                    names[#names+1]=a.ParameterInfo.Name:ToString()..("=(%.2f %.2f %.2f %.2f)"):format(t.R,t.G,t.B,t.A)
                end)
                if #names>0 then print("[Pit-glass] "..q:GetFName():ToString().." "..table.concat(names," ").."\n")end
            end
        end
        return
    end
    for _,cls in ipairs({"Material","MaterialInstanceConstant"})do
        for _,m in ipairs(FindAllOf(cls) or {})do
            if v(m) and m:GetFName():ToString()==cmd and cmd:lower():find("glass") then
                for _,q in ipairs(r.inner.panes)do
                    local main,key=q[2],q[3]
                    main:SetMaterial(key=="Windshield" and 1 or 0,m)
                    local tr=r.tracks[key:sub(-2)]
                    if tr then tr.mat=m end
                end
                print("[Pit-glass] "..m:GetFullName().."\n")
                return
            end
        end
    end
end
return M
