local M={}
function M.attach(root,r)
    local update=require("mirror_seated").attach(root,r)
    local ok,fn=pcall(function()return require("frame_budget").bind(r,update)end)
    if ok then return fn end
    return update
end
return M
