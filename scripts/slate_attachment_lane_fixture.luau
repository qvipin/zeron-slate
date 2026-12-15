local root=require("./lanes_fixture")
local store=require("@app/screens/chat/store") :: any
local pending
ui.command {id="delay_send",title="Hold a side chat message",run=function()
 store.send=function(req)
  return {after=function(_,ok,bad) pending=bad end}
 end
end}
ui.command {id="fail_send",title="Reject the upload",run=function() pending({message="too_large"}) end}
return root
