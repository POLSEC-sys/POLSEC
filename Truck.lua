local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.TruckDriverUnload then pcall(env.TruckDriverUnload) end

local settings = {
    farm = false,
    perKm = false,
    antiAfk = false,
    lights = false,
    limit = false,
    blinkers = false,
}

local alive = true
local connections = {}
local status = "idle"

local CRUISE, FAST = 70, 105
local LANE = 15
local STOP_MARGIN = 26
local FULL = 0.98

local function setStatus(text)
    status = text
end

local function flat(v)
    return Vector3.new(v.X, 0, v.Z)
end

local function child(root, ...)
    for _, name in ipairs({ ... }) do
        root = root and root:FindFirstChild(name)
    end
    return root
end

local function load(module)
    if not module then return nil end
    local ok, result = pcall(require, module)
    return ok and type(result) == "table" and result or nil
end

local function shared(...)
    return load(child(ReplicatedStorage, "Shared", ...))
end

local function client(name)
    return load(child(player, "PlayerScripts", "Client", name))
end

local function getTruck()
    local truck = child(Workspace, "Trucks", "Truck_" .. player.Name)
    local seat = truck and truck:FindFirstChild("DriverSeat")
    if seat then return truck, seat end
    return nil
end

local function remote(name)
    return child(ReplicatedStorage, "Remotes", name)
end

local town = "Valmont"
local jobCache, jobTime = nil, 0

local function jobState()
    if jobCache and tick() - jobTime < 3 then return jobCache end
    local ok, result = pcall(function() return remote("JobGetState"):InvokeServer(town) end)
    if ok and type(result) == "table" then
        jobCache, jobTime = result, tick()
    end
    return jobCache
end

local function activeJob()
    local state = jobState()
    if not state then return nil end
    if type(state.ride) == "table" then
        state.ride.id = state.ride.id or "taxi:ride"
        return state.ride
    end
    if type(state.active) ~= "table" then return nil end
    local first, firstKey = nil, nil
    for key, job in pairs(state.active) do
        if not firstKey or tostring(key) < firstKey then first, firstKey = job, tostring(key) end
    end
    return first
end

local function townAtTruck()
    local _, seat = getTruck()
    if not seat then return nil end
    local depots = shared("Jobs", "Depots")
    if depots then
        local ok, here = pcall(depots.townAt, seat.Position)
        if ok and type(here) == "table" then here = here.id end
        if ok and type(here) == "string" then return here end
    end
    local world = shared("World", "World")
    local best, bestDistance = nil, 900
    for id, info in pairs(world and world.towns or {}) do
        if typeof(info.pos) == "Vector2" then
            local d = (Vector2.new(seat.Position.X, seat.Position.Z) - info.pos).Magnitude
            if d < bestDistance then best, bestDistance = id, d end
        end
    end
    return best
end

