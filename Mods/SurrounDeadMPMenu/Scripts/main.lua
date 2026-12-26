-- SurrounDeadMPMenu v2.1: F8 = hospedar, F9 = entrar, F7 = status.
-- So abre/entra na partida. Personagem e controles ficam com o MPFix.

local function Log(msg) print("[MPMenu] " .. tostring(msg) .. "\n") end

local function Valid(o)
    if o == nil then return false end
    local ok, r = pcall(function() return o:IsValid() end)
    return ok and r == true
end

local src = debug.getinfo(1, "S").source:gsub("^@", "")
local modDir = src:match("^(.*[\\/])[Ss]cripts[\\/]") or ""

local function ReadSetting(file, default)
    for _, dir in ipairs({ modDir, "Mods\\SurrounDeadMPMenu\\" }) do
        local f = io.open(dir .. file, "r")
        if f then
            local text = (f:read("*a") or ""):gsub("^\239\187\191", ""):gsub("%s+", "")
            f:close()
            if text ~= "" then return text end
        end
    end
    return default
end

local function LocalController()
    for _, pc in ipairs(FindAllOf("PlayerController") or {}) do
        if Valid(pc) then
            local ok, isLocal = pcall(function() return pc:IsLocalController() end)
            if ok and isLocal then return pc end
        end
    end
end

local function Console(cmd)
    local pc = LocalController()
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not pc or not Valid(ksl) then Log("Espere o menu do jogo carregar"); return end
    Log("Executando: " .. cmd)
    ksl:ExecuteConsoleCommand(pc, cmd, pc)
end

local function Host()
    local map = ReadSetting("host_map.txt", "LongdownValley")
    if not map:match("^[%w_/]+$") then Log("host_map.txt invalido: " .. map); return end
    Console("open " .. map .. "?listen")
    if map == "PersistentLevel" then
        Log("O menu vai abrir de novo, ja hospedando. Entre no seu jogo por ele normalmente.")
    end
end

local function Join()
    local ip = ReadSetting("join_ip.txt", "")
    -- so endereco e porta: nada de comandos extras vindos do arquivo
    if ip == "" or not ip:match("^[%w%.%-]+:?%d*$") then
        Log("Coloque o IP do host em Mods\\SurrounDeadMPMenu\\join_ip.txt, ex: 200.1.2.3:7777")
        return
    end
    Console("open " .. ip)
end

local function Status()
    local pc = LocalController()
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not pc or not Valid(ksl) then Log("Sem partida"); return end
    if ksl:IsStandalone(pc) then Log("Status: sozinho (ninguem conectado, nao esta hospedando)")
    elseif ksl:IsServer(pc) then Log("Status: HOSPEDANDO na porta 7777")
    else Log("Status: CONECTADO no host") end
end

local function Bind(key, fn)
    RegisterKeyBind(key, function()
        ExecuteInGameThread(function()
            local ok, err = pcall(fn)
            if not ok then Log("ERRO: " .. tostring(err)) end
        end)
    end)
end

Bind(Key.F7, Status)
Bind(Key.F8, Host)
Bind(Key.F9, Join)
Log("v2.1 carregado | F8 = hospedar | F9 = entrar | F7 = status")
