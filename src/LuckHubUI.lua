-- LuckHub UI kit 1.0. Shared presentation; game-specific callbacks belong in the adapter.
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

local LuckHubUI=(function()
    local Theme={bg=Color3.fromRGB(18,20,24),card=Color3.fromRGB(26,29,34),
        hover=Color3.fromRGB(33,37,43),edge=Color3.fromRGB(49,54,62),
        text=Color3.fromRGB(239,242,246),muted=Color3.fromRGB(154,163,176),
        accent=Color3.fromRGB(107,226,173),accentBg=Color3.fromRGB(27,48,40),
        track=Color3.fromRGB(63,70,81),warning=Color3.fromRGB(237,196,115),
        error=Color3.fromRGB(250,132,144)}
    local function new(config)
        config=config or {}
        local Players=game:GetService("Players")
        local UIS=game:GetService("UserInputService")
        local TS=game:GetService("TweenService")
        local player=Players.LocalPlayer
        assert(player,"LuckHub must run on the client")
        local connections,cleanups,toggles,bindings={},{},{},{}
        local animations=setmetatable({},{__mode="k"})
        local destroyed,destroying,minimized=false,false,false
        local activePage,capture="Main",nil
        local width,height=400,448
        local window={}
        local function connect(signal,fn)
            local c=signal:Connect(fn);connections[#connections+1]=c;return c
        end
        local function make(class,parent,props)
            local o=Instance.new(class)
            for k,v in pairs(props or {}) do o[k]=v end
            o.Parent=parent;return o
        end
        local function round(o,r) make("UICorner",o,{CornerRadius=UDim.new(0,r or 10)}) end
        local function stroke(o)
            make("UIStroke",o,{Color=Theme.edge,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        end
        local function tween(o,props,duration)
            if animations[o] then animations[o]:Cancel() end
            local a=TS:Create(o,TweenInfo.new(duration or 0.16,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),props)
            animations[o]=a;a:Play()
        end
        local function text(parent,value,x,y,w,h,size,color,bold)
            return make("TextLabel",parent,{Text=value or "",BackgroundTransparency=1,
                Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
                Font=bold and Enum.Font.GothamMedium or Enum.Font.Gotham,TextSize=size or 12,
                TextColor3=color or Theme.text,TextXAlignment=Enum.TextXAlignment.Left,
                TextTruncate=Enum.TextTruncate.AtEnd})
        end
        local function pointer(input)
            return input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch
        end
        local function feedback(o)
            local hover,focus,pressed=false,false,false
            local function paint()
                tween(o,{BackgroundColor3=pressed and Theme.track or (hover or focus) and Theme.hover or Theme.card},0.1)
            end
            connect(o.MouseEnter,function() hover=true;paint() end)
            connect(o.MouseLeave,function() hover=false;pressed=false;paint() end)
            connect(o.SelectionGained,function() focus=true;paint() end)
            connect(o.SelectionLost,function() focus=false;pressed=false;paint() end)
            connect(o.InputBegan,function(i) if pointer(i) then pressed=true;paint() end end)
            connect(o.InputEnded,function(i) if pointer(i) then pressed=false;paint() end end)
        end
        local function button(parent,value,x,y,w,h)
            local b=make("TextButton",parent,{Text=value,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
                BackgroundColor3=Theme.card,BorderSizePixel=0,AutoButtonColor=false,
                Font=Enum.Font.GothamMedium,TextSize=11,TextColor3=Theme.text})
            round(b,8);feedback(b);return b
        end
        local function keyName(key)
            if not key then return "None" end
            if key==Enum.KeyCode.RightShift then return "Right Shift" end
            if key==Enum.KeyCode.LeftShift then return "Left Shift" end
            return key.Name
        end
        local gui=make("ScreenGui",config.Parent or player:WaitForChild("PlayerGui"),{
            Name=config.Name or "LuckHub",ResetOnSpawn=false,IgnoreGuiInset=false,
            DisplayOrder=80,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
        local panel=make("Frame",gui,{Name="Window",BackgroundTransparency=1,Active=true,
            Size=UDim2.fromOffset(width,height),Position=config.Position or UDim2.new(0,24,0.5,-height/2)})
        local scale=make("UIScale",panel,{Scale=1})
        local shadow=make("Frame",panel,{Position=UDim2.fromOffset(0,6),Size=UDim2.fromScale(1,1),
            BackgroundColor3=Color3.new(0,0,0),BackgroundTransparency=0.65,BorderSizePixel=0,ZIndex=1})
        round(shadow,15)
        local shell=make("Frame",panel,{Name="Shell",Size=UDim2.fromScale(1,1),BackgroundColor3=Theme.bg,
            BorderSizePixel=0,ClipsDescendants=true,ZIndex=2})
        round(shell,14);stroke(shell)
        local header=make("TextButton",shell,{Name="DragHandle",Text="",BackgroundTransparency=1,
            Size=UDim2.fromOffset(300,58),AutoButtonColor=false,Selectable=false})
        local mark=make("Frame",header,{Position=UDim2.fromOffset(16,15),Size=UDim2.fromOffset(28,28),
            BackgroundColor3=Theme.accentBg,BorderSizePixel=0})
        round(mark,8)
        local letter=text(mark,"L",0,0,28,28,17,Theme.accent,true)
        letter.TextXAlignment=Enum.TextXAlignment.Center
        text(header,"LuckHub",54,10,200,25,18,Theme.text,true)
        local gameTitle=text(header,config.Game or "Universal",55,35,234,13,10,Theme.muted)
        local minimize=button(shell,"−",312,13,32,32);minimize.Name="Minimize";minimize.TextSize=18
        local close=button(shell,"×",352,13,32,32);close.Name="Close";close.TextSize=18
        local nav=make("Frame",shell,{Name="Navigation",Position=UDim2.fromOffset(16,64),
            Size=UDim2.fromOffset(368,34),BackgroundColor3=Theme.card,BorderSizePixel=0})
        round(nav,9)
        local indicator=make("Frame",nav,{Position=UDim2.fromOffset(3,3),Size=UDim2.fromOffset(181,28),
            BackgroundColor3=Theme.hover,BorderSizePixel=0})
        round(indicator,7)
        local tabs,pages={},{}
        for index,name in ipairs({"Main","Keys"}) do
            local b=make("TextButton",nav,{Name=name.."Tab",Text=name,BackgroundTransparency=1,
                Position=UDim2.fromOffset((index-1)*184,0),Size=UDim2.fromOffset(184,34),
                Font=Enum.Font.GothamMedium,TextSize=12,TextColor3=Theme.muted,AutoButtonColor=false})
            tabs[name]=b
            pages[name]=make("ScrollingFrame",shell,{Name=name,Position=UDim2.fromOffset(16,110),
                Size=UDim2.new(1,-32,1,-166),BackgroundTransparency=1,BorderSizePixel=0,ClipsDescendants=true,
                CanvasSize=UDim2.fromOffset(0,0),ScrollBarThickness=2,ScrollBarImageColor3=Theme.track,
                ScrollingDirection=Enum.ScrollingDirection.Y,ElasticBehavior=Enum.ElasticBehavior.WhenScrollable})
            connect(b.Activated,function() window:SetPage(name) end)
        end
        local divider=make("Frame",shell,{Position=UDim2.new(0,16,1,-54),Size=UDim2.fromOffset(368,1),
            BackgroundColor3=Theme.edge,BackgroundTransparency=0.35,BorderSizePixel=0})
        local footer=make("Frame",shell,{Name="Footer",Position=UDim2.new(0,16,1,-42),
            Size=UDim2.fromOffset(368,30),BackgroundTransparency=1})
        local status=text(footer,"Ready",0,0,242,30,11,Theme.muted)
        local keyHint=text(footer,"Right Shift",246,0,122,30,10,Theme.muted)
        keyHint.TextXAlignment=Enum.TextXAlignment.Right
        local launcher=button(gui,"L",16,16,40,40);launcher.Name="ShowLuckHub"
        launcher.Position=UDim2.new(0,16,1,-56);launcher.Visible=false
        launcher.TextColor3=Theme.accent;launcher.TextSize=20;stroke(launcher)
        attachLuckHubLogo({{parent=mark,fallback=letter},
            {parent=launcher,fallback=launcher,position=UDim2.fromOffset(5,5),size=UDim2.new(1,-10,1,-10)}},make,connect,config.Logo)
        text(pages.Keys,"Keybinds",0,0,368,22,15,Theme.text,true)
        text(pages.Keys,"Select a key to change it.",0,26,368,14,11,Theme.muted)
        local bindHint=text(pages.Keys,"",0,0,368,16,11,Theme.muted)
        local reset=button(pages.Keys,"Reset keys",0,0,100,30);reset.Name="ResetKeys"
        local escape=text(pages.Keys,"Esc cancels",114,0,220,16,10,Theme.muted)
        local function safe(callback,...)
            if type(callback)~="function" then return true end
            local ok,err=pcall(callback,...)
            if not ok then window:SetStatus("Action failed","error");warn("LuckHub callback: "..tostring(err)) end
            return ok
        end
        local function refreshKeys()
            for index,b in ipairs(bindings) do
                b.row.Position=UDim2.fromOffset(0,50+(index-1)*52)
                b.button.Text=capture==b and "Press a key…" or keyName(b.key)
                b.button.TextColor3=capture==b and Theme.accent or Theme.text
                if b.onKeyChanged then b.onKeyChanged(b.key) end
            end
            local bottom=50+#bindings*52
            reset.Position=UDim2.fromOffset(0,bottom+12)
            escape.Position=UDim2.fromOffset(114,bottom+19)
            bindHint.Position=UDim2.fromOffset(0,bottom+52)
            pages.Keys.CanvasSize=UDim2.fromOffset(0,bottom+72)
            keyHint.Text=keyName(bindings[1].key)
        end
        local function cancelCapture() capture=nil;bindHint.Text="";refreshKeys() end
        local function validKey(key,except)
            if key==nil then return true end
            if typeof(key)~="EnumItem" or key.EnumType~=Enum.KeyCode or key==Enum.KeyCode.Unknown or key==Enum.KeyCode.Escape then
                return false,"Choose a keyboard key"
            end
            for _,b in ipairs(bindings) do if b~=except and b.key==key then return false,"Key already used" end end
            return true
        end
        local function addBinding(title,key,action,onKeyChanged)
            local valid,reason=validKey(key)
            assert(valid,reason)
            local row=make("Frame",pages.Keys,{Name=title,Size=UDim2.fromOffset(368,44),
                BackgroundColor3=Theme.card,BorderSizePixel=0})
            round(row,9);text(row,title,14,11,224,22,12,Theme.text,true)
            local b={row=row,button=button(row,"",246,6,108,32),key=key,default=key,
                action=action,onKeyChanged=onKeyChanged}
            stroke(b.button)
            b.button.Name="Keybind";bindings[#bindings+1]=b
            connect(b.button.Activated,function()
                capture=capture~=b and b or nil
                bindHint.Text=capture and "Press a key · Esc to cancel" or ""
                bindHint.TextColor3=Theme.muted;refreshKeys()
            end)
            refreshKeys();return b
        end
        function window:SetStatus(value,tone)
            if destroyed then return end
            status.Text=tostring(value);status.TextColor3=Theme[tone] or Theme.muted
        end
        function window:SetPage(name)
            if destroyed then return end
            assert(pages[name],"Unknown LuckHub page")
            activePage=name;cancelCapture()
            for n,page in pairs(pages) do page.Visible=not minimized and n==name end
            for n,b in pairs(tabs) do b.TextColor3=n==name and Theme.text or Theme.muted end
            tween(indicator,{Position=UDim2.fromOffset(name=="Main" and 3 or 184,3)})
        end
        local targetWidth,targetHeight=width,height
        local function viewport()
            local s=gui.AbsoluteSize
            if s.X>0 and s.Y>0 then return s end
            local camera=workspace.CurrentCamera
            return camera and camera.ViewportSize or Vector2.new(1280,720)
        end
        local function clamp()
            local s=viewport();local p=panel.Position
            panel.Position=UDim2.fromOffset(math.clamp(p.X.Scale*s.X+p.X.Offset,8,math.max(8,s.X-targetWidth*scale.Scale-8)),
                math.clamp(p.Y.Scale*s.Y+p.Y.Offset,8,math.max(8,s.Y-targetHeight*scale.Scale-8)))
        end
        local function fit(animate)
            local s=viewport();scale.Scale=math.min(1,math.max(0.1,(s.X-24)/width))
            targetWidth=minimized and 220 or width
            targetHeight=minimized and 58 or math.min(height,math.max(200,(s.Y-24)/scale.Scale))
            if animate then tween(panel,{Size=UDim2.fromOffset(targetWidth,targetHeight)},0.2)
            else if animations[panel] then animations[panel]:Cancel() end;panel.Size=UDim2.fromOffset(targetWidth,targetHeight) end
            clamp()
        end
        function window:SetMinimized(value)
            if destroyed then return end
            minimized=value==true
            nav.Visible=not minimized;footer.Visible=not minimized;divider.Visible=not minimized;gameTitle.Visible=not minimized
            header.Size=UDim2.fromOffset(minimized and 136 or 300,58)
            minimize.Position=UDim2.fromOffset(minimized and 140 or 312,13)
            close.Position=UDim2.fromOffset(minimized and 180 or 352,13)
            minimize.Text=minimized and "+" or "−";window:SetPage(activePage);fit(true)
        end
        function window:SetVisible(value)
            if destroyed then return end
            panel.Visible=value==true;launcher.Visible=not panel.Visible;cancelCapture()
            if panel.Visible then clamp() end
        end
        function window:GetState()
            return {visible=not destroyed and panel.Visible,minimized=minimized,page=activePage,destroyed=destroyed}
        end
        function window:AddCleanup(fn) assert(type(fn)=="function","Cleanup must be a function");cleanups[#cleanups+1]=fn end
        function window:Track(connection) connections[#connections+1]=connection;return connection end
        function window:Destroy()
            if destroyed or destroying then return end
            destroying=true
            for _,toggle in ipairs(toggles) do toggle:Set(false) end
            for i=#cleanups,1,-1 do safe(cleanups[i]) end
            destroyed=true;capture=nil
            for _,c in ipairs(connections) do c:Disconnect() end
            for _,a in pairs(animations) do a:Cancel() end
            gui:Destroy()
        end
        local mainCursor,lastToggleGroup=0,nil
        local function block(name,h,class)
            assert(not destroyed,"LuckHub window was destroyed")
            lastToggleGroup=nil
            local row=make(class or "Frame",pages.Main,{Name=name,Position=UDim2.fromOffset(0,mainCursor),
                Size=UDim2.fromOffset(368,h),BackgroundColor3=Theme.card,BorderSizePixel=0})
            if class=="TextButton" then row.Text="";row.AutoButtonColor=false;feedback(row) end
            round(row,10);mainCursor=mainCursor+h+12
            pages.Main.CanvasSize=UDim2.fromOffset(0,mainCursor-12)
            return row
        end
        function window:AddToggle(spec)
            assert(type(spec.Title)=="string","Toggle needs a title")
            local group=lastToggleGroup
            local y=0
            if group then
                y=group.Size.Y.Offset;group.Size=UDim2.fromOffset(368,y+56)
                mainCursor=mainCursor+56;pages.Main.CanvasSize=UDim2.fromOffset(0,mainCursor-12)
                make("Frame",group,{Position=UDim2.fromOffset(14,y),Size=UDim2.fromOffset(340,1),
                    BackgroundColor3=Theme.edge,BorderSizePixel=0,ZIndex=2})
            else
                group=block("Controls",56);group.ClipsDescendants=true;stroke(group)
            end
            lastToggleGroup=group
            local row=make("TextButton",group,{Name=spec.Title,Text="",Position=UDim2.fromOffset(0,y),
                Size=UDim2.fromOffset(368,56),BackgroundColor3=Theme.card,BorderSizePixel=0,AutoButtonColor=false})
            feedback(row)
            local title=text(row,spec.Title,14,9,225,20,13,Theme.text,true)
            local caption=text(row,"Off",14,31,225,14,10,Theme.muted)
            local keycap=make("Frame",row,{Position=UDim2.fromOffset(253,17),Size=UDim2.fromOffset(38,22),
                BackgroundColor3=Theme.bg,BorderSizePixel=0})
            round(keycap,5);stroke(keycap)
            local keyLabel=text(keycap,"",2,0,34,22,9,Theme.muted,true)
            keyLabel.TextXAlignment=Enum.TextXAlignment.Center
            local track=make("Frame",row,{Position=UDim2.fromOffset(306,16),Size=UDim2.fromOffset(46,24),
                BackgroundColor3=Theme.track,BorderSizePixel=0})
            round(track,12)
            local knob=make("Frame",track,{Position=UDim2.fromOffset(3,3),Size=UDim2.fromOffset(18,18),
                BackgroundColor3=Theme.text,BorderSizePixel=0})
            round(knob,9)
            local enabled,available=false,true
            local control={}
            local function paint()
                caption.Text=not available and "Unavailable" or enabled and "On" or "Off"
                caption.TextColor3=enabled and Theme.accent or Theme.muted
                title.TextColor3=available and Theme.text or Theme.muted
                tween(track,{BackgroundColor3=enabled and Theme.accent or Theme.track})
                tween(knob,{Position=UDim2.fromOffset(enabled and 25 or 3,3),BackgroundColor3=enabled and Theme.bg or Theme.text})
            end
            function control:Get() return enabled end
            function control:Set(value,silent)
                value=value==true
                if destroyed or (destroying and value) then return false end
                if value and not available then return false end
                if value==enabled then return true end
                enabled=value;paint()
                if not silent then
                    local ok=safe(spec.OnChanged,enabled)
                    if not ok and enabled then enabled=false;paint();safe(spec.OnChanged,false);return false end
                end
                return true
            end
            function control:SetEnabled(value)
                available=value==true
                if not available then self:Set(false) end
                paint()
            end
            local binding=addBinding(spec.Title,spec.Key,function() control:Set(not enabled) end,function(key)
                keycap.Visible=key~=nil;keyLabel.Text=key and key.Name or ""
            end)
            function control:SetKey(key)
                local valid,reason=validKey(key,binding)
                if not valid then return false,reason end
                binding.key=key;refreshKeys();return true
            end
            function control:GetKey() return binding.key end
            connect(row.Activated,function() control:Set(not enabled) end)
            toggles[#toggles+1]=control;paint();return control
        end
        function window:AddButton(spec)
            assert(type(spec.Title)=="string","Button needs a title")
            local row=block(spec.Title,48,"TextButton")
            local title=text(row,spec.Title,14,13,238,22,13,Theme.text,true)
            local action=text(row,spec.Text or "Run",266,9,88,30,11,Theme.accent,true)
            action.TextXAlignment=Enum.TextXAlignment.Center
            local available,busy=true,false
            local control={}
            function control:Run()
                if destroyed or not available or busy then return false end
                busy=true;action.Text="…"
                local ok=safe(spec.OnClick)
                if not destroyed then action.Text=spec.Text or "Run" end
                busy=false;return ok
            end
            function control:SetEnabled(value)
                available=value==true;title.TextColor3=available and Theme.text or Theme.muted
                action.TextColor3=available and Theme.accent or Theme.muted
            end
            connect(row.Activated,function() control:Run() end);return control
        end
        function window:AddReadout(spec)
            local row=block(spec.Title or "Status",80)
            text(row,spec.Title or "Status",14,9,244,14,10,Theme.muted)
            local value=text(row,spec.Value or "—",14,30,340,24,17,Theme.text,true)
            local caption=text(row,spec.Caption or "",14,57,340,14,10,Theme.muted)
            local badge=text(row,spec.Badge or "",276,9,78,20,9,Theme.accent,true)
            badge.TextXAlignment=Enum.TextXAlignment.Center
            return {Set=function(_,v,detail,badgeText,tone)
                if destroyed then return end
                value.Text=tostring(v);caption.Text=detail or "";badge.Text=badgeText or ""
                badge.TextColor3=Theme[tone] or Theme.accent
            end}
        end
        function window:AddMetrics(leftTitle,rightTitle)
            local row=block("Metrics",64);row.BackgroundTransparency=1
            local function metric(title,x)
                local card=make("Frame",row,{Position=UDim2.fromOffset(x,0),Size=UDim2.fromOffset(178,64),
                    BackgroundColor3=Theme.card,BorderSizePixel=0})
                round(card,10);text(card,title,12,7,154,13,10,Theme.muted)
                local value=text(card,"—",12,23,154,20,16,Theme.text,true)
                local caption=text(card,"",12,46,154,12,9,Theme.muted)
                return {Set=function(_,v,detail,tone)
                    if destroyed then return end
                    value.Text=tostring(v);caption.Text=detail or "";value.TextColor3=Theme[tone] or Theme.text
                end}
            end
            return metric(leftTitle,0),metric(rightTitle,190)
        end
        addBinding("Show / hide",config.ToggleKey or Enum.KeyCode.RightShift,function() window:SetVisible(not panel.Visible) end)
        connect(reset.Activated,function()
            for _,b in ipairs(bindings) do b.key=b.default end
            cancelCapture();window:SetStatus("Keys reset")
        end)
        connect(UIS.InputBegan,function(input,processed)
            if destroyed or UIS:GetFocusedTextBox() then return end
            local key=input.KeyCode
            if capture then
                if key==Enum.KeyCode.Escape then cancelCapture();return end
                if input.UserInputType~=Enum.UserInputType.Keyboard or key==Enum.KeyCode.Unknown then return end
                local valid,reason=validKey(key,capture)
                if not valid then bindHint.Text=reason..". Try another.";bindHint.TextColor3=Theme.error;return end
                capture.key=key;cancelCapture();window:SetStatus("Key updated");return
            end
            if processed then return end
            for _,b in ipairs(bindings) do if b.key and b.key==key then b.action();break end end
        end)
        local dragInput,dragStart,dragPosition
        connect(header.InputBegan,function(input)
            if pointer(input) then dragInput=input;dragStart=input.Position;dragPosition=panel.Position end
        end)
        connect(UIS.InputChanged,function(input)
            if dragInput and (input==dragInput or (dragInput.UserInputType==Enum.UserInputType.MouseButton1 and
                input.UserInputType==Enum.UserInputType.MouseMovement)) then
                local d=input.Position-dragStart
                panel.Position=UDim2.new(dragPosition.X.Scale,dragPosition.X.Offset+d.X,
                    dragPosition.Y.Scale,dragPosition.Y.Offset+d.Y);clamp()
            end
        end)
        connect(UIS.InputEnded,function(input) if input==dragInput then dragInput=nil end end)
        connect(UIS.WindowFocusReleased,function() dragInput=nil;cancelCapture() end)
        connect(gui:GetPropertyChangedSignal("AbsoluteSize"),function() fit(false) end)
        connect(minimize.Activated,function() window:SetMinimized(not minimized) end)
        connect(launcher.Activated,function() window:SetVisible(true) end)
        connect(close.Activated,function() window:Destroy() end)
        window.Gui=gui
        window:SetPage("Main");fit(false)
        return window
    end
    return {new=new,Theme=Theme,Version="1.0"}
end)()

return LuckHubUI
