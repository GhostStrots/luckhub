-- LuckHub multi-game loader. Set this only after verifying your own deployment.
-- Shared LuckHub image; the letter stays visible until the image loads.
local function attachLuckHubLogo(targets, make, connect, override)
    local images={}
    for _,target in ipairs(targets) do
        local image=make("ImageLabel",target.parent,{Name="LuckHubLogo",BackgroundTransparency=1,
            Position=target.position or UDim2.fromOffset(0,0),Size=target.size or UDim2.fromScale(1,1),
            ImageTransparency=1,ScaleType=Enum.ScaleType.Fit,ZIndex=target.fallback.ZIndex+1,
            ImageRectOffset=override and Vector2.zero or Vector2.new(227,148),
            ImageRectSize=override and Vector2.zero or Vector2.new(800,800)})
        make("UICorner",image,{CornerRadius=UDim.new(0,8)})
        local function refresh()
            if not image.Parent or not target.fallback.Parent then return end
            local loaded=image.IsLoaded
            image.ImageTransparency=loaded and 0 or 1
            target.fallback.TextTransparency=loaded and 1 or 0
        end
        connect(image:GetPropertyChangedSignal("IsLoaded"),refresh)
        images[#images+1]={image=image,refresh=refresh}
    end
    task.spawn(function()
        local ok,asset=pcall(function()
            if type(override)=="string" and override~="" then return override end
            local customAsset=getcustomasset or getsynasset
            if type(customAsset)~="function" or type(writefile)~="function" then return nil end
            local registry=getgenv and getgenv() or _G
            if type(registry.LuckHubLogo6292c7d)=="string" then return registry.LuckHubLogo6292c7d end
            local path="luckhub-logo-6292c7d.png"
            local function valid(bytes)
                return type(bytes)=="string" and #bytes>8 and #bytes<=2*1024*1024 and
                    bytes:sub(1,8)=="\137PNG\13\10\26\10"
            end
            local cached=false
            if type(isfile)=="function" and type(readfile)=="function" and isfile(path) then
                local readOk,bytes=pcall(readfile,path);cached=readOk and valid(bytes)
            end
            if not cached then
                local url="https://raw.githubusercontent.com/GhostStrots/luckhub/6292c7d6a0ed22499fb153f5235e422e5e22ea52/assets/logo.png"
                local transport=request or http_request or (http and http.request)
                local bytes
                if type(transport)=="function" then
                    local response=transport({Url=url,Method="GET",Timeout=10})
                    if type(response)~="table" or response.StatusCode~=200 then return nil end
                    bytes=response.Body
                else bytes=game:HttpGet(url) end
                if not valid(bytes) then return nil end
                writefile(path,bytes)
            end
            local uri=customAsset(path)
            if type(uri)~="string" or uri=="" then return nil end
            registry.LuckHubLogo6292c7d=uri
            return uri
        end)
        if not ok or not asset then return end
        for _,entry in ipairs(images) do
            if entry.image.Parent then entry.image.Image=asset;entry.refresh() end
        end
    end)
end

local API_URL = "https://luckhub-one.vercel.app/api"
local env=getgenv and getgenv() or _G
local Players=game:GetService("Players")
local UIS=game:GetService("UserInputService")
local TS=game:GetService("TweenService")
local H=game:GetService("HttpService")
local player=Players.LocalPlayer
assert(player,"LuckHub must run on the client")
if env.LuckHubKeyWindow then pcall(env.LuckHubKeyWindow.Destroy) end
local connections={}
local alive,busy,selected=true,false,nil
local C={bg=Color3.fromRGB(18,20,24),card=Color3.fromRGB(26,29,34),hover=Color3.fromRGB(33,37,43),
    edge=Color3.fromRGB(49,54,62),text=Color3.fromRGB(239,242,246),muted=Color3.fromRGB(154,163,176),
    mint=Color3.fromRGB(107,226,173),mintBg=Color3.fromRGB(27,48,40),red=Color3.fromRGB(250,132,144)}
local function connect(signal,fn) local c=signal:Connect(fn);connections[#connections+1]=c;return c end
local function make(class,parent,props)
    local o=Instance.new(class);for k,v in pairs(props) do o[k]=v end;o.Parent=parent;return o
end
local function round(o,r) make("UICorner",o,{CornerRadius=UDim.new(0,r)}) end
local function text(parent,value,x,y,w,h,size,color,bold)
    return make("TextLabel",parent,{Text=value,BackgroundTransparency=1,Position=UDim2.fromOffset(x,y),
        Size=UDim2.fromOffset(w,h),Font=bold and Enum.Font.GothamMedium or Enum.Font.Gotham,
        TextSize=size,TextColor3=color,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd})
end
local gui=make("ScreenGui",player:WaitForChild("PlayerGui"),{Name="LuckHubKey",ResetOnSpawn=false,
    IgnoreGuiInset=false,DisplayOrder=90,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
local panel=make("Frame",gui,{Name="Window",Size=UDim2.fromOffset(400,264),Position=UDim2.new(0.5,-200,0.5,-132),
    BackgroundColor3=C.bg,BorderSizePixel=0,Active=true,ClipsDescendants=true})
round(panel,14);make("UIStroke",panel,{Color=C.edge,Thickness=1})
local scale=make("UIScale",panel,{Scale=1})
local header=make("TextButton",panel,{Name="DragHandle",Text="",Size=UDim2.fromOffset(300,58),
    BackgroundTransparency=1,AutoButtonColor=false,Selectable=false})
local mark=make("Frame",header,{Position=UDim2.fromOffset(16,15),Size=UDim2.fromOffset(28,28),BackgroundColor3=C.mintBg,BorderSizePixel=0})
round(mark,8)
local letter=text(mark,"L",0,0,28,28,17,C.mint,true);letter.TextXAlignment=Enum.TextXAlignment.Center
attachLuckHubLogo({{parent=mark,fallback=letter}},make,connect)
text(header,"LuckHub",54,10,200,25,18,C.text,true)
local gameName=text(header,"Game loader",55,35,234,13,10,C.muted)
local close=make("TextButton",panel,{Name="Close",Text="×",Position=UDim2.fromOffset(352,13),Size=UDim2.fromOffset(32,32),
    BackgroundColor3=C.card,BorderSizePixel=0,AutoButtonColor=false,Font=Enum.Font.GothamMedium,TextSize=18,TextColor3=C.text})
round(close,8)
text(panel,"Enter your key",16,66,368,16,12,C.text,true)
local input=make("TextBox",panel,{Name="LicenseKey",Text="",PlaceholderText="Paste your key",ClearTextOnFocus=false,
    Position=UDim2.fromOffset(16,90),Size=UDim2.fromOffset(368,40),BackgroundColor3=C.card,BorderSizePixel=0,
    Font=Enum.Font.Gotham,TextSize=13,TextColor3=C.text,PlaceholderColor3=C.muted,TextXAlignment=Enum.TextXAlignment.Left})
round(input,9);make("UIPadding",input,{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12)})
local unlock=make("TextButton",panel,{Name="Unlock",Text="Checking game…",Position=UDim2.fromOffset(16,144),
    Size=UDim2.fromOffset(368,38),BackgroundColor3=C.mint,BorderSizePixel=0,AutoButtonColor=false,
    Font=Enum.Font.GothamMedium,TextSize=12,TextColor3=C.bg})
round(unlock,9)
local status=text(panel,"Connecting…",16,194,368,20,11,C.muted)
text(panel,"One key · all supported games",16,234,368,14,9,C.muted)
local window={}
function window.Destroy()
    if not alive then return end
    alive=false;input.Text=""
    for _,c in ipairs(connections) do c:Disconnect() end
    gui:Destroy()
    if env.LuckHubKeyWindow==window then env.LuckHubKeyWindow=nil end
end
env.LuckHubKeyWindow=window
local function show(message,isError)
    if alive then status.Text=message;status.TextColor3=isError and C.red or C.muted end
end
local function fit()
    local v=gui.AbsoluteSize
    if v.X<1 or v.Y<1 then local camera=workspace.CurrentCamera;v=camera and camera.ViewportSize or Vector2.new(1280,720) end
    scale.Scale=math.min(1,math.max(0.1,(v.X-24)/400),math.max(0.1,(v.Y-24)/264))
    local p=panel.Position
    panel.Position=UDim2.fromOffset(math.clamp(p.X.Scale*v.X+p.X.Offset,8,math.max(8,v.X-400*scale.Scale-8)),
        math.clamp(p.Y.Scale*v.Y+p.Y.Offset,8,math.max(8,v.Y-264*scale.Scale-8)))
end
local drag,dragStart,dragPosition
connect(header.InputBegan,function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        drag=i;dragStart=i.Position;dragPosition=panel.Position
    end
end)
connect(UIS.InputChanged,function(i)
    if drag and (i==drag or (drag.UserInputType==Enum.UserInputType.MouseButton1 and i.UserInputType==Enum.UserInputType.MouseMovement)) then
        local d=i.Position-dragStart;panel.Position=UDim2.new(dragPosition.X.Scale,dragPosition.X.Offset+d.X,dragPosition.Y.Scale,dragPosition.Y.Offset+d.Y);fit()
    end
end)
connect(UIS.InputEnded,function(i) if i==drag then drag=nil end end)
connect(UIS.WindowFocusReleased,function() drag=nil end)
connect(gui:GetPropertyChangedSignal("AbsoluteSize"),fit)
connect(close.Activated,window.Destroy)
connect(close.MouseEnter,function() TS:Create(close,TweenInfo.new(0.1),{BackgroundColor3=C.hover}):Play() end)
connect(close.MouseLeave,function() TS:Create(close,TweenInfo.new(0.1),{BackgroundColor3=C.card}):Play() end)
fit()

local transport=request or http_request or (http and http.request)
local errors={KEY_REJECTED="Key invalid, expired, or revoked.",RATE_LIMITED="Too many attempts. Wait a minute.",
    UNSUPPORTED_GAME="This game isn't supported yet.",SESSION_EXPIRED="Session expired. Try again.",
    SERVICE_NOT_CONFIGURED="Server isn't ready yet.",SERVICE_UNAVAILABLE="Server unavailable. Try again.",
    WRONG_GAME="Game changed. Run the loader again."}
local function call(action,payload,token,raw,gameId)
    local url=API_URL.."?action="..action
    if gameId then url=url.."&game="..H:UrlEncode(gameId).."&placeId="..H:UrlEncode(tostring(game.PlaceId)) end
    local headers={Accept=raw and "text/plain" or "application/json"}
    if token then headers.Authorization="Bearer "..token end
    local options={Url=url,Method=payload and "POST" or "GET",Headers=headers,Timeout=10}
    if payload then headers["Content-Type"]="application/json";options.Body=H:JSONEncode(payload) end
    local ok,response=pcall(transport,options)
    if not ok or type(response)~="table" or type(response.Body)~="string" then return nil,"Connection failed. Try again." end
    if #response.Body>2*1024*1024 then return nil,"Response is too large." end
    local success=type(response.StatusCode)=="number" and response.StatusCode>=200 and response.StatusCode<300
    if raw and success then return response.Body end
    local decodedOk,data=pcall(function() return H:JSONDecode(response.Body) end)
    if not decodedOk or type(data)~="table" then return nil,"Server response wasn't recognized." end
    if not success then return nil,errors[data.error] or "Request failed. Try again." end
    return data
end
local function supports(row)
    if type(row)~="table" or type(row.id)~="string" or type(row.name)~="string" or type(row.placeIds)~="table" then return false end
    for _,id in ipairs(row.placeIds) do if tostring(id)==tostring(game.PlaceId) then return true end end
    return false
end
local function submit()
    if not alive or busy or not selected then return end
    local key=input.Text:match("^%s*(.-)%s*$")
    if #key<1 or #key>256 then show("Enter a valid key.",true);return end
    busy=true;unlock.Text="Checking…";show("Checking key…")
    local authorized,err=call("check",{key=key,placeId=tostring(game.PlaceId)})
    key=nil
    if not alive then return end
    if not authorized then busy=false;unlock.Text="Unlock";show(err,true);return end
    if type(authorized.token)~="string" or #authorized.token~=43 or not authorized.token:match("^[%w_%-]+$") or
        not supports(authorized.game) or authorized.game.id~=selected.id then
        busy=false;unlock.Text="Unlock";show("Server response wasn't recognized.",true);return
    end
    input.Text="";show("Loading "..selected.name.."…")
    local source,loadError=call("module",nil,authorized.token,true,selected.id)
    authorized=nil
    if not alive then return end
    if not source then busy=false;unlock.Text="Unlock";show(loadError,true);return end
    local chunk,compileError=loadstring(source,"LuckHub/"..selected.id)
    source=nil
    if type(chunk)~="function" then busy=false;unlock.Text="Unlock";show("Game script couldn't load.",true);return end
    panel.Visible=false
    local ok,result=pcall(chunk)
    if not alive then return end
    if not ok then
        panel.Visible=true;busy=false;unlock.Text="Unlock";show("Game script couldn't start.",true)
        warn("LuckHub game module failed to start.");return
    end
    if type(result)=="table" then env.LuckHubActiveModule=result end
    window.Destroy()
end
connect(unlock.Activated,submit)
connect(input.FocusLost,function(enter) if enter then submit() end end)
task.spawn(function()
    if not API_URL:match("^https://[%w%.%-]+/api$") then unlock.Text="Unavailable";show("Server isn't set up yet.",true);return end
    if type(transport)~="function" or type(loadstring)~="function" then unlock.Text="Unavailable";show("This runtime isn't supported.",true);return end
    local data,err=call("games")
    if not alive then return end
    if not data or type(data.games)~="table" then unlock.Text="Unavailable";show(err or "Couldn't check this game.",true);return end
    for _,row in ipairs(data.games) do if supports(row) then selected=row;break end end
    if not selected then unlock.Text="Unavailable";show("This game isn't supported yet.",true);return end
    gameName.Text=selected.name;unlock.Text="Unlock";show("Ready")
end)