local function takeBestJob()
    local here = townAtTruck()
    if here and here ~= town then
        town, jobTime, jobCache = here, 0, nil
    end
    local state = jobState()
    local board = state and state.board
    local taxi = false
    if state and type(state.taxiBoard) == "table" and (type(board) ~= "table" or next(board) == nil) then
        board, taxi = state.taxiBoard, true
    end
    if type(board) ~= "table" or not (taxi or state.capKg) then
        local keys = {}
        for key in pairs(state or {}) do table.insert(keys, tostring(key)) end
        setStatus("can't read contracts, retrying " .. table.concat(keys, " "))
        return false
    end
    if activeJob() then return true end
    local list = {}
    for _, job in pairs(board) do
        local fits = taxi or (type(job) == "table" and type(job.kg) == "number" and job.kg <= state.capKg)
        if type(job) == "table" and job.id and type(job.pay) == "number" and fits then
            table.insert(list, job)
        end
    end
    local function worth(job)
        if settings.perKm and type(job.km) == "number" and job.km > 0 then return job.pay / job.km end
        return job.pay
    end
    table.sort(list, function(a, b) return worth(a) > worth(b) end)
    if #list == 0 then
        setStatus(taxi and "no rides in " .. town or "no job in " .. town .. " fits your truck")
        jobTime = 0
        return false
    end

    local loads, byPlace = {}, {}
    for _, job in ipairs(list) do
        local place = not taxi and job.to or job
        local load = byPlace[place]
        if not load then
            load = { jobs = {}, kg = 0, pay = 0, km = 0 }
            byPlace[place] = load
            table.insert(loads, load)
        end
        if taxi or load.kg + job.kg <= state.capKg then
            table.insert(load.jobs, job)
            load.kg += job.kg or 0
            load.pay += job.pay
            load.km = math.max(load.km, job.km or 0)
        end
    end
    local function value(load)
        if settings.perKm and load.km > 0 then return load.pay / load.km end
        return load.pay
    end
    table.sort(loads, function(a, b) return value(a) > value(b) end)

    local answer
    local function take(job)
        local ok, result = pcall(function() return remote("JobTake"):InvokeServer(job.id) end)
        answer = ok and result or nil
        task.wait(1)
        jobTime = 0
    end
    for i = 1, math.min(#loads, 4) do
        local picked = loads[i].jobs
        local first = 0
        for index = 1, #picked do
            take(picked[index])
            if activeJob() then
                first = index
                break
            end
        end
        if first > 0 then
            for index = first + 1, #picked do take(picked[index]) end
            local count = 0
            local state_ = jobState()
            for _ in pairs(state_ and state_.active or {}) do count += 1 end
            if taxi then
                setStatus("took a ride")
            else
                setStatus("took " .. math.max(count, 1) .. " load(s) to " .. tostring(picked[1].to))
            end
            return true
        end
    end
    jobCache = nil
    setStatus("contract not taken in " .. town .. (answer ~= nil and ": " .. tostring(answer) or ""))
    return false
end

local function dropOff(name)
    local depots = shared("Jobs", "Depots")
    if depots then
        local ok, cf = pcall(depots.zoneCFrame, name)
        if ok and typeof(cf) == "CFrame" then return cf.Position end
    end
    local world = shared("World", "World")
    local depot = world and world.depots[name]
    return depot and depot.cframe.Position or nil
end

local function spotPoint(spot, attempt)
    local side = ({ 1, 0, -1 })[attempt % 3 + 1]
    local across = typeof(spot.across) == "Vector3" and spot.across or Vector3.zero
    return spot.position + across * ((spot.lane or 0) * side)
end

local function isRide(job)
    return type(job.pickup) == "table" and type(job.destination) == "table"
end

local rideKey, rideAttempt, rideWait = nil, 0, nil
local passenger = nil

local function findPassenger(near)
    local root = Workspace:FindFirstChild("TaxiPassenger")
    if not root then return nil end
    local best, bestDistance = nil, 250
    local function consider(object)
        if object:IsA("Model") or object:IsA("BasePart") then
            local position = object:GetPivot().Position
            local distance = flat(position - near).Magnitude
            if distance < bestDistance then best, bestDistance = position, distance end
        end
    end
    consider(root)
    for _, item in ipairs(root:GetChildren()) do consider(item) end
    return best
end

local function jobGoal(job, seat)
    passenger = nil
    if not isRide(job) then
        return job.to and dropOff(job.to) or nil
    end
    local picking = job.phase == "pickup"
    local spot = picking and job.pickup or job.destination
    if typeof(spot.position) ~= "Vector3" then return nil end
    if picking then
        passenger = findPassenger(spot.position)
        if passenger then return passenger end
    end
    local key = tostring(job.id) .. tostring(job.phase)
    if key ~= rideKey then rideKey, rideAttempt, rideWait = key, 0, nil end
    local goal = spotPoint(spot, rideAttempt)
    if flat(goal - seat.Position).Magnitude < 10 and seat.AssemblyLinearVelocity.Magnitude < 2 then
        rideWait = rideWait or tick()
        if tick() - rideWait > 8 then
            rideAttempt, rideWait = rideAttempt + 1, nil
            goal = spotPoint(spot, rideAttempt)
        end
    else
        rideWait = nil
    end
    return goal
end

local function isShown(gui)
    while gui and gui ~= game do
        if gui:IsA("GuiObject") and not gui.Visible then return false end
        if gui:IsA("ScreenGui") and not gui.Enabled then return false end
        gui = gui.Parent
    end
    return true
end

local function press(button)
    if not firesignal then return end
    if getconnections and #getconnections(button.Activated) > 0 then
        firesignal(button.Activated)
    else
        firesignal(button.MouseButton1Click)
    end
end

local function closeButtons()
    local found = {}
    for _, d in ipairs(player.PlayerGui:GetDescendants()) do
        if d:IsA("GuiButton") and string.lower(d.Name) == "close" and isShown(d) then
            found[d] = true
        end
    end
    return found
end

local function contractsButton()
    for _, d in ipairs(player.PlayerGui:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.upper(d.Text) == "CONTRACTS" and isShown(d) then
            local node = d
            while node and not node:IsA("GuiButton") do node = node.Parent end
            return node or d.Parent:FindFirstChildWhichIsA("GuiButton", true)
        end
    end
    return nil
end

local function refreshGameArrows()
    local button = contractsButton()
    if not button or not firesignal then
        setStatus("open and close CONTRACTS once for the arrows")
        return
    end
    local before = closeButtons()
    press(button)
    task.wait(1)
    for close in pairs(closeButtons()) do
        if not before[close] then
            press(close)
            break
        end
    end
    task.wait(1)
end

local function asPoints(value)
    if type(value) ~= "table" then return nil end
    local list = type(value.pts) == "table" and value.pts or value
    local points = {}
    for i = 1, math.min(#list, 4000) do
        local p = list[i]
        if typeof(p) == "CFrame" then p = p.Position end
        if typeof(p) ~= "Vector3" then return nil end
        points[i] = p
    end
    return #points >= 2 and points or nil
end

local function gameRoute(position)
    local guide = client("RouteGuide")
    if not guide then return nil end
    for _, name in ipairs({ "mapRoute", "remaining", "waypoint" }) do
        local ok, result = pcall(guide[name])
        local points = ok and asPoints(result)
        if points then
            local first, best = 1, math.huge
            for i, p in ipairs(points) do
                local d = flat(p - position).Magnitude
                if d < best then first, best = i, d end
            end
            if best < 300 then
                return table.move(points, first, #points, 1, {})
            end
        end
    end
    return nil
end

local CELL, SNAP, STEP = 48, 12, 30
local network, lastSearch

local function toPoint(value)
    if typeof(value) == "Vector3" then return value, true end
    if typeof(value) == "Vector2" then return Vector3.new(value.X, 0, value.Y), false end
    if type(value) == "table" then return toPoint(value.pos or value.position) end
    return nil
end

local function sameLevel(a, b, slack)
    if not (a.hasY and b.hasY) then return true end
    return math.abs(a.pos.Y - b.pos.Y) < slack
end

local function connect(a, b, lane)
    if a ~= b then
        a.edges[b] = lane
        b.edges[a] = lane
    end
end

local function cellsAround(grid, position, reach, fn)
    local cx, cz = math.floor(position.X / CELL), math.floor(position.Z / CELL)
    for x = cx - reach, cx + reach do
        for z = cz - reach, cz + reach do
            for _, v in ipairs(grid[x .. ":" .. z] or {}) do fn(v) end
        end
    end
end

local function joinPieces(verts, grid, ends)
    local parent, count = {}, 0
    for _, v in ipairs(verts) do
        if not v.piece then
            count += 1
            parent[count], v.piece = count, count
            local stack = { v }
            while #stack > 0 do
                local u = table.remove(stack)
                for other in pairs(u.edges) do
                    if not other.piece then
                        other.piece = count
                        table.insert(stack, other)
                    end
                end
            end
        end
    end
    local function root(i)
        while parent[i] ~= i do
            parent[i] = parent[parent[i]]
            i = parent[i]
        end
        return i
    end
    local gaps = {}
    for _, e in ipairs(ends) do
        cellsAround(grid, e.pos, 6, function(v)
            local d = flat(v.pos - e.pos).Magnitude
            if v.piece ~= e.piece and d < 250 and sameLevel(e, v, 15 + d * 0.1) then
                table.insert(gaps, { d, e, v })
            end
        end)
    end
    table.sort(gaps, function(a, b) return a[1] < b[1] end)
    for _, gap in ipairs(gaps) do
        local a, b = root(gap[2].piece), root(gap[3].piece)
        if a ~= b then
            parent[a] = b
            connect(gap[2], gap[3], 0)
        end
    end
end

local function liveGraph()
    if type(getgc) ~= "function" or tick() - (lastSearch or 0) < 30 then return nil end
    lastSearch = tick()
    local found
    pcall(function()
        for _, item in ipairs(getgc(true)) do
            if type(item) == "table" then
                local roads = rawget(item, "roads")
                if type(roads) == "table" then
                    local _, road = next(roads)
                    if type(road) == "table" and type(rawget(road, "points")) == "table" then
                        found = item
                        return
                    end
                end
            end
        end
    end)
    return found
end

local function buildNetwork()
    if network then return network end
    local world = shared("World", "World")
    local map = shared("World", "MapData")
    if not world then return nil end
    local ok, graph = pcall(world.navigationGraph)
    if not ok or type(graph) ~= "table" or not graph.roads or not next(graph.roads) then graph = liveGraph() end
    if not graph then return nil end

    local verts, grid, ends = {}, {}, {}
    local function vertex(position, hasY)
        local probe, found = { pos = position, hasY = hasY }, nil
        cellsAround(grid, position, 1, function(v)
            if not found and flat(v.pos - position).Magnitude < SNAP and sameLevel(probe, v, 15) then found = v end
        end)
        if found then return found end
        local v = { pos = position, hasY = hasY, edges = {} }
        table.insert(verts, v)
        local key = math.floor(position.X / CELL) .. ":" .. math.floor(position.Z / CELL)
        grid[key] = grid[key] or {}
        table.insert(grid[key], v)
        return v
    end

    local types = graph.roadTypes or (map and map.roadTypes) or {}
    for _, road in pairs(graph.roads) do
        if not road.secret and road.points and #road.points >= 2 then
            local lane = types[road.type] and types[road.type].laneCenter or 0
            local previous, previousPos
            for _, raw in ipairs(road.points) do
                local position, hasY = toPoint(raw)
                if position then
                    if not previous then
                        previous = vertex(position, hasY)
                        table.insert(ends, previous)
                    else
                        local n = math.max(1, math.ceil((position - previousPos).Magnitude / STEP))
                        for k = 1, n do
                            local v = vertex(previousPos:Lerp(position, k / n), hasY)
                            connect(previous, v, lane)
                            previous = v
                        end
                    end
                    previousPos = position
                end
            end
            if previous then table.insert(ends, previous) end
        end
    end

    for _, e in ipairs(ends) do
        cellsAround(grid, e.pos, 1, function(v)
            if flat(v.pos - e.pos).Magnitude < 45 and sameLevel(e, v, 15) then connect(e, v, 0) end
        end)
    end
    if #verts == 0 then return nil end
    joinPieces(verts, grid, ends)
    network = verts
    return network
end

local function nearestVertex(position)
    local best, bestDistance = nil, math.huge
    for _, v in ipairs(network) do
        local d = flat(v.pos - position).Magnitude
        if d < bestDistance then best, bestDistance = v, d end
    end
    return best
end

local function shortestPath(start, goal)
    local distance, previous, heap = { [start] = 0 }, {}, { { 0, start } }
    local function push(d, v)
        table.insert(heap, { d, v })
        local i = #heap
        while i > 1 and heap[i // 2][1] > heap[i][1] do
            heap[i], heap[i // 2] = heap[i // 2], heap[i]
            i //= 2
        end
    end
    local function pop()
        local top, last = heap[1], table.remove(heap)
        if #heap > 0 then
            heap[1] = last
            local i = 1
            while i * 2 <= #heap do
                local c = i * 2
                if c < #heap and heap[c + 1][1] < heap[c][1] then c += 1 end
                if heap[i][1] <= heap[c][1] then break end
                heap[i], heap[c] = heap[c], heap[i]
                i = c
            end
        end
        return top
    end
    while #heap > 0 do
        local d, v = table.unpack(pop())
        if v == goal then break end
        if d <= distance[v] then
            for other in pairs(v.edges) do
                local nd = d + (other.pos - v.pos).Magnitude
                if not distance[other] or nd < distance[other] then
                    distance[other], previous[other] = nd, v
                    push(nd, other)
                end
            end
        end
    end
    if not distance[goal] then return nil end
    local path, v = {}, goal
    while v do
        table.insert(path, 1, v)
        v = previous[v]
    end
    return path
end

local function ownRoute(position, destination)
    if not buildNetwork() then return nil end
    local start, goal = nearestVertex(position), nearestVertex(destination)
    if not start or not goal then return nil end
    local path = shortestPath(start, goal)
    if not path then return nil end

    local line, lane = {}, 0
    for i, v in ipairs(path) do
        local after = path[i + 1]
        local edge = after and v.edges[after] or 0
        if edge > 0 then lane = edge end
        line[i] = { p = v.pos, lane = lane, hasY = v.hasY }
    end
    local i = 2
    while i < #line do
        local a, b = flat(line[i].p - line[i - 1].p), flat(line[i + 1].p - line[i].p)
        if a.Magnitude < 0.001 or b.Magnitude < 0.001 or (a.Unit:Dot(b.Unit) < -0.2 and math.min(a.Magnitude, b.Magnitude) < 45) then
            table.remove(line, i)
            i = math.max(2, i - 1)
        else
            i += 1
        end
    end

    local points = {}
    for k, node in ipairs(line) do
        local direction = flat(line[math.min(k + 1, #line)].p - line[math.max(k - 1, 1)].p)
        local p = node.p
        if direction.Magnitude > 0.001 then
            p += direction.Unit:Cross(Vector3.yAxis) * node.lane
        end
        if not node.hasY then p = Vector3.new(p.X, position.Y, p.Z) end
        table.insert(points, p)
    end
    table.insert(points, destination)
    return points
end

local input, originalRead, wrapper
local override, overrideTime = nil, 0
local pc = { reads = 0, seen = 0, time = 0, active = false, held = {}, searched = 0 }

local function hookInput()
    if wrapper then return true end
    input = client("DriveInput")
    if not input or type(input.read) ~= "function" then return false end
    originalRead = input.read
    wrapper = function(...)
        local state = originalRead(...)
        pc.reads += 1
        if not override or tick() - overrideTime > 0.5 or type(state) ~= "table" then return state end
        local copy = table.clone(state)
        copy.throttle = override.throttle
        if copy.brake == nil and override.brake > 0 then copy.throttle = -override.brake end
        copy.steer = override.steer
        if type(copy.brake) == "boolean" then
            copy.brake = override.brake > 0
        elseif copy.brake ~= nil then
            copy.brake = override.brake
        end
        if type(copy.handbrake) == "boolean" then
            copy.handbrake = override.handbrake
        elseif copy.handbrake ~= nil then
            copy.handbrake = override.handbrake and 1 or 0
        end
        return copy
    end
    input.read = wrapper
    return true
end

local CODE = { W = 0x57, A = 0x41, S = 0x53, D = 0x44, Space = 0x20 }
local function sendKey(name, down)
    local sent = pcall(function()
        game:GetService("VirtualInputManager"):SendKeyEvent(down, Enum.KeyCode[name], false, game)
    end)
    pc.sender = "virtual"
    if not sent then
        local fn = down and keypress or keyrelease
        pc.sender = fn and pcall(fn, CODE[name]) and "keypress" or "none"
    end
end

local function hold(name, down)
    if (pc.held[name] or false) == down then return end
    pc.held[name] = down
    sendKey(name, down)
end

local function releaseKeys()
    for name in pairs(CODE) do hold(name, false) end
end

local function driveKeys()
    local keyboard = game:GetService("UserInputService")
    local now = tick()
    if pc.reads ~= pc.seen then
        pc.seen, pc.time = pc.reads, now
    end
    local active = override and now - overrideTime < 0.5
    pc.active = active and keyboard.KeyboardEnabled and (not wrapper or now - pc.time > 1.5) or false
    if not pc.active or keyboard:GetFocusedTextBox() then
        releaseKeys()
        return
    end
    local truck, seat = getTruck()
    if not truck then
        releaseKeys()
        return
    end
    local speed = seat.AssemblyLinearVelocity:Dot(flat(seat.CFrame.LookVector).Unit)
    local phase = (now * 6) % 1
    local steer = math.abs(override.steer) > 0.08 and math.abs(override.steer) > phase
    hold("A", steer and override.steer < 0)
    hold("D", steer and override.steer > 0)
    hold("W", override.throttle > 0.05 and override.throttle > phase)
    hold("S", override.brake > 0.05 and (speed > 1 or override.brake > 0.4) and not override.handbrake)
    hold("Space", override.handbrake and math.abs(speed) > 0.5)
end

local blinkerTime = 0
local blinkerProblem

local function signalButton(side)
    local speed = child(player, "PlayerGui", "DriveHUD", "Dash", "Speed")
    if not speed then return nil end
    local middle = speed.AbsolutePosition + speed.AbsoluteSize / 2
    local best, bestDistance = nil, math.huge
    for _, d in ipairs(player.PlayerGui:GetDescendants()) do
        if d:IsA("GuiButton") and d.AbsoluteSize.X > 10 and d.AbsoluteSize.X < 120 and isShown(d) then
            local center = d.AbsolutePosition + d.AbsoluteSize / 2
            local dx = center.X - middle.X
            local correctSide = (side == "left" and dx < 0) or (side == "right" and dx > 0)
            if correctSide and math.abs(center.Y - middle.Y) < 30 and math.abs(dx) < bestDistance then
                best, bestDistance = d, math.abs(dx)
            end
        end
    end
    return best
end

local function touchButton(button)
    local point = button.AbsolutePosition + button.AbsoluteSize / 2
    local screen = button:FindFirstAncestorOfClass("ScreenGui")
    if screen and not screen.IgnoreGuiInset then
        point += game:GetService("GuiService"):GetGuiInset()
    end
    return pcall(function()
        local virtual = game:GetService("VirtualInputManager")
        virtual:SendTouchEvent(7, 0, point.X, point.Y)
        task.wait(0.08)
        virtual:SendTouchEvent(7, 2, point.X, point.Y)
    end)
end

local lampCalls, lampHooked, lampMethod = 0, false, nil
local serverCalls, serverCode, serverHooked = 0, 0, false
local ownFire = false
local buttonsDead = false
local blinkerLog = {}
local CODES = { left = -1, right = 1, off = 0 }

local function note(text)
    if #blinkerLog < 60 then table.insert(blinkerLog, "blinker " .. text) end
end

local function watchLamps(controls)
    if lampHooked or type(controls.setSignalLit) ~= "function" then return end
    local original = controls.setSignalLit
    local replacement = function(...)
        lampCalls += 1
        return original(...)
    end
    lampHooked = pcall(function() controls.setSignalLit = replacement end)
    if lampHooked then
        table.insert(connections, { Disconnect = function()
            if controls.setSignalLit == replacement then controls.setSignalLit = original end
        end })
    end
end

local function bindings(controls, name)
    local list = {}
    local ok, action = pcall(controls.getAction, name)
    if ok and action then
        for _, item in ipairs(action:GetChildren()) do
            if item.ClassName == "InputBinding" then table.insert(list, item) end
        end
    end
    return list
end

local function arrow(controls, name, side)
    local touch = player.PlayerGui:FindFirstChild("DriveTouch")
    local known = touch and touch:FindFirstChild(side == "left" and "TouchsignalLeft" or "TouchsignalRight", true)
    if known then return known end
    for _, binding in ipairs(bindings(controls, name)) do
        if binding.UIButton then return binding.UIButton end
    end
    return signalButton(side)
end

local function keyFor(controls, name)
    for _, binding in ipairs(bindings(controls, name)) do
        if binding.KeyCode and binding.KeyCode ~= Enum.KeyCode.Unknown then return binding.KeyCode end
    end
    local ok, key = pcall(controls.getKey, name, "keyboard")
    if not ok or not key then return nil end
    if type(key) == "string" then return Enum.KeyCode[key] end
    return key
end

local signalWays = {
    { "wired", function(controls, name, side)
        local button = arrow(controls, name, side)
        local fake = { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin, Position = Vector3.zero }
        local fired = 0
        for _, event in ipairs({ "InputBegan", "MouseButton1Down", "TouchTap", "Activated" }) do
            local ok, list = pcall(getconnections, button[event])
            for _, connection in ipairs(ok and list or {}) do
                fired += 1
                if connection.Function then task.spawn(connection.Function, fake) end
            end
            if fired > 0 then break end
        end
        assert(fired > 0, "nothing connected")
    end },
    { "click", function(controls, name, side)
        local button = arrow(controls, name, side)
        for _, event in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }) do
            local calls = serverCalls
            firesignal(button[event])
            task.wait(0.15)
            if serverCalls > calls then return end
        end
    end },
    { "touch", function(controls, name, side)
        assert(touchButton(arrow(controls, name, side)))
    end },
    { "tap", function(controls, name)
        controls.tap(name)
    end },
    { "action", function(controls, name)
        local action = controls.getAction(name)
        action:Fire(true)
        task.wait(0.1)
        action:Fire(false)
    end },
    { "key", function(controls, name)
        local key = keyFor(controls, name)
        assert(key, "no key")
        local virtual = game:GetService("VirtualInputManager")
        virtual:SendKeyEvent(true, key, false, game)
        task.wait(0.1)
        virtual:SendKeyEvent(false, key, false, game)
    end },
}

local function press(controls, side)
    local name = side == "left" and "signalLeft" or "signalRight"
    local found, button = pcall(arrow, controls, name, side)
    note(string.format("arrow=%s bindings=%d serverHook=%s", found and button and button:GetFullName() or "none", #bindings(controls, name), tostring(serverHooked)))
    local order = lampMethod and { lampMethod } or { 1, 2, 3, 4, 5, 6 }
    for _, index in ipairs(order) do
        local way = signalWays[index]
        local lamps, calls = lampCalls, serverCalls
        local ran, problem = pcall(way[2], controls, name, side)
        task.wait(0.4)
        local worked = serverCalls > calls or (ran and not serverHooked and way[1] == "tap")
        note(string.format("%s %s ran=%s server=%d lamp=%d %s", way[1], side, tostring(ran), serverCalls - calls, lampCalls - lamps, ran and "" or tostring(problem)))
        if worked then
            lampMethod = index
            return true
        end
    end
    lampMethod = nil
    return false
end

local wanted, shown, signalBusy = "off", "off", false

local function applySignal()
    if signalBusy then return end
    signalBusy = true
    task.spawn(function()
        while shown ~= wanted do
            local goal = wanted
            local controls = client("DriveInput")
            local done = false
            if controls and not buttonsDead then
                watchLamps(controls)
                local ok, result = pcall(press, controls, goal == "off" and shown or goal)
                done = ok and result
                if done and serverHooked and serverCode ~= CODES[goal] then
                    pcall(press, controls, goal == "off" and shown or goal)
                end
                if not done then buttonsDead = true end
            end
            if done then
                blinkerProblem = nil
            else
                blinkerProblem = "arrow not pressable, tap Copy scan"
                ownFire = true
                pcall(function() remote("TruckLights"):FireServer("signal", CODES[goal]) end)
                ownFire = false
            end
            shown = goal
        end
        signalBusy = false
    end)
end

local function setBlinker(side)
    if side == wanted or tick() - blinkerTime < 0.6 then return end
    blinkerTime = tick()
    note("want " .. side)
    wanted = side
    applySignal()
end

local lensList = {}
local heads, headsTime = {}, 0
local lightLog, lightLogTime = {}, 0

local function logLights(position, forward, right)
    if tick() - lightLogTime < 1 then return end
    lightLogTime = tick()
    for _, head in ipairs(heads) do
        local lens = head.lens
        local offset = lens.Parent and lens.Position - position
        if offset and flat(offset).Magnitude < 100 and offset:Dot(forward) > -10 then
            table.insert(lightLog, string.format("light %s aspect=%s %s ahead=%.0f side=%.0f face=%.2f", lens.Parent.Name, tostring(lens:GetAttribute("Aspect")), lens.Material == Enum.Material.Neon and "on" or "off", offset:Dot(forward), offset:Dot(right), head.face:Dot(forward)))
            if #lightLog > 150 then table.remove(lightLog, 1) end
        end
    end
end
local COLORS = { "red", "yellow", "green" }

local faces = setmetatable({}, { __mode = "k" })

local function findFace(lens)
    local node = lens.Parent
    for _ = 1, 2 do
        if not node or node == Workspace or node.Name == "Signals" then break end
        for _, plate in ipairs(node:GetDescendants()) do
            if plate.Name == "Backplate" and plate:IsA("BasePart") then
                local offset = flat(lens.Position - plate.Position)
                if offset.Magnitude > 0.1 and offset.Magnitude < 3 then return offset.Unit end
            end
        end
        node = node.Parent
    end
    return nil
end

local function scanLights()
    heads = {}
    local _, seat = getTruck()
    for _, lens in ipairs(lensList) do
        if not seat or (lens.Position - seat.Position).Magnitude < 900 then
            local face = faces[lens]
            if not face then
                face = findFace(lens)
                faces[lens] = face
            end
            if face then table.insert(heads, { lens = lens, face = face }) end
        end
    end
end

local function lightAhead(position, forward, right)
    if tick() - headsTime > 1 then
        headsTime = tick()
        scanLights()
    end
    local lit, nearest = {}, math.huge
    for _, head in ipairs(heads) do
        local lens = head.lens
        if lens.Parent and lens.Material == Enum.Material.Neon and head.face:Dot(forward) < -0.65 then
            local offset = lens.Position - position
            local along, side = offset:Dot(forward), math.abs(offset:Dot(right))
            if along > 4 and along < 700 and side < 75 then
                table.insert(lit, { along = along, color = COLORS[lens:GetAttribute("Aspect")], lens = lens })
                nearest = math.min(nearest, along)
            end
        end
    end
    local color
    for _, light in ipairs(lit) do
        if light.along < nearest + 6 then
            if light.color == "red" then return "red", nearest, light.lens end
            if light.color == "yellow" or not color then color = light.color end
        end
    end
    return color, nearest
end

local speedRatio
local function speedLimit(speed)
    if not speedRatio and speed > 15 then
        local controller = client("TruckController")
        local ok, sim = pcall(function() return controller.getSim() end)
        if ok and sim and sim.speedKmh then
            local ratio = math.abs(sim.speedKmh) / speed
            if ratio > 0.2 and ratio < 5 then speedRatio = ratio end
        end
    end
    local sign = child(player, "PlayerGui", "FuelHUD", "RoadRow", "SpeedLimit")
    if not speedRatio or not sign then return nil end
    for _, label in ipairs(sign:GetDescendants()) do
        if label:IsA("TextLabel") and isShown(label) then
            local number = tonumber(label.Text)
            if number and number > 0 then return number / speedRatio end
        end
    end
    return nil
end

local drive = {
    goal = nil,
    route = nil,
    index = 1,
    planned = 0,
    steer = 0,
    throttle = 0,
    hold = false,
    stuck = nil,
    reverseUntil = 0,
    lane = 0,
    shift = 0,
    laneTime = 0,
}

local function stopDriving()
    drive.goal, drive.route = nil, nil
    drive.steer, drive.throttle = 0, 0
    drive.hold = false
    override = nil
    releaseKeys()
    blinkerTime = 0
    setBlinker("off")
    drive.shift, drive.lane = 0, 0
    drive.escape, drive.stuck, drive.red = nil, nil, nil
    drive.turnAround, drive.anchor, drive.lastSpeed = nil, nil, nil
end

local function plan(position)
    if drive.route and tick() - drive.planned < 5 then return end
    drive.planned = tick()
    local route = gameRoute(position)
    if not route or (route[#route] - drive.goal).Magnitude > 60 then
        route = ownRoute(position, drive.goal)
    end
    drive.route, drive.index = route, 1
end

local function pointAhead(position, distance)
    local travelled, last = 0, position
    for i = drive.index, #drive.route do
        travelled += flat(drive.route[i] - last).Magnitude
        last = drive.route[i]
        if travelled >= distance then return last end
    end
    return drive.route[#drive.route]
end

local function curveLimit(position)
    local marks, travelled, last = {}, 0, position
    for i = drive.index, #drive.route do
        travelled += flat(drive.route[i] - last).Magnitude
        last = drive.route[i]
        if #marks == 0 or travelled - marks[#marks].d >= 25 then
            table.insert(marks, { d = travelled, p = last })
        end
        if travelled > 300 then break end
    end
    local limit = math.huge
    for i = 2, #marks - 1 do
        local a, b = flat(marks[i].p - marks[i - 1].p), flat(marks[i + 1].p - marks[i].p)
        if a.Magnitude > 1 and b.Magnitude > 1 then
            local angle = math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1))
            if angle > 0.05 then
                local radius = (a.Magnitude + b.Magnitude) / 2 / angle
                limit = math.min(limit, math.sqrt(math.max(18 * radius, 196) + 40 * marks[i].d))
            end
        end
    end
    return limit
end

local function upcomingTurn(position)
    local behind, ahead = drive.route[drive.index - 1], drive.route[drive.index]
    if behind and ahead then
        local segment = flat(ahead - behind)
        if segment.Magnitude > 0.1 then
            position = behind:Lerp(ahead, math.clamp(flat(position - behind):Dot(segment) / segment:Dot(segment), 0, 1))
        end
    end
    local samples = { { p = position, d = 0 } }
    local travelled, last, mark = 0, position, 0
    for i = drive.index, #drive.route do
        local nextPoint = drive.route[i]
        local length = flat(nextPoint - last).Magnitude
        if length > 0.1 then
            while travelled + length >= mark + 15 and mark < 360 do
                mark += 15
                table.insert(samples, { p = last:Lerp(nextPoint, (mark - travelled) / length), d = mark })
            end
            travelled += length
            last = nextPoint
        end
        if mark >= 360 then break end
    end
    for i = 1, #samples - 2 do
        local a = flat(samples[i + 1].p - samples[i].p)
        for k = i + 1, math.min(i + 7, #samples - 1) do
            local b = flat(samples[k + 1].p - samples[k].p)
            if a.Magnitude > 1 and b.Magnitude > 1 and a.Unit:Dot(b.Unit) < 0.6 then
                local side = a.Unit:Cross(b.Unit).Y < 0 and "right" or "left"
                local corner = samples[math.floor((i + k + 1) / 2)]
                if corner.d < 320 then return side, corner.d, corner.p end
                return "off"
            end
        end
    end
    return "off"
end

local vehicleCache = setmetatable({}, { __mode = "k" })

local function vehicleLike(part)
    local node = part
    while node and node ~= Workspace do
        local known = vehicleCache[node]
        if known then return true end
        local name = string.lower(node.Name)
        if name:find("traffic") and not name:find("light") or name:find("wreck") or name:find("vehicle") or name:find("trucks") or node:FindFirstChild("WreckBody") then
            vehicleCache[node] = true
            return true
        end
        if node:IsA("Model") and (node:FindFirstChild("Wheels") or node:FindFirstChild("Wheel")) then
            vehicleCache[node] = true
            return true
        end
        node = node.Parent
    end
    return false
end

local driveLog = {}
local function logDrive(text)
    table.insert(driveLog, os.date("%X") .. " " .. text)
    if #driveLog > 60 then table.remove(driveLog, 1) end
end

local function solidAhead(truck, origin, direction, length)
    local ignore = { truck, player.Character, Workspace.CurrentCamera }
    for _, name in ipairs({ "TaxiPassenger", "LocalTruckVisuals", "RouteGuide" }) do
        local folder = Workspace:FindFirstChild(name)
        if folder then table.insert(ignore, folder) end
    end
    for _ = 1, 4 do
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = ignore
        params.IgnoreWater = true
        local hit = Workspace:Raycast(origin, direction * length, params)
        if not hit then return nil end
        local part = hit.Instance
        if not part or part.CanCollide ~= false or vehicleLike(part) then
            if hit.Normal.Y < 0.7 then return hit end
            return nil
        end
        table.insert(ignore, part)
    end
    return nil
end

local path = {}

local function buildPath(position, forward)
    path = {}
    local route, index = drive.route, drive.index
    if not route or not route[index] then return end
    local behind, ahead = route[index - 1], route[index]
    local start = position
    if behind then
        local segment = flat(ahead - behind)
        if segment.Magnitude > 0.1 then
            start = behind:Lerp(ahead, math.clamp(flat(position - behind):Dot(segment) / segment:Dot(segment), 0, 1))
        end
    end
    if flat(start - position).Magnitude > 12 then return end
    local last, travelled = flat(start), 0
    for i = index, #route do
        local point = flat(route[i])
        local length = (point - last).Magnitude
        if length > 0.5 then
            table.insert(path, { from = last, way = (point - last).Unit, length = length, at = travelled })
            travelled += length
            last = point
        end
        if travelled > 750 then break end
    end
    if path[1] and path[1].way:Dot(forward) < 0.3 then path = {} end
end

local function relative(point, position, forward, right)
    local rel = point - position
    if #path == 0 or forward:Dot(path[1].way) < 0.3 then
        return rel:Dot(forward), rel:Dot(right)
    end
    local spot = flat(point)
    local best, along, side = math.huge, 0, 0
    for i, segment in ipairs(path) do
        local t = (spot - segment.from):Dot(segment.way)
        if i > 1 then t = math.max(t, 0) end
        if i < #path then t = math.min(t, segment.length) end
        local off = spot - (segment.from + segment.way * t)
        if off.Magnitude < best then
            best = off.Magnitude
            along, side = segment.at + t, off:Dot(segment.way:Cross(Vector3.yAxis))
        end
    end
    return along, side
end

local function obstacleAhead(truck, position, forward, speed)
    local length = math.min(40 + speed * 0.6, 90)
    local right = forward:Cross(Vector3.yAxis)
    local nearest
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { truck, player.Character }
    local floor = Workspace:Raycast(position, Vector3.new(0, -30, 0), params)
    local road = floor and floor.Position.Y or position.Y - 2
    for _, across in ipairs({ -4.5, 0, 4.5 }) do
        for _, height in ipairs({ road + 2 - position.Y, road + 4.5 - position.Y, 2.5 }) do
            local origin = position + right * across + Vector3.new(0, height, 0)
            local hit = solidAhead(truck, origin, forward, across == 0 and length or math.min(length, 120))
            local side = 0
            if hit then
                local _, lateral = relative(hit.Position, position, forward, right)
                side = lateral - (drive.shift or 0)
            end
            if hit and math.abs(side) < 7.5 then
                local d = (hit.Position - origin).Magnitude
                if not nearest or d < nearest then nearest = d end
            end
        end
    end
    return nearest
end

local traffic = {}
local carList, carListTime = {}, 0

local function anchorOf(object)
    if object:IsA("BasePart") then return object end
    for _, name in ipairs({ "Body", "WreckBody" }) do
        local part = object:FindFirstChild(name)
        if part and part:IsA("BasePart") then return part end
    end
    return object.PrimaryPart or object:FindFirstChildWhichIsA("BasePart", true)
end

local function whereIs(object)
    local part = anchorOf(object)
    return part and part.Position or object:GetPivot().Position
end
local seenAt = setmetatable({}, { __mode = "k" })
local movers = setmetatable({}, { __mode = "k" })
local moverHomes = setmetatable({}, { __mode = "k" })
local ghosts = setmetatable({}, { __mode = "k" })

local function findCars()
    local list, added = {}, {}
    local found = {}
    local mine = getTruck()
    local function add(object, hidden)
        if not added[object] and not (mine and object:IsDescendantOf(mine)) then
            added[object] = true
            table.insert(list, { object = object, hidden = hidden })
        end
    end
    local others = Workspace:FindFirstChild("Trucks")
    for _, item in ipairs(others and others:GetChildren() or {}) do
        if item ~= mine and item:IsA("Model") then add(item, false) end
    end
    local _, seat = getTruck()
    local passengers = Workspace:FindFirstChild("TaxiPassenger")
    local function counted(object)
        local node = object.Parent
        while node and node ~= Workspace do
            if movers[node] or node == mine or node == passengers then return true end
            node = node.Parent
        end
        return false
    end
    local skipped = {}
    for _, name in ipairs({ "LocalTruckVisuals", "RouteGuide", "ClientForest" }) do
        local folder = Workspace:FindFirstChild(name)
        if folder then table.insert(skipped, folder) end
    end
    local function ours(object)
        for _, folder in ipairs(skipped) do
            if object == folder or object:IsDescendantOf(folder) then return true end
        end
        return seat ~= nil and flat(whereIs(object) - seat.Position).Magnitude < 12
    end
    local function collect(folder, depth)
        for _, item in ipairs(folder:GetChildren()) do
            if item:IsA("BasePart") or (item:IsA("Model") and item:FindFirstChildWhichIsA("BasePart", true)) then
                if not item:FindFirstChild("WreckBody", true) then add(item, false) end
            elseif depth < 3 then
                collect(item, depth + 1)
            end
        end
    end
    for _, name in ipairs({ "TrafficCars", "TrafficWrecks" }) do
        local folder = Workspace:FindFirstChild(name)
        if folder then collect(folder, 1) end
    end
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d.Name == "Lens" and d:IsA("BasePart") and d:GetAttribute("Aspect") then
            table.insert(found, d)
        end
    end
    lensList = found
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("Model") and d ~= mine and d ~= passengers and seat then
            local position = whereIs(d)
            if (position - seat.Position).Magnitude < 700 and not d:FindFirstChildWhichIsA("Humanoid") then
                local before = seenAt[d]
                seenAt[d] = position
                if before and (position - before).Magnitude > 3 and not counted(d) then
                    movers[d] = true
                    if d.Parent ~= Workspace then moverHomes[d.Parent] = true end
                end
                if (movers[d] or moverHomes[d.Parent]) and not counted(d) and not ours(d) then
                    vehicleCache[d] = true
                    add(d, false)
                end
            end
        end
        if d.Name == "WreckBody" and d:IsA("BasePart") then
            if not (d.Parent and movers[d.Parent]) then add(d, false) end
        end
    end
    if getnilinstances then
        for _, d in ipairs(getnilinstances()) do
            if d.ClassName == "Part" and d.Name == "WreckBody" then add(d, true) end
        end
    end
    return list
end

local function trackTraffic()
    local now = tick()
    if now - carListTime > 1.2 then
        carListTime = now
        carList = findCars()
    end
    local _, seat = getTruck()
    if not seat then return end
    local seen = {}
    for _, car in ipairs(carList) do
        pcall(function()
        local object = car.object
            local position = whereIs(object)
            local visuals = Workspace:FindFirstChild("LocalTruckVisuals")
            local mineToo = visuals and object:IsDescendantOf(visuals) or flat(position - seat.Position).Magnitude < 5
            if not ghosts[object] and not mineToo and position.Magnitude > 1 and (position - seat.Position).Magnitude < 700 then
                local old = traffic[object]
                local velocity = old and old.velocity or Vector3.zero
                if old and now > old.time then
                    local moved = (position - old.position) / (now - old.time)
                    velocity = moved.Magnitude < 300 and velocity:Lerp(moved, 0.5) or Vector3.zero
                end
                local still = velocity.Magnitude < 3 and (old and old.still or now) or nil
                local long, wide = 0, 0
                pcall(function()
                    local frame, size
                    local part = anchorOf(object)
                    frame, size = part.CFrame, part.Size
                    local ahead, across = seat.CFrame.LookVector, seat.CFrame.LookVector:Cross(Vector3.yAxis)
                    local look, side = frame.LookVector, frame.LookVector:Cross(Vector3.yAxis)
                    long = math.clamp((math.abs(look:Dot(ahead)) * size.Z + math.abs(side:Dot(ahead)) * size.X) / 2 - 8, 0, 40)
                    wide = math.clamp((math.abs(look:Dot(across)) * size.Z + math.abs(side:Dot(across)) * size.X) / 2 - 5, 0, 20)
                end)
                seen[object] = { position = position, velocity = velocity, time = now, hidden = car.hidden, still = still, long = long, wide = wide }
            end
        end)
    end
    traffic = seen
end

local blockedSince
local function dropGhosts(position, forward, speed, reason)
    if reason ~= "something ahead" or math.abs(speed) > 1 then
        blockedSince = nil
        return
    end
    blockedSince = blockedSince or tick()
    if tick() - blockedSince < 15 then return end
    for object, car in pairs(traffic) do
        local rel = car.position - position
        if car.hidden and car.velocity.Magnitude < 0.5 and rel:Dot(forward) > 0 and rel.Magnitude < 60 then
            ghosts[object] = true
        end
    end
    blockedSince = nil
end

local function carAhead(position, forward, right, offset, reach)
    local nearest, pace = nil, 0
    for _, car in pairs(traffic) do
        for _, seconds in ipairs({ 0, 0.6, 1.2 }) do
            local spot = car.position + car.velocity * seconds
            local along, side = relative(spot, position, forward, right)
            side -= offset + (drive.shift or 0)
            if along > 0 and along - car.long < reach and math.abs(side) < 7.5 + car.wide and math.abs(spot.Y - position.Y) < 15 then
                local gap = math.max(along - car.long, 1)
                if not nearest or gap < nearest then
                    nearest, pace = gap, math.max(car.velocity:Dot(forward), 0)
                end
            end
        end
    end
    return nearest, pace
end

local function ground(truck, point)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { truck, player.Character, Workspace:FindFirstChild("TrafficCars"), Workspace:FindFirstChild("TrafficWrecks") }
    return Workspace:Raycast(point + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), params)
end

local function onAsphalt(truck, point)
    local hit = ground(truck, point)
    if not hit then return false end
    if hit.Material == Enum.Material.Asphalt then return true end
    local _, seat = getTruck()
    local under = seat and ground(truck, seat.Position)
    return under ~= nil and hit.Material == under.Material and math.abs(hit.Position.Y - under.Position.Y) < 0.4
end

local function laneClear(position, forward, right, offset)
    for _, car in pairs(traffic) do
        local oncoming = car.velocity:Dot(forward) < -5
        for _, seconds in ipairs({ 0, 1, 2, 3, 4 }) do
            local along, side = relative(car.position + car.velocity * seconds, position, forward, right)
            side -= offset + (drive.shift or 0)
            if math.abs(side) < 8 + car.wide and along > -45 - car.long and along < (oncoming and 500 or 130) + car.long then
                return false
            end
        end
    end
    return true
end

local function carToPass(position, forward, right, speed, cap, polite)
    local reach = math.max(140, speed * 3.5)
    local found, distance = nil, reach
    for _, car in pairs(traffic) do
        local along, side = relative(car.position, position, forward, right)
        side -= drive.shift or 0
        if along > 0 and along - car.long < distance and math.abs(side) < 8 + car.wide then
            found, distance = car, math.max(along - car.long, 1)
        end
    end
    if not found then return nil end
    local pace = found.velocity:Dot(forward)
    if pace < -5 then return nil end
    if polite then
        local parked = found.still and tick() - found.still > 4
        if parked or (pace >= 3 and pace < cap * 0.75) then return found, distance end
        return nil
    end
    if pace < cap * 0.9 then return found, distance end
    return nil
end

local function chooseLane(truck, position, forward, right, speed, cap, polite)
    if drive.lane ~= 0 then
        local passing = false
        for _, car in pairs(traffic) do
            local along, side = relative(car.position, position, forward, right)
            if math.abs(side) < 9 + car.wide and along > -45 - car.long and along < math.max(160, speed * 3.5 + 20) + car.long then passing = true end
        end
        if not passing and tick() - drive.laneTime > 2 then
            drive.lane, drive.laneTime = 0, tick()
        end
        return
    end
    if tick() - drive.laneTime < 3 then return end
    local car = carToPass(position, forward, right, speed, cap, polite)
    if not car then return end
    for _, offset in ipairs(polite and { -LANE } or { -LANE, LANE }) do
        local road = onAsphalt(truck, position + right * offset + forward * 60)
            and onAsphalt(truck, position + right * offset)
        if road and laneClear(position, forward, right, offset) then
            drive.lane, drive.laneTime = offset, tick()
            return
        end
    end
end

local function trafficComing(point, forward)
    for _, car in pairs(traffic) do
        local rel = flat(point - car.position)
        local distance = rel.Magnitude
        local pace = flat(car.velocity).Magnitude
        if pace > 5 and distance > 4 and distance < 260 then
            local closing = car.velocity:Dot(rel.Unit)
            local sameWay = car.velocity.Unit:Dot(forward) > 0.7
            if not sameWay and closing > 5 and distance / closing < 4.5 then return true end
        end
    end
    return false
end

local function roomBeside(truck, position, forward, right, offset)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { truck, player.Character, Workspace.CurrentCamera, Workspace:FindFirstChild("TaxiPassenger") }
    params.RespectCanCollide = true
    local origin = position + right * offset + Vector3.new(0, 2.5, 0)
    local hit = Workspace:Raycast(origin, forward * 80, params)
    if hit and hit.Normal.Y < 0.7 then return false end
    return onAsphalt(truck, position + right * offset + forward * 30)
end

local function startEscape(truck, position, forward, right, polite)
    if tick() - (drive.escapeEnd or 0) > 20 then drive.tries = 0 end
    drive.tries = (drive.tries or 0) + 1
    drive.stuck = nil
    local width = 17 + 5 * math.min(drive.tries - 1, 2)
    local first = drive.tries % 2 == 1 and -width or width
    local pick
    for _, offset in ipairs({ first, -first }) do
        if roomBeside(truck, position, forward, right, offset) and laneClear(position, forward, right, offset) then
            pick = offset
            break
        end
    end
    if not pick then
        if polite then return end
        pick = first
    end
    drive.escape = { offset = pick, backUntil = tick() + 4 }
end

local function backedEnough(truck, position, forward)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { truck, player.Character, Workspace.CurrentCamera, Workspace:FindFirstChild("TaxiPassenger") }
    params.RespectCanCollide = true
    local hit = Workspace:Raycast(position + Vector3.new(0, 2.5, 0), forward * -28, params)
    if hit and hit.Normal.Y < 0.7 then return true end
    local right = forward:Cross(Vector3.yAxis)
    local behind = carAhead(position, -forward, -right, 0, 40)
    if behind and behind < 24 then return true end
    local gap = carAhead(position, forward, right, 0, 120)
    local wall = obstacleAhead(truck, position, forward, 40)
    if wall and (not gap or wall < gap) then gap = wall end
    return not gap or gap > 55
end

local function step(dt)
    local truck, seat = getTruck()
    if not truck or not drive.goal then return end
    if not hookInput() and not game:GetService("UserInputService").KeyboardEnabled then
        setStatus("can't reach the game's drive input")
        return
    end

    local position = seat.Position
    local forward = flat(seat.CFrame.LookVector).Unit
    local right = forward:Cross(Vector3.yAxis)
    local speed = seat.AssemblyLinearVelocity:Dot(forward)
    local remaining = flat(drive.goal - position).Magnitude

    trackTraffic()
    plan(position)
    local route = drive.route
    if not route and remaining > 300 then
        override = { throttle = 0, brake = 0, steer = 0, handbrake = true }
        overrideTime = tick()
        setStatus("no road route")
        return
    end

    local target = drive.goal
    if route then
        while drive.index < #route do
            local here, after = route[drive.index], route[drive.index + 1]
            if flat(here - position).Magnitude < 12 or flat(after - here):Dot(flat(position - here)) > 0 then
                drive.index += 1
            else
                break
            end
        end
        target = pointAhead(position, 18 + math.max(speed, 0) * 0.6)
    end
    buildPath(position, forward)

    local anyRule = settings.lights or settings.limit or settings.blinkers
    local cap, reason = FAST, "going fast"
    local decel = drive.decel or 18
    if drive.lastSpeed and dt > 0 then
        local rate = (drive.lastSpeed - speed) / dt
        if override and override.brake >= 0.9 and speed > 12 and rate > 3 and rate < 80 then
            drive.decel = math.clamp(decel + (rate * 0.8 - decel) * math.min(dt * 2, 1), 10, 40)
        elseif rate > 120 and drive.lastSpeed > 15 and tick() - (drive.crashTime or 0) > 5 then
            drive.crashTime = tick()
            logDrive(string.format("crash at speed %.0f", drive.lastSpeed))
            pcall(function()
                local seen, count = {}, 0
                for _, part in ipairs(Workspace:GetPartBoundsInRadius(position + forward * 12, 18)) do
                    if not part:IsDescendantOf(truck) and count < 10 then
                        local name = part:GetFullName() .. (part.CanCollide and "" or " nocollide")
                        if not seen[name] then
                            seen[name], count = true, count + 1
                            logDrive("near " .. name)
                        end
                    end
                end
            end)
        end
    end
    drive.lastSpeed = speed
    local grip = 2 * decel
    local limit = speedLimit(math.abs(speed))
    if settings.limit and limit then cap, reason = limit, "speed limit" end

    local function slow(value, why)
        if value < cap then cap, reason = value, why end
    end

    slow(math.sqrt(grip * math.max(remaining - 10, 0)) + 4, "arriving")
    if route then slow(curveLimit(position), "turning") end

    local turn, turnDistance, turnPoint = "off", nil, nil
    if route then turn, turnDistance, turnPoint = upcomingTurn(position) end

    local color, lightDistance
    if settings.lights then
        local lens
        color, lightDistance, lens = lightAhead(position, forward, right)
        logLights(position, forward, right)
        if color == "red" then
            drive.red = { lens = lens, point = position + forward * lightDistance }
        elseif drive.red then
            local held = drive.red.lens
            local offset = drive.red.point - position
            local along = offset:Dot(forward)
            if held.Parent and held.Material == Enum.Material.Neon and held:GetAttribute("Aspect") ~= 3 and along > 4 and offset.Magnitude < 320 then
                color, lightDistance = "red", along
            else
                drive.red = nil
            end
        end
    else
        drive.red = nil
    end
    local redAhead = (color == "red" or color == "yellow") and lightDistance < 600

    local escape = drive.escape
    local mayPass = turn == "off" and remaining > 150 and not (anyRule and redAhead)
    if escape then
        drive.lane = 0
        if not escape.backUntil then drive.lane = escape.offset end
    elseif mayPass then
        chooseLane(truck, position, forward, right, math.max(speed, 0), cap, anyRule)
    else
        drive.lane = 0
    end
    if escape or drive.lane == 0 or tick() - drive.laneTime > 0.8 then
        local rate = escape and 16 or 9
        drive.shift += math.clamp(drive.lane - drive.shift, -dt * rate, dt * rate)
    end
    target += right * drive.shift

    local margin = anyRule and 30 or 26
    if escape then margin = 10 end
    local obstacle = obstacleAhead(truck, position, forward, math.max(speed, 0))
    local lead = 0
    local car, pace = carAhead(position, forward, right, 0, 600)
    if car and (not obstacle or car < obstacle + 12) then obstacle, lead = car, pace end
    local merging = drive.lane - drive.shift
    if math.abs(merging) > 2 and not escape then
        local other, speedThere = carAhead(position, forward, right, merging, 120)
        if other and (not obstacle or other < obstacle) then obstacle, lead = other, speedThere end
    end
    if obstacle then
        local safe = math.sqrt(16 * math.max(obstacle - margin, 0)) + (obstacle > margin and lead or lead * 0.6)
        slow(safe, "something ahead")
    end

    if escape then slow(32, "going around") end

    if redAhead then
        local room = lightDistance - STOP_MARGIN
        local canStop = speed < 10 or room >= speed * speed / 40
        if color == "red" or canStop then
            slow(math.sqrt(16 * math.max(room, 0)), color .. " light")
        end
    end

    if anyRule and turnPoint and turnDistance > 14 and turnDistance < 70 and trafficComing(turnPoint, forward) then
        drive.yieldSince = drive.yieldSince or tick()
        if tick() - drive.yieldSince < 20 then
            slow(math.sqrt(30 * math.max(turnDistance - 30, 0)), "letting traffic pass")
        end
    else
        drive.yieldSince = nil
    end

    local signal = turn
    if signal ~= "off" then
        drive.signalSide, drive.signalUntil, drive.signalSeen = signal, tick() + 2.5, tick()
    elseif math.abs(drive.lane - drive.shift) > 2 then
        signal = drive.lane > drive.shift and "right" or "left"
    elseif drive.signalUntil and (tick() < drive.signalUntil or (math.abs(drive.steer) > 0.2 and tick() - drive.signalSeen < 7)) then
        signal = drive.signalSide
    end
    setBlinker(settings.blinkers and signal or "off")

    if drive.hold then cap, reason = 0, "waiting at the stop" end
    if remaining < 8 then cap, reason = 0, "arrived" end
    if drive.hold then cap, reason = 0, "waiting at the stop" end

    if reason == "arrived" and math.abs(speed) < 1 then
        drive.arrivedAt = drive.arrivedAt or tick()
        if tick() - drive.arrivedAt > 15 then
            drive.arrivedAt, drive.route = nil, nil
            drive.reverseUntil = tick() + 3
        end
    elseif reason ~= "arrived" then
        drive.arrivedAt = nil
    end

    dropGhosts(position, forward, speed, reason)

    local pullBack = false
    if passenger then
        local rel = flat(passenger - position)
        local along, distance = rel:Dot(forward), rel.Magnitude
        if distance < 70 then
            target = passenger + right * (rel:Dot(right) > 0 and -7 or 7)
            slow(math.sqrt(30 * math.max(along - 10, 0)) + 3, "pulling up")
            if distance < 14 or (along < 8 and along > -6 and distance < 25) then
                cap, reason = 0, "waiting for the passenger"
                drive.waited = drive.waited or tick()
                if tick() - drive.waited > 20 then
                    drive.waited = nil
                    drive.reverseUntil = tick() + 2
                end
            elseif along < -6 and distance < 60 then
                pullBack = true
                cap, reason = 0, "backing up to the passenger"
            else
                drive.waited = nil
            end
        end
    end

    local now = tick()
    local queued = anyRule and (redAhead or turn ~= "off")
    local blocked = reason == "something ahead" and obstacle and obstacle < 45 and not queued
    local wedged = cap > 5 and math.abs(speed) < 1.5
    local backing = escape and escape.backUntil
    if not backing and not drive.hold and remaining > 40 and now >= drive.reverseUntil and math.abs(speed) < 2 and (blocked or wedged) then
        drive.stuck = drive.stuck or now
        local patience = wedged and 3 or (anyRule and 6 or 1)
        if now - drive.stuck > patience then
            startEscape(truck, position, forward, right, anyRule)
            escape = drive.escape
        end
    else
        drive.stuck = nil
    end

    if escape then
        if escape.backUntil then
            if now > escape.backUntil or backedEnough(truck, position, forward) then
                escape.backUntil, escape.from, escape.started = nil, position, now
            end
        elseif flat(position - escape.from).Magnitude > 130 or now - escape.started > 14 then
            drive.escape, drive.escapeEnd = nil, now
            escape = nil
        end
    end

    local toTarget = flat(target - position)
    local angle = math.atan2(toTarget:Dot(right), toTarget:Dot(forward))
    local steer = math.clamp(angle / math.rad(35), -1, 1)
    local throttle = math.clamp((cap - speed) * 0.25, -1, 1)
    local reversing = now < drive.reverseUntil
    if reversing then steer, throttle = -steer, -1 end
    if escape and escape.backUntil then
        reversing, steer, throttle = true, 0, -1
        reason = "backing up"
    end
    if pullBack then reversing, steer, throttle = true, 0, -0.5 end

    if not escape and not passenger and not drive.hold and remaining > 30 then
        local busy = drive.turnAround
        if not busy and math.abs(angle) > math.rad(105) and math.abs(speed) < 8 and tick() > (drive.turnCooldown or 0) then
            drive.turnAround = tick()
        end
        if drive.turnAround then
            local blockedBack = solidAhead(truck, position + Vector3.new(0, 2, 0), -forward, 16) ~= nil
            if math.abs(angle) < math.rad(70) or blockedBack or tick() - drive.turnAround > 4 then
                drive.turnAround, drive.turnCooldown = nil, tick() + 3
            else
                reversing = true
                steer = angle > 0 and -1 or 1
                throttle = speed < -18 and 0 or -0.8
                reason = "turning around"
            end
        end
    else
        drive.turnAround = nil
    end

    local parked = drive.hold or reason == "waiting for the passenger" or reason == "waiting at the stop"
    local patience = (redAhead or reason == "letting traffic pass") and 60 or 20
    if parked or not drive.anchor or flat(position - drive.anchor).Magnitude > 8 then
        drive.anchor, drive.anchorTime = position, tick()
    elseif tick() - drive.anchorTime > patience and reason ~= "arrived" then
        logDrive("stuck: " .. reason)
        drive.anchor, drive.red, drive.route, drive.turnAround = nil, nil, nil, nil
        startEscape(truck, position, forward, right, false)
    end

    drive.steer += (steer - drive.steer) * math.clamp(dt * 6, 0, 1)
    drive.throttle += (throttle - drive.throttle) * math.clamp(dt * 5, 0, 1)
    if not reversing and reason ~= "speed limit" and reason ~= "going fast" and speed > cap + 2 then throttle = -1 end
    if not reversing and throttle < 0 then drive.throttle = throttle end

    local holding = not reversing and math.abs(speed) < 1 and drive.throttle < 0.05
    if not reversing and cap < 1 and speed > 2 and speed < 30 then holding = true end
    override = {
        throttle = math.max(drive.throttle, 0),
        brake = holding and 0 or math.max(-drive.throttle, 0),
        steer = drive.steer,
        handbrake = holding,
    }
    overrideTime = now
    local cars = 0
    for _ in pairs(traffic) do cars += 1 end
    setStatus(drive.note or string.format("%s, %.0f m left, %d cars%s", reason, remaining, cars, blinkerProblem and ", " .. blinkerProblem or ""))
end

local arrowTries, arrowJob = 0, nil
local carried = {}
local earned, delivered, farmStart = 0, 0, nil

local function countPay(data, position)
    local spot
    if isRide(data) then
        if data.phase == "pickup" then return end
        spot = data.destination.position
    elseif data.to then
        spot = dropOff(data.to)
    end
    if spot and flat(spot - position).Magnitude < 80 and type(data.pay) == "number" then
        earned += data.pay
        delivered += 1
    end
end

local function trackDeliveries(position)
    local state = jobState()
    if not state then return end
    local now = {}
    if type(state.ride) == "table" then
        now[state.ride.id or "taxi:ride"] = state.ride
    else
        for key, job in pairs(type(state.active) == "table" and state.active or {}) do
            if type(job) == "table" then now[job.id or key] = job end
        end
    end
    for id, data in pairs(carried) do
        if not now[id] then countPay(data, position) end
    end
    carried = now
end

local function moneyText()
    local hours = farmStart and (tick() - farmStart) / 3600 or 0
    local rate = hours > 0.02 and math.floor(earned / hours) or nil
    return "$" .. earned .. " from " .. delivered .. (rate and " | $" .. rate .. "/h" or "")
end

task.spawn(function()
    while alive do
        task.wait(0.25)
        local ok, problem = pcall(function()
            if not settings.farm then
                carried = {}
                if drive.goal then
                    stopDriving()
                    setStatus("off")
                end
                return
            end
            local truck, seat = getTruck()
            if not truck then
                setStatus("can't find your truck")
                return
            end

            local job = activeJob()
            farmStart = farmStart or tick()
            trackDeliveries(seat.Position)

            if job and type(job.to) == "string" then town = job.to end
            if not job then
                if drive.goal then stopDriving() end
                takeBestJob()
                task.wait(2)
                return
            end
            if job.id ~= arrowJob then arrowJob, arrowTries = job.id, 0 end
            if arrowTries < 2 and not gameRoute(seat.Position) then
                arrowTries += 1
                override = nil
                refreshGameArrows()
                drive.route = nil
            end
            local goal = jobGoal(job, seat)

            if not goal then
                if drive.goal then stopDriving() end
                return
            end
            if not drive.goal or (drive.goal - goal).Magnitude > 2 then
                drive.goal, drive.route = goal, nil
            end
        end)
        if not ok then setStatus("error: " .. tostring(problem)) end
    end
end)

if player.Idled then
    table.insert(connections, player.Idled:Connect(function()
        if not settings.antiAfk then return end
        pcall(function()
            local virtual = game:GetService("VirtualUser")
            virtual:CaptureController()
            virtual:ClickButton2(Vector2.new(0, 0))
        end)
    end))
end

table.insert(connections, RunService.Heartbeat:Connect(function()
    pcall(driveKeys)
end))

table.insert(connections, RunService.Heartbeat:Connect(function(dt)
    if not alive or not drive.goal then return end
    local ok, problem = pcall(step, dt)
    if not ok then setStatus("error: " .. tostring(problem)) end
end))

local gui = Instance.new("ScreenGui")
gui.Name = "TruckDriver"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999

local function unload()
    alive = false
    stopDriving()
    releaseKeys()
    if wrapper and input.read == wrapper then input.read = originalRead end
    for _, c in ipairs(connections) do c:Disconnect() end
    gui:Destroy()
end
env.TruckDriverUnload = unload

local function make(class, props, parent)
    local object = Instance.new(class)
    for key, value in pairs(props) do object[key] = value end
    object.Parent = parent
    return object
end

local DARK = Color3.fromRGB(17, 18, 22)
local ROW = Color3.fromRGB(29, 31, 37)
local OFF = Color3.fromRGB(62, 65, 74)
local ACCENT = Color3.fromRGB(255, 176, 46)
local GREEN = Color3.fromRGB(46, 140, 87)
local WHITE = Color3.fromRGB(232, 232, 236)
local GREY = Color3.fromRGB(135, 138, 150)
local HEIGHT = 308

local function round(object, radius)
    make("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, object)
end

local window = make("Frame", { Size = UDim2.fromOffset(220, HEIGHT), Position = UDim2.new(0.5, -110, 0, 40), BackgroundColor3 = DARK, BorderSizePixel = 0, Active = true }, gui)
round(window, 8)

local function textButton(text, position, size, parent)
    local button = make("TextButton", { Text = text, Position = position, Size = size, BackgroundColor3 = ROW, TextColor3 = WHITE, Font = Enum.Font.GothamMedium, TextSize = 12, BorderSizePixel = 0 }, parent)
    round(button)
    return button
end

local title = make("TextLabel", { Text = "Owner: r9qbx", Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -76, 0, 34), BackgroundTransparency = 1, TextColor3 = WHITE, Font = Enum.Font.GothamBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Active = true }, window)
local minimize = textButton("-", UDim2.new(1, -62, 0, 5), UDim2.fromOffset(26, 24), window)
local close = textButton("X", UDim2.new(1, -32, 0, 5), UDim2.fromOffset(26, 24), window)
close.Activated:Connect(unload)

local body = make("Frame", { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 1, -34), BackgroundTransparency = 1 }, window)

local painters = {}

local function repaint()
    for _, paint in ipairs(painters) do paint() end
end

local function setting(label, key, order)
    local button = textButton("", UDim2.fromOffset(8, (order - 1) * 31), UDim2.new(1, -16, 0, 28), body)
    table.insert(painters, function()
        button.Text = label .. (settings[key] and ": on" or ": off")
        button.BackgroundColor3 = settings[key] and GREEN or ROW
    end)
    button.Activated:Connect(function()
        settings[key] = not settings[key]
        repaint()
    end)
end

setting("Auto farm", "farm", 1)
setting("Traffic lights", "lights", 2)
setting("Speed limit", "limit", 3)
setting("Blinkers", "blinkers", 4)
setting("Best pay per km", "perKm", 5)
setting("Anti AFK", "antiAfk", 6)
repaint()

local statusLabel = make("TextLabel", { Position = UDim2.fromOffset(8, 188), Size = UDim2.new(1, -16, 0, 30), BackgroundTransparency = 1, TextColor3 = GREY, Font = Enum.Font.Gotham, TextSize = 10, TextWrapped = true }, body)

local moneyLabel = make("TextLabel", { Position = UDim2.fromOffset(8, 220), Size = UDim2.new(1, -16, 0, 14), BackgroundTransparency = 1, TextColor3 = ACCENT, Font = Enum.Font.GothamBold, TextSize = 11 }, body)

minimize.Activated:Connect(function()
    body.Visible = not body.Visible
    window.Size = UDim2.fromOffset(220, body.Visible and HEIGHT or 34)
    minimize.Text = body.Visible and "-" or "+"
end)

local dragStart, startPosition
title.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragStart, startPosition = i.Position, window.Position
    end
end)
table.insert(connections, UserInputService.InputChanged:Connect(function(i)
    if dragStart and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
        local move = i.Position - dragStart
        window.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + move.X, startPosition.Y.Scale, startPosition.Y.Offset + move.Y)
    end
end))
table.insert(connections, UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragStart = nil
    end
end))

local scanLines, scanSeen, scanSize = {}, {}, 0

local function describe(value, depth)
    if type(value) ~= "table" then
        if typeof(value) == "Instance" then return value:GetFullName() end
        return tostring(value)
    end
    if depth > 3 then return "{...}" end
    local parts, count = {}, 0
    for key, item in pairs(value) do
        count += 1
        if count > 20 then
            table.insert(parts, "...")
            break
        end
        table.insert(parts, tostring(key) .. "=" .. describe(item, depth + 1))
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local scanDirty = false
pcall(function()
    if isfile and isfile("truck_scan.txt") then
        local old = readfile("truck_scan.txt")
        if #old < 80000 then
            table.insert(scanLines, old)
            scanSize = #old
        end
    end
end)

local function record(key, text)
    if scanSeen[key] == text or scanSize > 120000 then return end
    scanSeen[key] = text
    local line = os.date("%X") .. " " .. key .. " " .. text
    table.insert(scanLines, line)
    scanSize += #line + 1
    scanDirty = true
end

local watched = { JobEvent = true, PoliceEvent = true, PoliceAction = true, JobTake = true, JobCancel = true }
for name in pairs(watched) do
    local event = remote(name)
    if event and event:IsA("RemoteEvent") then
        table.insert(connections, event.OnClientEvent:Connect(function(...)
            record("from server " .. name, describe({ ... }, 0))
        end))
    end
end

if hookmetamethod and getnamecallmethod then
    pcall(function()
        local original
        original = hookmetamethod(game, "__namecall", function(object, ...)
            local method = getnamecallmethod()
            if method == "FireServer" and not ownFire and typeof(object) == "Instance" and object.Name == "TruckLights" then
                local kind, code = ...
                if kind == "signal" then
                    serverCalls += 1
                    serverCode = code
                end
            end
            if alive and (method == "FireServer" or method == "InvokeServer") and not (checkcaller and checkcaller()) then
                local arguments = { ... }
                task.defer(function()
                    if watched[object.Name] then
                        record("to server " .. object.Name, describe(arguments, 0))
                    end
                end)
            end
            return original(object, ...)
        end)
        serverHooked = true
    end)
end

local function scanWorld()
    local world = shared("World", "World")
    local graph
    if world then
        local ok, result = pcall(world.navigationGraph)
        graph = ok and result or nil
    end
    local roads, towns, lights = 0, {}, 0
    for _ in pairs(graph and graph.roads or {}) do roads += 1 end
    for id in pairs(world and world.towns or {}) do table.insert(towns, id) end
    for _, area in ipairs(Workspace:GetChildren()) do
        local signals = area:FindFirstChild("Signals")
        if signals then lights += #signals:GetChildren() end
    end
    record("map", string.format("%d roads, %d towns, %d lights", roads, #towns, lights))
    record("towns", table.concat(towns, " "))
    return roads
end

local function scanState()
    local state = jobState()
    if not state then return end
    local keys = {}
    for key, value in pairs(state) do
        table.insert(keys, tostring(key))
        if key ~= "board" then record("state " .. tostring(key), describe(value, 0)) end
    end
    table.sort(keys)
    record("state keys", table.concat(keys, " "))
    for _, name in ipairs({ "PoliceHUD", "PoliceUI", "TaxiHUD" }) do
        local screen = player.PlayerGui:FindFirstChild(name)
        for _, label in ipairs(screen and screen:GetDescendants() or {}) do
            if label:IsA("TextLabel") and isShown(label) and label.Text ~= "" then
                record("screen " .. label:GetFullName(), (label.Text:gsub("%d+", "#")))
            end
        end
    end
end

task.spawn(function()
    local mapTime = 0
    while alive do
        pcall(function()
            if tick() - mapTime > 60 then
                mapTime = tick()
                if scanWorld() == 0 then setStatus("new map? no roads found, press copy scan") end
            end
            scanState()
            if scanDirty and writefile then
                scanDirty = false
                writefile("truck_scan.txt", table.concat(scanLines, "\n"))
            end
        end)
        task.wait(3)
    end
end)

local copy = textButton("Copy scan", UDim2.fromOffset(8, 244), UDim2.new(1, -16, 0, 24), body)

local function describeFolder(report, name, seat)
    local folder = Workspace:FindFirstChild(name)
    if not folder then
        table.insert(report, name .. " missing")
        return
    end
    local inside = folder:GetDescendants()
    table.insert(report, string.format("%s children=%d inside=%d", name, #folder:GetChildren(), #inside))
    for index, item in ipairs(folder:GetChildren()) do
        if index > 5 then break end
        table.insert(report, "  " .. item.Name .. " " .. item.ClassName .. " children=" .. #item:GetChildren())
    end
    local shown_ = 0
    for _, part in ipairs(inside) do
        if part:IsA("BasePart") then
            local away = seat and (part.Position - seat.Position).Magnitude or -1
            table.insert(report, string.format("  part %s size=%s collide=%s query=%s away=%.0f", part:GetFullName(), tostring(part.Size), tostring(part.CanCollide), tostring(part.CanQuery), away))
            shown_ += 1
            if shown_ >= 5 then break end
        end
    end
end

local function testBlinker()
    if signalBusy then return end
    signalBusy = true
    pcall(function()
        local controls = client("DriveInput")
        if not controls then
            note("no DriveInput")
            return
        end
        local names = {}
        for key, value in pairs(controls) do table.insert(names, tostring(key) .. ":" .. type(value)) end
        note("DriveInput " .. table.concat(names, " "))
        watchLamps(controls)
        lampMethod, buttonsDead = nil, false
        if press(controls, "left") then
            task.wait(0.8)
            press(controls, "left")
        end
    end)
    signalBusy = false
end

local copying = false
copy.Activated:Connect(function()
    if copying then return end
    copying = true
    local before = status
    local pedal = override and string.format("throttle=%.1f brake=%.1f", override.throttle, override.brake) or "no override"
    local nearby = {}
    pcall(function()
        local truck, seat = getTruck()
        local found = {}
        local center = seat.Position + flat(seat.CFrame.LookVector) * 25
        for _, part in ipairs(Workspace:GetPartBoundsInRadius(center, 40)) do
            if not part:IsDescendantOf(truck) then
                table.insert(found, part)
            end
        end
        table.sort(found, function(x, y) return (x.Position - seat.Position).Magnitude < (y.Position - seat.Position).Magnitude end)
        local seen = {}
        for _, part in ipairs(found) do
            local name = part.Parent:GetFullName()
            if not seen[name] and #nearby < 25 and part.Name ~= "Terrain" then
                seen[name] = true
                table.insert(nearby, string.format("near %s / %s collide=%s query=%s away=%.0f", name, part.Name, tostring(part.CanCollide), tostring(part.CanQuery), (part.Position - seat.Position).Magnitude))
            end
        end
    end)
    local lightReport = {}
    pcall(function()
        local _, seat_ = getTruck()
        headsTime = 0
        scanLights()
        table.insert(lightReport, string.format("lenses %d heads %d lightsOn=%s", #lensList, #heads, tostring(settings.lights)))
        local near = {}
        for _, lens in ipairs(lensList) do
            if seat_ and (lens.Position - seat_.Position).Magnitude < 300 then table.insert(near, lens) end
        end
        table.sort(near, function(x, y) return (x.Position - seat_.Position).Magnitude < (y.Position - seat_.Position).Magnitude end)
        for index = 1, math.min(#near, 12) do
            local lens = near[index]
            local offset = lens.Position - seat_.Position
            local forward = flat(seat_.CFrame.LookVector).Unit
            local face = faces[lens] and string.format("%.2f", faces[lens]:Dot(forward)) or "none"
            table.insert(lightReport, string.format("lens %s aspect=%s %s ahead=%.0f side=%.0f face=%s", lens:GetFullName(), tostring(lens:GetAttribute("Aspect")), tostring(lens.Material), offset:Dot(forward), offset:Dot(forward:Cross(Vector3.yAxis)), face))
        end
        if near[1] then
            local parts = {}
            for _, part in ipairs(near[1].Parent:GetChildren()) do
                local away = part:IsA("BasePart") and string.format(" %.1f", (part.Position - near[1].Position).Magnitude) or ""
                table.insert(parts, part.Name .. away)
            end
            table.insert(lightReport, "head parts " .. table.concat(parts, ", "))
        end
    end)
    if not lampMethod then
        setStatus("testing blinker, wait")
        testBlinker()
    end
    local clip = setclipboard or toclipboard
    local report = {}
    table.insert(report, "status " .. tostring(before))
    table.insert(report, pedal)
    pcall(function()
        local world = shared("World", "World")
        local ran, graph = pcall(function() return world.navigationGraph() end)
        local count = 0
        if ran and graph and graph.roads then
            for _ in pairs(graph.roads) do count += 1 end
        end
        local executor = identifyexecutor and identifyexecutor() or "unknown"
        table.insert(report, string.format("executor=%s roads=%d network=%d reads=%d keys=%s sender=%s getgc=%s gameRoute=%s", tostring(executor), count, network and #network or 0, pc.reads, tostring(pc.active), tostring(pc.sender), tostring(getgc ~= nil), tostring(gameRoute(select(2, getTruck()).Position) ~= nil)))
    end)
    for _, line in ipairs(nearby) do table.insert(report, line) end
    for _, group in ipairs({ blinkerLog, lightLog, driveLog }) do
        for index = math.max(1, #group - 40), #group do
            if group[index] then table.insert(report, group[index]) end
        end
    end
    pcall(function()
        local _, seat_ = getTruck()
        table.insert(report, string.format("farm=%s goal=%s speed=%.0f", tostring(settings.farm), tostring(drive.goal ~= nil), seat_ and seat_.AssemblyLinearVelocity.Magnitude or -1))
        for _, name in ipairs({ "TrafficCars", "TrafficWrecks", "LocalTruckVisuals" }) do
            pcall(describeFolder, report, name, seat_)
        end
        carList = findCars()
        local names = {}
        for _, child_ in ipairs(Workspace:GetChildren()) do table.insert(names, child_.Name) end
        table.insert(report, "workspace " .. table.concat(names, " "))
        local _, seat = getTruck()
        local listed = 0
        for _, car in ipairs(carList) do
            local object = car.object
            if seat and listed < 15 and (whereIs(object) - seat.Position).Magnitude < 200 then
                listed += 1
                table.insert(report, "car " .. object:GetFullName())
            end
        end
        table.insert(report, "cars known " .. #carList)
        for _, line in ipairs(lightReport) do table.insert(report, line) end
    end)
    if clip and pcall(clip, table.concat(report, "\n")) then
        setStatus("scan copied")
    else
        setStatus("saved as truck_scan.txt")
    end
    copying = false
end)

local parented = gethui and pcall(function() gui.Parent = gethui() end)
if not parented then parented = pcall(function() gui.Parent = game:GetService("CoreGui") end) end
if not parented then gui.Parent = player:WaitForChild("PlayerGui") end

task.spawn(function()
    while alive do
        statusLabel.Text = status
        moneyLabel.Text = moneyText()
        task.wait(0.3)
    end
end)
