-- MPFix v7.6 - SurrounDead (UE 5.6)
-- Baseado no SurrounDead-MP-Fix de Seebrasse345 (MIT).
-- O MESMO arquivo serve para o host e para quem entra: o papel e detectado sozinho.
--
-- Por que a v4.12 falhava: ela usava pc:GetPawn(), que nao existe para o Lua neste
-- jogo (o nome exposto e K2_GetPawn). O mod nunca via o personagem que criava e
-- fazia outro a cada 9 segundos.

local VERSION = "7.6"

local Config = {
    LoopMs = 1000,          -- intervalo da checagem
    JoinGrace = 4,          -- segundos ate criar o personagem de quem entrou
    RetryEvery = 10,        -- segundos entre tentativas
    MaxAttempts = 5,        -- depois disso para (F6 no host libera de novo)
    HostRespawnDelay = 5,
    VanishGrace = 3,         -- amigo vivo que perdeu o boneco volta depois disto
    DeathGrace = 20,        -- personagem sumiu sem sinal de morte: espera antes de agir
    RespawnDelay = 5,       -- segundos ate quem morreu voltar ao lado do host
    MaxClientRestarts = 5,
    MaxAckRetries = 10,
    UndergroundZ = -5000,
    SafeTime = 5,           -- segundos sem levar dano depois de nascer
    MoveWatch = 30,         -- segundos vigiando o movimento depois que o personagem chega
}

local PLAYER_CLASS = "BP_PlayerCharacter"
local GAME_MAP = "LongdownValley"

local lastRole = nil

-- Em quem entra, as mensagens do mod tambem vao para o log do host (so as do mod).
local Outbox = { sent = 0 }
local function Log(msg)
    print("[MPFix] " .. tostring(msg) .. "\n")
    if lastRole == "cliente" and #Outbox < 60 then Outbox[#Outbox + 1] = tostring(msg):sub(1, 220) end
end

local function Valid(o)
    if o == nil then return false end
    local ok, r = pcall(function() return o:IsValid() end)
    return ok and r == true
end

-- Executa e registra o erro em vez de esconder.
local function Try(label, fn)
    local ok, r = pcall(fn)
    if not ok then Log("ERRO " .. label .. ": " .. tostring(r)); return nil end
    return r
end

local function Addr(o) return Valid(o) and tostring(o:GetAddress()) or "nil" end

local function Name(o)
    if not Valid(o) then return "nenhum" end
    local ok, r = pcall(function() return o:GetFullName() end)
    if not ok then return "?" end
    return tostring(r):match("([^%.:]+)$") or tostring(r)
end

local function Same(a, b) return Valid(a) and Valid(b) and Addr(a) == Addr(b) end

-- Le uma propriedade que guarda outro objeto. Devolve nil se estiver vazia.
local function Obj(owner, prop)
    if not Valid(owner) then return nil end
    local ok, r = pcall(function() return owner[prop] end)
    if ok and Valid(r) then return r end
    return nil
end

local function PawnOf(pc)
    local p = Obj(pc, "Pawn")
    if p then return p end
    local ok, r = pcall(function() return pc:K2_GetPawn() end)
    if ok and Valid(r) then return r end
    return nil
end

local function IsPlayerCharacter(pawn)
    if not Valid(pawn) then return false end
    local ok, n = pcall(function() return pawn:GetClass():GetFullName() end)
    return ok and tostring(n):find(PLAYER_CLASS, 1, true) ~= nil
end

-- FindAllOf varre TODOS os objetos do jogo e pode engolir um quadro. Por isso nunca
-- entra na checagem de cada segundo: so em momentos raros (chegada, morte, F6).
local Cache = {}
local function Static(path)
    if not Valid(Cache[path]) then Cache[path] = StaticFindObject(path) end
    return Cache[path]
end
local function KSL() return Static("/Script/Engine.Default__KismetSystemLibrary") end
local function GS() return Static("/Script/Engine.Default__GameplayStatics") end
local function Context()
    if not Valid(Cache.game) then Cache.game = FindFirstOf("GameInstance") end
    return Cache.game
end

local function Controllers()
    local localPC, remote = nil, {}
    local function Add(pc)
        if not Valid(pc) then return end
        local ok, isLocal = pcall(function() return pc:IsLocalController() end)
        if ok and isLocal then
            localPC = localPC or pc
        elseif ok then
            remote[#remote + 1] = pc
        end
    end
    local ok = pcall(function()
        for i = 0, GS():GetNumPlayerControllers(Context()) - 1 do Add(GS():GetPlayerController(Context(), i)) end
    end)
    if not localPC and (not Cache.slow or os.clock() - Cache.slow > 5) then     -- plano B, raro
        Cache.slow = os.clock()
        remote = {}
        for _, pc in ipairs(FindAllOf("PlayerController") or {}) do Add(pc) end
        if localPC and not ok then Log("AVISO: usando a busca lenta de jogadores") end
    end
    return localPC, remote
end

-- "solo", "host" ou "cliente"
local function Role(pc)
    local ksl = KSL()
    if not Valid(ksl) or not Valid(pc) then return nil end
    local ok, r = pcall(function()
        if ksl:IsStandalone(pc) then return "solo" end
        return ksl:IsServer(pc) and "host" or "cliente"
    end)
    return ok and r or nil
end

-- O jogo desliga o movimento de proposito nestes casos; ai o mod nao mexe.
local function MayWalk(pawn)
    for _, flag in ipairs({ "PlayerDead?", "Sitting?" }) do
        local ok, on = pcall(function() return pawn[flag] end)
        if ok and on == true then return false end
    end
    local ok, parent = pcall(function() return pawn:GetAttachParentActor() end)
    return not (ok and Valid(parent))   -- preso a um veiculo, por exemplo
end

local function IsDead(pawn)
    local ok, d = pcall(function() return pawn["PlayerDead?"] end)
    return ok and d == true
end

-- Devolve true se precisou religar.
local function FixMovement(pawn)
    local move = Obj(pawn, "CharacterMovement")
    if move and move.MovementMode == 0 and MayWalk(pawn) then
        move:SetMovementMode(1, 0)
        Log("Movimento estava desligado; religado")
        return true
    end
    return false
end

local function Movement(pawn)
    local ok, r = pcall(function()
        local m = Obj(pawn, "CharacterMovement")
        return string.format("papel=%s remoto=%s modo=%s velocidade=%s", tostring(pawn.Role),
            tostring(pawn.RemoteRole), tostring(m and m.MovementMode), tostring(m and m.MaxWalkSpeed))
    end)
    return "Movimento: " .. tostring(r)
end

-- Conta zumbis e animais e quantos estao andando. Sem NavMesh (mapa de caminhos)
-- eles nascem mas ficam parados: acontece ao abrir o LongdownValley direto.
local function AICensus()
    local total, moving, off = 0, 0, 0
    for _, class in ipairs({ "BP_MasterZombie_C", "BP_AnimalDeer_C", "BP_AnimalRabbit_C", "BP_AnimalBear_C" }) do
        for _, ai in ipairs(FindAllOf(class) or {}) do
            if Valid(ai) then
                total = total + 1
                local v = ai:GetVelocity()
                if v.X ^ 2 + v.Y ^ 2 > 25 then moving = moving + 1 end
                local m = Obj(ai, "CharacterMovement")
                if m and m.MovementMode == 0 then off = off + 1 end
            end
        end
    end
    local nav = 0
    for _, n in ipairs(FindAllOf("RecastNavMesh") or {}) do if Valid(n) then nav = nav + 1 end end
    Log(string.format("IA: %d zumbis/animais, %d andando, %d com movimento desligado | NavMesh: %d",
        total, moving, off, nav))
end

------------------------------------------------------------------ RECADOS
-- Dois avisos do proprio motor servem de correio entre host e amigos:
--   amigo -> host: ServerExecRPC (na versao final do jogo ela nao executa nada)
--   host -> amigo: ClientMessage (so escreve texto no console)
local MAIL_UP, MAIL_DOWN, ZOMBIE = "MPFIX|", "MPFIXZ|", "BP_MasterZombie_C"
local MAIL_SPEED, MAIL_VERSION = "MPFIXS|", "MPFIXV|"
local MAIL_KEEP, MAIL_UPLOAD = "MPFIXK|", "MPFIXL|"     -- personagem no AppData: host -> amigo / amigo -> host
local Mail = { lines = 0, version = {}, heard = {}, names = {} }

-- O motor limita quantos bytes por segundo cada amigo recebe. Com muitos zumbis perto,
-- isso atrasa posicoes e vira travadinha. Sobe o limite (so gasta o que precisar).
local NET_RATE = 1000000
local Tuned = {}
local function TuneNet(pc)
    local link = Obj(pc, "Player")
    if not link or Tuned[Addr(link)] == link.CurrentNetSpeed then return end
    local driver = Obj(pc:GetWorld(), "NetDriver")
    local before = link.CurrentNetSpeed
    if driver then
        if not Tuned.told then
            Tuned.told = true
            Log(string.format("Rede do jogo: limite por amigo=%s/%s passos/s=%s limitado=%s", tostring(driver.MaxClientRate),
                tostring(driver.MaxInternetClientRate), tostring(driver.NetServerMaxTickRate), tostring(driver.bClampListenServerTickRate)))
        end
        driver.MaxClientRate, driver.MaxInternetClientRate = NET_RATE, NET_RATE
        local up = Obj(driver, "ServerConnection")
        if up and up.CurrentNetSpeed < NET_RATE then up.CurrentNetSpeed = NET_RATE end
    end
    if before < NET_RATE then
        link.CurrentNetSpeed = NET_RATE
        Log("Limite de dados de " .. Name(pc) .. ": " .. tostring(before) .. " -> " .. NET_RATE)
    end
    Tuned[Addr(link)] = link.CurrentNetSpeed
end

-- Engancha uma funcao do jogo uma vez (de novo, se a classe for recarregada).
local Hooked = {}
local function HookGame(path, label, fn)
    local f = StaticFindObject(path)
    if not Valid(f) or Hooked[path] == Addr(f) then return end
    Hooked[path] = Addr(f)
    local done = pcall(RegisterHook, path, function(...)
        local ok, err = pcall(fn, ...)
        if not ok and not Hooked[label] then Hooked[label] = true; Log("ERRO " .. label .. ": " .. tostring(err)) end
    end)
    if done then Log("Acompanhando: " .. label) else Hooked[path] = nil end   -- ainda carregando: tenta de novo depois
end

-- Vida dos zumbis: o jogo so guarda no host. "id,x,y,z,vida,max;..."
-- Aim = o ultimo zumbi que o jogo consultou para desenhar a barra (o que esta na mira).
local Herd = { hp = {}, id = {}, last = 0, bound = {} }
local Aim = {}
local function Dist2(l, x, y, z) return (l.X - x) ^ 2 + (l.Y - y) ^ 2 + (l.Z - z) ^ 2 end

-- So em quem entra. A morte do zumbi (cair, virar corpo, liberar o saque) roda so no
-- host: aqui ele ficava em pe, parado e sem saque. Roda a mesma funcao do jogo neste PC.
local Dead = { list = {}, seen = {}, lines = 0, queue = {}, skip = {}, bodies = {}, stand = 0 }
function Dead.gone(a)                                   -- apagado pelo jogo, mas ainda na memoria
    if not Valid(a) then return true end
    local ok, v = pcall(function() return a:IsActorBeingDestroyed() end)
    return ok and v == true
end
local function Fallen(mesh)
    local ok, v = pcall(function() return mesh:IsAnySimulatingPhysics() end)
    return ok and v == true
end

local function Ask(o, fn, field)
    local out = {}
    local ok = pcall(function() o[fn](o, out) end)
    return ok and tostring(out[field]) or "?"
end

-- Altura da cabeca acima do centro do corpo: em pe passa de 50; caido fica perto de zero.
local function HeadHeight(z)
    local ok, h = pcall(function()
        local head = z.Mesh:GetSocketLocation(FName("head")).Z
        if math.abs(head - z.Mesh:K2_GetComponentLocation().Z) < 3 then return nil end   -- osso com outro nome
        return head - z:K2_GetActorLocation().Z
    end)
    return ok and type(h) == "number" and h or nil
end

local function Body(z)
    local text = "?"
    pcall(function()
        local h = HeadHeight(z)
        local vis = "?"
        pcall(function() vis = tostring(z.Mesh:IsVisible()) end)
        text = string.format("apagado=%s modelo=%s morto=%s saqueado=%s interage=%s/%s cabeca=%s fisica=%s corpo=%s/%s capsula=%s oculto=%s visivel=%s",
            tostring(Dead.gone(z)), tostring(Valid(z.Mesh:GetSkeletalMeshAsset())), tostring(z["IsDead?"]), tostring(z["Looted?"]),
            Ask(z, "JigCanInteract", "Result"), Ask(z, "AI Can Interact?", "Can Interact"),
            h and string.format("%.0f", h) or "?", tostring(Fallen(z.Mesh)), tostring(z.Mesh:GetCollisionEnabled()),
            z.Mesh:GetCollisionProfileName():ToString(), tostring(z.CapsuleComponent:GetCollisionEnabled()),
            tostring(z.bHidden), vis)
    end)
    return text
end

-- O corpo do amigo e so visual: o loot ja cai no chao pelo host. Por isso nada de rodar a
-- morte do jogo aqui (ela escondia o corpo e limpava a colisao); o corpo e deitado aqui.
local function LetAim(z)
    pcall(function()
        local mesh = z.Mesh
        mesh:SetCollisionResponseToChannel(0, 2)    -- chao e paredes: o corpo para neles
        mesh:SetCollisionResponseToChannel(1, 2)
        mesh:SetCollisionResponseToChannel(2, 0)    -- pessoas atravessam o corpo
        mesh:SetCollisionResponseToChannel(3, 2)    -- a mira encosta nele
    end)
end

-- Mostra o corpo (o jogo pode te-lo escondido) e religa colisao e fisica do ragdoll.
local function Ragdoll(z, d)
    pcall(function() if z.bHidden == true then z:SetActorHiddenInGame(false) end end)
    pcall(function() if z:GetActorEnableCollision() ~= true then z:SetActorEnableCollision(true) end end)
    pcall(function() z.CapsuleComponent:SetCollisionEnabled(0) end)
    local err
    local function step(fn)
        local ok, e = pcall(fn)
        if not ok and not err then err = tostring(e) end
    end
    step(function()
        local mesh = z.Mesh
        if not mesh:IsVisible() then mesh:SetVisibility(true, true) end
        if mesh:GetCollisionEnabled() ~= 3 then mesh:SetCollisionEnabled(3) end
    end)
    LetAim(z)
    step(function()
        local mesh = z.Mesh
        if not mesh:IsAnySimulatingPhysics() then
            mesh:SetAllBodiesSimulatePhysics(true)
            mesh:SetSimulatePhysics(true)
        end
    end)
    if err and d and not d.err then d.err = err end
    return err == nil
end

local function KillHere(zombie)
    local key = Addr(zombie)
    if Same(Dead.seen[key], zombie) or Dead.gone(zombie) then return end
    Dead.seen[key] = zombie
    local d = { a = zombie, key = key, at = os.clock(), step = 0, how = "", next = 0 }
    zombie["IsDead?"] = true
    pcall(function() zombie.CharacterMovement:DisableMovement() end)
    Ragdoll(zombie, d)
    Dead.list[#Dead.list + 1] = d
    if #Dead.list > 80 then table.remove(Dead.list, 1) end
end

local function Standing(z)
    local h = HeadHeight(z)
    return not Fallen(z.Mesh) and (not h or h > 35)
end

-- O corpo do zumbi morto pode perder fisica/visibilidade sozinho (o jogo limpa o ator
-- quando a animacao de morte termina). Por isso ele fica nesta lista por ate 5 minutos:
-- nos primeiros 20 s o ajuste e refeito 10 vezes por segundo; depois, 1 vez por segundo.
local BODY_KEEP = 300   -- segundos em que o corpo do zumbi continua sendo mantido neste PC

local function WatchBodies()
    if #Dead.list == 0 then return end
    local keep, now = {}, os.clock()
    for _, d in ipairs(Dead.list) do
        local z, alive, age = d.a, not Dead.gone(d.a), now - d.at
        if Dead.skip[d.key] then
            -- o corpo do jogo foi trocado pelo corpo reserva (Dead.watch)
        elseif alive and age < BODY_KEEP then
            if now >= (d.next or 0) then
                d.next = now + (age < 20 and 0.1 or 1)
                Ragdoll(z, d)                                    -- mostra, religa colisao e fisica
                if d.step == 0 and age >= 0.3 then
                    d.step = 1
                    if Standing(z) then d.how = d.how .. " fisica" else d.how = d.how .. " deitado" end
                elseif d.step == 1 and age >= 1.2 then
                    d.step = 2
                    if Standing(z) then                          -- ultimo recurso: deita o corpo a forca
                        d.how = d.how .. " forcado"
                        pcall(function()
                            z.Mesh.bPauseAnims = true
                            z.Mesh:K2_AddLocalRotation({ Pitch = 0, Yaw = 0, Roll = 90 }, false, {}, true)
                            z.Mesh:K2_AddRelativeLocation({ X = 0, Y = 0, Z = 12 }, false, {}, true)
                        end)
                    end
                end
                if not d.logged and age >= 2 then
                    d.logged = true
                    if Dead.lines < 8 then
                        Dead.lines = Dead.lines + 1
                        Log("Zumbi morto neste PC (caiu por:" .. tostring(d.how) .. "): " .. Body(z)
                            .. (d.err and (" erro=" .. tostring(d.err):sub(1, 120)) or ""))
                    end
                end
            end
            keep[#keep + 1] = d
        else
            if not alive then Dead.seen[d.key] = nil end     -- libera o endereco para outro zumbi
            if Dead.lines < 12 then
                Dead.lines = Dead.lines + 1
                Log("Zumbi morto neste PC (" .. (alive and string.format("saiu da manutencao em %.0f s", age) or "sumiu")
                    .. ", caiu por:" .. tostring(d.how) .. "): " .. (alive and Body(z) or "-")
                    .. (alive and d.err and (" erro=" .. tostring(d.err):sub(1, 120)) or ""))
            end
        end
    end
    Dead.list = keep
end

-- O corpo que o host mandou: se o zumbi deste PC nao cair direito (ou for apagado), o mod
-- poe no lugar um corpo com o MESMO modelo e a mesma roupa, que cai com a fisica do jogo.
Dead.tag = "MPFIXB|"
function Dead.mail(text)
    local id, x, y, z, yaw, mesh, mats = text:match("^(%d+)|(-?%d+),(-?%d+),(-?%d+),(-?%d+)|(/Game/[^|]+)|(.*)$")
    if not id or #Dead.bodies > 40 then return end
    Dead.bodies[#Dead.bodies + 1] = { id = id, X = tonumber(x), Y = tonumber(y), Z = tonumber(z), yaw = tonumber(yaw), mesh = mesh, mats = mats, at = os.clock() }
end

function Dead.asset(path)
    local o = StaticFindObject(path)
    if not Valid(o) then pcall(function() LoadAsset(path) end); o = StaticFindObject(path) end
    return Valid(o) and o or nil
end

function Dead.standIn(b, me)
    local asset, class = Dead.asset(b.mesh), StaticFindObject("/Script/Engine.SkeletalMeshActor")
    if not asset or not Valid(class) then return nil, "modelo nao encontrado" end
    local a = me:GetWorld():SpawnActor(class, { X = b.X, Y = b.Y, Z = b.Z + 5 }, { Pitch = 0, Yaw = b.yaw, Roll = 0 })
    if not Valid(a) then return nil, "nao criou" end
    local c = a.SkeletalMeshComponent
    c:SetSkeletalMeshAsset(asset)
    local slot = 0
    for path in (b.mats .. ","):gmatch("([^,]*),") do
        local m = path ~= "" and Dead.asset(path)
        if m then c:SetMaterial(slot, m) end
        slot = slot + 1
    end
    c:SetCollisionProfileName(FName("Ragdoll"), true)
    c:SetCollisionEnabled(3)
    c:SetCollisionResponseToChannel(0, 2)                -- para no chao
    c:SetCollisionResponseToChannel(1, 2)
    c:SetCollisionResponseToChannel(2, 0)                -- pessoas atravessam
    c:SetAllBodiesSimulatePhysics(true)
    c:SetSimulatePhysics(true)
    a:SetLifeSpan(120)
    return a, Fallen(c) and "caindo" or "SEM FISICA"
end

function Dead.watch(me)
    if #Dead.bodies == 0 or not Valid(me) then return end
    local keep, now = {}, os.clock()
    for _, b in ipairs(Dead.bodies) do
        local age = now - b.at
        if age < 0.6 then keep[#keep + 1] = b
        else
            local z = b.real
            if not z then
                z = Herd.bound[b.id]
                if Dead.gone(z) then
                    z = nil
                    for _, a in ipairs(FindAllOf(ZOMBIE) or {}) do
                        if not Dead.gone(a) and a["IsDead?"] == true and Dist2(a:K2_GetActorLocation(), b.X, b.Y, b.Z) < 300 ^ 2 then z = a; break end
                    end
                end
                b.real = z
            end
            local good = false
            if z and not Dead.gone(z) then
                pcall(function()
                    local l = z.Mesh:K2_GetComponentLocation()
                    good = Fallen(z.Mesh) and Valid(z.Mesh:GetSkeletalMeshAsset()) and l.Z > b.Z - 400
                end)
            end
            if good then
                if age < 25 then keep[#keep + 1] = b end   -- caiu sozinho; so vigia para nao sumir
                if not b.told and Dead.stand < 12 then b.told, Dead.stand = true, Dead.stand + 1; Log("Corpo do zumbi: o do jogo caiu certo") end
            else
                if z and not Dead.gone(z) then
                    Dead.skip[Addr(z)] = true
                    pcall(function() z:SetActorHiddenInGame(true) end)
                    pcall(function() z.Mesh:SetVisibility(false, true) end)
                end
                local ok, a, how = pcall(Dead.standIn, b, me)
                if Dead.stand < 12 then
                    Dead.stand = Dead.stand + 1
                    Log("Corpo do zumbi: posto pelo mod (" .. (ok and tostring(how) or "ERRO " .. tostring(a):sub(-150)) .. ") | o do jogo: "
                        .. (z and Body(z) or "nao existe neste PC"))
                end
            end
        end
    end
    Dead.bodies = keep
end

-- Host: zumbi morto para onde morreu. O corpo sem colisao caia pelo chao (15 m em 3 s) e
-- levava junto o que o amigo recebe: o zumbi dele afundava e o loot nascia debaixo da terra.
local Grave = { done = {}, spot = {}, n = 0 }
function Grave.material(m)
    for _ = 1, 4 do
        if not Valid(m) then return "" end
        local path = m:GetFullName():match("(/Game/[^%s:]+)$")
        if path then return path end
        m = m.Parent
    end
    return ""
end

function Grave.bury(z, remote)
    local key = Addr(z)
    if Same(Grave.done[key], z) then
        if z.CharacterMovement.MovementMode ~= 0 then z.CharacterMovement:DisableMovement() end
        return
    end
    Grave.done[key] = z
    local l, m = z:K2_GetActorLocation(), z.Mesh:K2_GetComponentLocation()
    if l.Z < m.Z - 150 then l = { X = m.X, Y = m.Y, Z = m.Z + 60 }; z:K2_SetActorLocation(l, false, {}, true) end
    Grave.spot[key] = { X = l.X, Y = l.Y, Z = l.Z }
    pcall(function() z.CharacterMovement:StopMovementImmediately() end)
    z.CharacterMovement:DisableMovement()
    pcall(function() z.bAlwaysRelevant = true; z:SetNetDormancy(0); z:ForceNetUpdate() end)
    local asset = z.Mesh:GetSkeletalMeshAsset()
    local mesh = Valid(asset) and asset:GetFullName():match("(/Game/%S+)$")
    if not mesh then return end
    local mats = {}
    pcall(function() z.Mesh.OverrideMaterials:ForEach(function(i, e) if i <= 5 then mats[i] = Grave.material(e:get()) end end) end)
    if not Herd.id[key] then Herd.last = Herd.last + 1; Herd.id[key] = Herd.last end
    local text = string.format("%s%d|%d,%d,%d,%d|%s|%s", Dead.tag, Herd.id[key], math.floor(m.X), math.floor(m.Y), math.floor(m.Z),
        math.floor(z.Mesh:K2_GetComponentRotation().Yaw), mesh, table.concat(mats, ","))
    for _, pc in ipairs(remote) do pc:ClientMessage(text, FName("Event"), 0.0) end
end

-- Host: anota como fica um zumbi morto de verdade, para comparar com o PC do amigo.
local Model = { lines = 0, seen = {} }
local function NoteBody(z, key, hp)
    if hp > 0 or Model.lines >= 4 then return end
    local at = Model.seen[key]
    if not at then Model.seen[key] = os.clock()
    elseif at > 0 and os.clock() - at > 3 then
        Model.seen[key], Model.lines = -1, Model.lines + 1
        Log("Zumbi morto no host: " .. Body(z))
    end
end

local function DeadHere(self)
    if lastRole ~= "cliente" then return false end
    local z = self:get()
    return Valid(z) and z["IsDead?"] == true and z["Looted?"] ~= true
end

local function ShowZombieLife(hp, max)
    local hud = Obj(Mail.pc, "MyHUD")
    local bar = hud and Obj(hud, "EnemyHealthBarUI")
    if not bar then return end
    bar:UpdateHealth(hp + 0.0, max + 0.0)
    if hp < max and (Mail.bars or 0) < 8 then
        Mail.bars = (Mail.bars or 0) + 1
        Log(string.format("Barra do zumbi na mira: %d de %d", hp, max))
    end
end

local function ApplyZombieLife(text)
    local list, taken
    for id, x, y, z, hp, max in text:gmatch("(%d+),(-?%d+),(-?%d+),(-?%d+),(-?%d+),(-?%d+)") do
        x, y, z, hp, max = tonumber(x), tonumber(y), tonumber(z), tonumber(hp), tonumber(max)
        local zombie = Herd.bound[id]
        if Dead.gone(zombie) or Dist2(zombie:K2_GetActorLocation(), x, y, z) > 800 ^ 2 then
            Herd.bound[id], zombie = nil, nil
            if not list then
                list, taken = FindAllOf(ZOMBIE) or {}, {}
                for _, a in pairs(Herd.bound) do taken[Addr(a)] = true end
            end
            local near = 300 ^ 2
            for _, a in ipairs(list) do
                if not Dead.gone(a) and not taken[Addr(a)] then
                    local d = Dist2(a:K2_GetActorLocation(), x, y, z)
                    if d < near then zombie, near = a, d end
                end
            end
            if zombie then Herd.bound[id] = zombie; taken[Addr(zombie)] = true end
        end
        local dmg = zombie and Obj(zombie, "DamageComponent")
        if dmg then
            dmg.CurrentHealth, dmg.MaxHealth = hp + 0.0, max + 0.0
            if hp <= 0 and max > 0 then Try("Morte do zumbi", function() KillHere(zombie) end) end
            if Aim.zombie == Addr(zombie) and os.clock() - Aim.at < 3 and Aim.shown ~= hp then
                Aim.shown = hp
                ShowZombieLife(hp, max)
            end
        end
    end
    Try("Corpos", WatchBodies)
    if not Mail.zombies then Mail.zombies = true; Log("Recebendo a vida dos zumbis do host") end
end

------------------------------------------------------------------ GOLPES
-- So em quem entra. Antes de cada golpe o jogo pergunta a durabilidade da arma, mas a
-- lista de itens so existe no host: a resposta vinha zero ("pouca durabilidade") e o
-- golpe era cancelado. O desgaste de verdade continua sendo contado pelo host.
local JIG = "/Game/JigSInventory/Jigsaw/Components/BP_JigComponent.BP_JigComponent_C:"
local MELEE = "/Game/Inventory/Items/Pickups/Weapons/Melee/BP_MeleePickup.BP_MeleePickup_C:"
local Hits = { lines = 0 }

-- Host: o jogo treme a camera do jogador numero 1 (o host) quando QUALQUER um apanha.
-- Se quem apanhou foi outro, para a tremida no mesmo quadro.
local Shake = { mine = -10, lines = 0 }
local function OnHurt(self)
    if lastRole ~= "host" or not Valid(Hits.pc) then return end
    local pawn = self:get()
    if not IsPlayerCharacter(pawn) then return end
    if Same(pawn, Hits.me) then Shake.mine = os.clock(); return end
    if os.clock() - Shake.mine < 0.4 then return end          -- voce tambem apanhou: essa e sua
    local cam = Obj(Hits.pc, "PlayerCameraManager")
    if not cam then return end
    cam:StopAllCameraShakes(true)
    if Shake.lines < 1 then Shake.lines = 1; Log("Tremida da tela cortada: quem apanhou foi outro jogador") end
end

-- Rasgar roupa, encher garrafa, desmontar na bancada, abrir caixa: o jogo cria o item novo
-- so no PC de quem clicou, e o host (que manda nos itens) nunca fica sabendo. O amigo avisa
-- o host, e o host poe o item na mochila dele (ou no chao, se nao couber).
local MAIL_GIFT = "MPFIXI|"
local Gift = { out = {}, todo = {}, made = {}, lines = 0 }
local function GiftPath(id) return Valid(id) and id:GetFullName():match("(/Game/%S+)$") end

local function HookGifts()
    HookGame(JIG .. "JigTryAddItemSomewhere", "item criado", function(self, _, id, count, added)
        local path, owner = GiftPath(id:get()), self:get():GetOwner()
        if not path then return end
        if lastRole == "host" then Gift.made[Addr(owner) .. path] = os.clock(); return end
        if lastRole ~= "cliente" or not IsPlayerCharacter(owner) then return end
        local n, was = count:get(), added:get()
        if type(n) ~= "number" or n < 1 or #Gift.out > 30 then return end
        Gift.out[#Gift.out + 1] = path .. "|" .. math.floor(n)
        if was ~= true then added:set(true) end       -- o host entrega: o jogo pode gastar a roupa
        if Gift.lines < 15 then
            Gift.lines = Gift.lines + 1
            Log("Item criado neste PC, pedido ao host: " .. path:match("([^%.]+)$") .. " x" .. math.floor(n) .. " | aqui: " .. tostring(was))
        end
    end)
end

local function HookFight(role)
    HookGame("/Game/AI/Zombies/BP_MasterZombie.BP_MasterZombie_C:Death", "morte do zumbi", function(self)
        if lastRole ~= "host" then return end
        local _, remote = Controllers()
        if #remote > 0 then Grave.bury(self:get(), remote) end
    end)
    HookGame("/Game/AI/Zombies/BP_MasterZombie.BP_MasterZombie_C:OnRep_IsDead?", "aviso de morte", function(self)
        local z = self:get()
        if lastRole == "cliente" and z["IsDead?"] == true and #Dead.queue < 40 then Dead.queue[#Dead.queue + 1] = z end
    end)
    HookGifts()
    if role == "host" then
        for _, fn in ipairs({ "ReceiveAnyDamage", "Client_HitEffects", "Client_CameraShake" }) do
            HookGame("/Game/Blueprints/BP_PlayerCharacter.BP_PlayerCharacter_C:" .. fn, "tremida " .. fn, OnHurt)
        end
    end
    HookGame("/Game/AI/Zombies/BP_MasterZombie.BP_MasterZombie_C:AIHealthBarInfo", "zumbi na mira", function(self)
        if lastRole ~= "cliente" then return end
        local key = Addr(self:get())
        if Aim.zombie ~= key then Aim.zombie, Aim.shown = key, nil end
        Aim.at = os.clock()
    end)
    HookGame("/Game/AI/Zombies/BP_MasterZombie.BP_MasterZombie_C:JigCanInteract", "saque", function(self, result)
        if DeadHere(self) then
            result:set(true)
            if not Dead.told then Dead.told = true; Log("Saque liberado no corpo que esta na mira") end
        end
    end)
    HookGame("/Game/AI/Zombies/BP_MasterZombie.BP_MasterZombie_C:AI Can Interact?", "saque 2", function(self, result)
        if DeadHere(self) then result:set(true) end
    end)
    HookGame(JIG .. "GetDurability", "durabilidade", function(_, _, durability)
        if lastRole ~= "cliente" then return end
        local now = durability:get()
        if type(now) == "number" and now > 0 then return end
        durability:set(100.0)
        if not Hits.told then Hits.told = true; Log("Durabilidade vinha zerada neste PC; golpe liberado") end
    end)
    for _, part in ipairs({ "HitBody", "HitHead" }) do
        HookGame(MELEE .. part, "golpe " .. part, function(self, target)
            local weapon, zombie = self:get(), target:get()
            if not Valid(weapon) or not Valid(zombie) then return end
            if lastRole == "host" then
                local owner = weapon:GetOwner()
                if not Valid(owner) then return end
                if Hits.lines < 12 and not Same(owner, Hits.me) then
                    Hits.lines = Hits.lines + 1
                    Log("Golpe de " .. Name(owner) .. " contado no host: " .. part)
                end
            end
        end)
    end
end

------------------------------------------------------------------ ACESSORIOS
-- Oculos, mascara, chapeu, mochila: presos ao boneco com um ajuste de posicao que so o
-- host faz certo. Ele manda o encaixe de cada tipo, e o PC do amigo confere e corrige.
-- "classe|parte|soquete|x,y,z|inclina,gira,rola|sx,sy,sz"
local MAIL_FIT = "MPFIXA|"
local Fit = { lines = 0, same = {} }

local function Worn(pawn, each)
    local list = {}
    pawn:GetAttachedActors(list, true, false)
    for _, item in ipairs(list) do
        local a = item
        pcall(function() a = item:get() end)
        local class = Valid(a) and a:GetClass():GetFullName() or ""
        if class:find("/Equipment/", 1, true) then
            local root = a:K2_GetRootComponent()
            local parent = Valid(root) and root:GetAttachParent() or nil
            if Valid(parent) then each(class:match("([^%.]+)$"), root, parent, pawn) end
        end
    end
end

local function PartName(o) return o:GetFullName():match("([^%.:]+)$") end

local function ShareFit(pawns, remote)
    local sent, n = {}, 0
    for _, pawn in ipairs(pawns) do
        if IsPlayerCharacter(pawn) and not IsDead(pawn) then
            Worn(pawn, function(class, root, parent)
                if sent[class] or n >= 20 then return end
                sent[class], n = true, n + 1
                local l, r, k = root.RelativeLocation, root.RelativeRotation, root.RelativeScale3D
                local text = string.format("%s%s|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%.3f,%.3f,%.3f", MAIL_FIT, class, PartName(parent),
                    root:GetAttachSocketName():ToString(), l.X, l.Y, l.Z, r.Pitch, r.Yaw, r.Roll, k.X, k.Y, k.Z)
                for _, pc in ipairs(remote) do pc:ClientMessage(text, FName("Event"), 0.0) end
            end)
        end
    end
end

local function Trio(text)
    local a, b, c = text:match("^([^,]+),([^,]+),([^,]+)$")
    return tonumber(a), tonumber(b), tonumber(c)
end
local function Turn(a, b) return math.abs((a - b + 180) % 360 - 180) end

local function ApplyFit(text)
    local class, part, socket, loc, rot, size = text:match("^([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
    if not class then return end
    local x, y, z = Trio(loc)
    local p, w, r = Trio(rot)
    local sx, sy, sz = Trio(size)
    if not (x and y and z and p and w and r and sx and sy and sz) then return end
    for _, pawn in ipairs(FindAllOf("BP_PlayerCharacter_C") or {}) do
        if IsPlayerCharacter(pawn) then
            Worn(pawn, function(mine, root, parent)
                if mine ~= class then return end
                local l, t, k = root.RelativeLocation, root.RelativeRotation, root.RelativeScale3D
                local mySocket, myPart = root:GetAttachSocketName():ToString(), PartName(parent)
                local moved = math.max(math.abs(l.X - x), math.abs(l.Y - y), math.abs(l.Z - z))
                local turned = math.max(Turn(t.Pitch, p), Turn(t.Yaw, w), Turn(t.Roll, r))
                local wrongPlace = mySocket ~= socket or myPart ~= part
                if not wrongPlace and moved < 0.2 and turned < 1 and math.abs(k.X - sx) < 0.02 then
                    if not Fit.same[class] and Fit.lines < 15 then
                        Fit.same[class], Fit.lines = true, Fit.lines + 1
                        Log("Acessorio certo: " .. class .. " em " .. part .. "/" .. socket)
                    end
                    return
                end
                if Fit.lines < 15 then
                    Fit.lines = Fit.lines + 1
                    Log(string.format("Acessorio corrigido: %s | aqui %s/%s %.1f,%.1f,%.1f giro %.0f,%.0f,%.0f | host %s/%s %s giro %s", class,
                        myPart, mySocket, l.X, l.Y, l.Z, t.Pitch, t.Yaw, t.Roll, part, socket, loc, rot))
                end
                if wrongPlace then
                    local target = myPart == part and parent or (part == "CharacterMesh0" and Obj(pawn, "Mesh")) or Obj(pawn, part)
                    if target then root:K2_AttachToComponent(target, FName(socket), 0, 0, 0, false) end
                end
                root:K2_SetRelativeLocationAndRotation({ X = x, Y = y, Z = z }, { Pitch = p, Yaw = w, Roll = r }, false, {}, true)
                root:SetRelativeScale3D({ X = sx, Y = sy, Z = sz })
            end)
        end
    end
end

local OnKeepDown, OnKeepUp     -- preenchidos na secao ITENS DOS AMIGOS (o AppData de cada um)

local function HookMail(role)
    if Mail.role == role then return end
    Mail.role = role
    if role == "host" and not Mail.up then
        Mail.up = true
        RegisterHook("/Script/Engine.PlayerController:ServerExecRPC", function(self, msg)
            pcall(function()
                local text = msg:get():ToString()
                if lastRole ~= "host" then return end
                Mail.heard[Addr(self:get())] = os.clock()
                if text:sub(1, #MAIL_SPEED) == MAIL_SPEED then
                    -- o host calcula o boneco do amigo com a MESMA velocidade do PC dele
                    local speed = tonumber(text:sub(#MAIL_SPEED + 1))
                    local pawn = PawnOf(self:get())
                    local move = IsPlayerCharacter(pawn) and not IsDead(pawn) and Obj(pawn, "CharacterMovement")
                    if move and speed and speed >= 0 and speed <= 1500 and math.abs(move.MaxWalkSpeed - speed) > 1 then
                        if (Mail.speeds or 0) < 12 then
                            Mail.speeds = (Mail.speeds or 0) + 1
                            Log(string.format("Velocidade de %s igualada: %.0f -> %.0f", Name(pawn), move.MaxWalkSpeed, speed))
                        end
                        move.MaxWalkSpeed = speed + 0.0
                    end
                    return
                elseif text:sub(1, 7) == "MPFIXN|" then
                    local name = text:sub(8, 31):gsub("[^%w_%-]", "")
                    if name ~= "" then Mail.names[Addr(self:get())] = name end
                    return
                elseif text:sub(1, #MAIL_GIFT) == MAIL_GIFT then
                    local path, count = text:sub(#MAIL_GIFT + 1):match("^(/Game/[^|]+)|(%d+)$")
                    count = tonumber(count)
                    if path and count >= 1 and count <= 200 and #Gift.todo < 40 then
                        Gift.todo[#Gift.todo + 1] = { pc = self:get(), path = path, count = count, at = os.clock() }
                    end
                    return
                elseif text:sub(1, #MAIL_VERSION) == MAIL_VERSION then
                    local v = text:sub(#MAIL_VERSION + 1, #MAIL_VERSION + 8):gsub("[^%d%.]", "")
                    local key = Addr(self:get())
                    if Mail.version[key] ~= v then
                        Mail.version[key] = v
                        Log(Name(self:get()) .. " esta com o mod v" .. v
                            .. (v == VERSION and " (igual ao host)" or " - DIFERENTE do host (v" .. VERSION .. "): rode o atualizar.bat"))
                    end
                    return
                elseif text:sub(1, 7) == "MPFIXP|" then
                    if Mail.progUp then Mail.progUp(self:get(), text:sub(8)) end
                    return
                elseif text:sub(1, #MAIL_UPLOAD) == MAIL_UPLOAD then
                    if OnKeepUp then OnKeepUp(Addr(self:get()), text:sub(#MAIL_UPLOAD + 1)) end
                    return
                end
                if Mail.lines >= 900 or text:sub(1, #MAIL_UP) ~= MAIL_UP then return end
                Mail.lines = Mail.lines + 1
                Log("[amigo " .. Name(self:get()):match("%d*$") .. "] " .. text:sub(#MAIL_UP + 1, 260):gsub("%c", " "))
            end)
        end)
    elseif role == "cliente" and not Mail.down then
        Mail.down = true
        RegisterHook("/Script/Engine.PlayerController:ClientMessage", function(self, msg)
            local ok, err = pcall(function()
                local text = msg:get():ToString()
                if text:sub(1, #MAIL_FIT) == MAIL_FIT then
                    Try("Acessorio", function() ApplyFit(text:sub(#MAIL_FIT + 1)) end)
                    return
                end
                if text:sub(1, #MAIL_KEEP) == MAIL_KEEP then
                    if OnKeepDown then OnKeepDown(text:sub(#MAIL_KEEP + 1)) end
                    return
                end
                if text:sub(1, 7) == "MPFIXP|" then
                    if Mail.progDown then Mail.progDown(text:sub(8)) end
                    return
                end
                if text:sub(1, #Dead.tag) == Dead.tag then Dead.mail(text:sub(#Dead.tag + 1)); return end
                if text:sub(1, #MAIL_DOWN) ~= MAIL_DOWN then return end
                Mail.pc = self:get()
                ApplyZombieLife(text:sub(#MAIL_DOWN + 1))
            end)
            if not ok and not Mail.failed then Mail.failed = true; Log("ERRO Vida dos zumbis: " .. tostring(err)) end
        end)
    end
end

-- Amigo: avisa o host na hora em que a velocidade muda, e confirma a cada segundo.
local function SendSpeed(pc)
    if Outbox.sent >= 1000 then return end
    -- nome do PC: e por ele que o host acha os itens guardados deste amigo
    if Mail.namedFor ~= Addr(pc) then Mail.namedFor, Mail.named, Mail.namedAt = Addr(pc), 0, -10 end
    if Mail.named < 4 and os.clock() - Mail.namedAt > 2 then
        Mail.named, Mail.namedAt = Mail.named + 1, os.clock()
        pc:ServerExecRPC("MPFIXN|" .. tostring(os.getenv("COMPUTERNAME") or ""):sub(1, 24))
    end
    while #Gift.out > 0 do pc:ServerExecRPC(MAIL_GIFT .. table.remove(Gift.out, 1)) end
    local pawn = PawnOf(pc)
    local move = IsPlayerCharacter(pawn) and Obj(pawn, "CharacterMovement")
    local now, speed = os.clock(), move and math.floor(move.MaxWalkSpeed + 0.5) or -1   -- -1 = "estou aqui, sem boneco"
    if speed ~= Mail.lastSpeed or now - (Mail.speedAt or 0) >= 1 then
        Mail.lastSpeed, Mail.speedAt = speed, now
        pc:ServerExecRPC(MAIL_SPEED .. speed)
    end
end

local function SendMail(pc)
    if not Mail.hello or os.clock() - Mail.hello > 20 then
        Mail.hello = os.clock()
        pcall(function() pc:ServerExecRPC(MAIL_VERSION .. VERSION) end)
    end
    for _ = 1, 4 do
        if #Outbox == 0 or Outbox.sent >= 320 then return end
        Outbox.sent = Outbox.sent + 1
        local ok, err = pcall(function() pc:ServerExecRPC(MAIL_UP .. table.remove(Outbox, 1)) end)
        if not ok then
            Outbox.sent = 1000                       -- desiste: nada de repetir erro a cada segundo
            Log("AVISO: nao deu para mandar o relatorio ao host: " .. tostring(err))
        end
    end
end

-- Host, 4 vezes por segundo: primeiro os zumbis cuja vida mudou, depois o resto em rodizio.
local function ShareZombies(remote)
    local out, seen, rest, buried = {}, {}, {}, 0
    local function add(e)
        if not Herd.id[e.key] then Herd.last = Herd.last + 1; Herd.id[e.key] = Herd.last end
        local l = e.a:K2_GetActorLocation()
        out[#out + 1] = string.format("%d,%d,%d,%d,%d,%d", Herd.id[e.key], math.floor(l.X), math.floor(l.Y), math.floor(l.Z), e.hp, e.max)
        seen[e.key] = e.hp
    end
    for _, a in ipairs(FindAllOf(ZOMBIE) or {}) do
        local dmg = Valid(a) and Obj(a, "DamageComponent")
        if dmg then
            local e = { a = a, key = Addr(a), hp = math.floor(dmg.CurrentHealth + 0.5), max = math.floor(dmg.MaxHealth + 0.5) }
            NoteBody(a, e.key, e.hp)
            if e.hp > 0 then Grave.done[e.key] = nil
            elseif Same(Grave.done[e.key], a) or buried < 4 then buried = buried + 1; Try("Corpo do zumbi", function() Grave.bury(a, remote) end) end
            if Herd.hp[e.key] ~= e.hp and #out < 12 then add(e)
            else seen[e.key] = Herd.hp[e.key]; rest[#rest + 1] = e end
        end
    end
    for _ = 1, math.min(#rest, 12 - #out) do
        Herd.turn = (Herd.turn or 0) % #rest + 1
        add(rest[Herd.turn])
    end
    for key in pairs(Herd.id) do if seen[key] == nil then Herd.id[key] = nil end end
    Herd.hp = seen
    if #out == 0 then return end
    local text = MAIL_DOWN .. table.concat(out, ";")
    for _, pc in ipairs(remote) do pc:ClientMessage(text, FName("Event"), 0.0) end
end

------------------------------------------------------------------ ITENS DOS AMIGOS
-- O save do jogo so guarda o host. Aqui, os itens de cada amigo ficam num texto ao lado do
-- mod ("amigo_NOMEDOPC.txt"), e nada do save do jogo e tocado.
-- Linha: item|quantidade|durabilidade|maxima|lugar   (lugar "-" = dentro de outro item)
local Keep = { name = Mail.names, hold = {}, last = {}, told = {}, uploaded = {}, out = {}, serial = 0 }
local modDir = (debug.getinfo(1, "S").source or ""):match("^@?(.*[\\/])[Ss]cripts[\\/]") or "Mods\\MPFix\\"
local C_ITEMS, C_UID = "ContainerItems_16_16E3D87B4C0AC5D6C9C861B96B5ABA8B", "ReplicationUID_23_EB27D09649B6E02591DCA98708B06332"
local I_ID, I_COUNT = "ItemID_28_01CA27D84AF7D1014D9E2E83894C1848", "Count_8_DD79AF2A46126A338C8DCCB4616D91CD"
Keep.info = "ItemInfo_25_937A083B4BD3D9B590E0A69C76A4F6F7"      -- os dados do item ficam DENTRO deste campo
local I_DUR, S_NAME = "Durability_22_A3557C454274D193D47AB9B71FB0C0CA", "ContainerName_13_2E875F304DF2B4B31A44F98C299C3982"

local function KeepPath(name, old) return modDir .. "amigo_" .. name .. (old and "_anterior" or "") .. ".txt" end
local function Guid(g) return string.format("%s-%s-%s-%s", tostring(g.A), tostring(g.B), tostring(g.C), tostring(g.D)) end

local function EachItem(pawn, each)
    local jig = Obj(pawn, "BP_JigMultiplayer")
    if not jig then return end
    local names, order = {}, {}
    jig.ContainersSettings:ForEach(function(i, e) order[i] = e:get()[S_NAME]:ToString() end)
    jig.MainContainersIDs:ForEach(function(i, e) names[Guid(e:get())] = order[i] end)
    jig.MainJigContainers:ForEach(function(_, e)
        local c = e:get()
        local where = names[Guid(c[C_UID])] or "-"
        c[C_ITEMS]:ForEach(function(_, i)
            local item = i:get()[Keep.info]
            local id = item[I_ID]
            local path = Valid(id) and id:GetFullName():match("(/Game/%S+)$")
            if path then each(path, item, where) end
        end)
    end)
end

local function ReadItems(pawn)
    local list = {}
    EachItem(pawn, function(path, item, where)
        list[#list + 1] = string.format("%s|%d|%.2f|%.2f|%s", path, item[I_COUNT], item[I_DUR].X, item[I_DUR].Y, where)
    end)
    return list
end

local function KeepItems(key, pawn, st, pc)
    local name, now = Keep.name[key], os.clock()
    if not name or Keep.hold[name] or st.later or not st.acked or now - st.readyAt < 10 then return end
    if now - (Mail.heard[key] or -100) > 5 or now - (st.keptAt or -100) < 5 then return end
    st.keptAt = now
    local list = ReadItems(pawn)
    if #list == 0 then return end
    local text = table.concat(list, "\n")
    if Keep.last[name] == text then return end
    local f, err = io.open(KeepPath(name), "w")
    if not f then
        if not Keep.told.write then Keep.told.write = true; Log("AVISO: nao consegui gravar os itens de " .. name .. ": " .. tostring(err)) end
        return
    end
    f:write(text, "\n")
    f:close()
    Keep.last[name] = text
    if pc then Keep.queue(pc, text) end                 -- copia no AppData do proprio amigo
    if not Keep.told[name] then
        Keep.told[name] = true
        local short = {}
        for i = 1, math.min(#list, 14) do
            local path, count, dur, _, where = list[i]:match("^(.-)|(.-)|(.-)|(.-)|(.*)$")
            short[#short + 1] = string.format("%s x%s d%s em %s", path:match("([^%.]+)$"), count, dur, where)
        end
        Log(string.format("Itens de %s guardados: %d (%s)", name, #list, table.concat(short, "; ")))
    end
end

local function MoveOld(name)
    os.remove(KeepPath(name, true))
    os.rename(KeepPath(name), KeepPath(name, true))
    Keep.last[name] = nil
end

local function ParseItems(text)
    local list = {}
    for line in (text or ""):gmatch("[^\r\n]+") do
        local path, count, dur, max, where = line:match("^(/Game/[^|]+)|(%d+)|([%d%.%-]+)|([%d%.%-]+)|([^|]+)$")
        if path then list[#list + 1] = { path = path, count = tonumber(count), dur = tonumber(dur), max = tonumber(max), where = where } end
    end
    return #list > 0 and list or nil
end

local function LoadItems(key)
    local name = Keep.name[key]
    local f = name and io.open(KeepPath(name), "r")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    return ParseItems(text)
end

-- No PC de quem entra, o mesmo retrato dos itens fica no AppData Local do jogo
-- (%LOCALAPPDATA%\SurrounDead\Saved\MPFix_personagem.txt): assim o personagem
-- acompanha o amigo mesmo quando outro amigo hospeda ou a pasta do mod no host some.
-- O host manda o retrato em pedacos por ClientMessage; o amigo devolve em pedacos
-- por ServerExecRPC quando entra, para um host sem o arquivo dele poder devolver.
local LocalSave = { text = nil, ready = false, told = false, uploadedFor = nil, down = nil }

Keep.appPath = function()
    local base = os.getenv("LOCALAPPDATA")
    if not base or base == "" then return modDir .. "MPFix_personagem.txt" end
    return base .. "\\SurrounDead\\Saved\\MPFix_personagem.txt"
end

Keep.split = function(text)
    local records, chunks, cur = 0, {}, ""
    for line in (text or ""):gmatch("[^\r\n]+") do
        records = records + 1
        if cur ~= "" and #cur + #line + 1 > 300 then chunks[#chunks + 1] = cur; cur = "" end
        cur = cur == "" and line or (cur .. ";" .. line)
    end
    if cur ~= "" then chunks[#chunks + 1] = cur end
    return chunks, records
end

-- Host -> amigo: enfileira o retrato atual (ou "clear", quando o personagem morreu).
Keep.queue = function(pc, text)
    if not Valid(pc) then return end
    local at = Addr(pc)
    for i = #Keep.out, 1, -1 do
        if Keep.out[i].at == at then table.remove(Keep.out, i) end
    end
    if not text or text == "" then
        Keep.out[#Keep.out + 1] = { at = at, pc = pc, msg = MAIL_KEEP .. "clear" }
        return
    end
    local chunks = Keep.split(text)
    Keep.serial = Keep.serial + 1
    local id = tostring(Keep.serial)
    for i, ch in ipairs(chunks) do
        Keep.out[#Keep.out + 1] = { at = at, pc = pc, msg = MAIL_KEEP .. id .. "|" .. i .. "|" .. #chunks .. "|" .. ch }
    end
end

-- Host: alguns pedacos por checagem, para nao pesar a rede de uma vez.
Keep.flush = function()
    for _ = 1, 8 do
        local e = Keep.out[1]
        if not e then return end
        table.remove(Keep.out, 1)
        if Valid(e.pc) then
            local ok, err = pcall(function() e.pc:ClientMessage(e.msg, FName("Event"), 0.0) end)
            if not ok and not Keep.warned then Keep.warned = true; Log("AVISO: nao consegui mandar os itens para o AppData do amigo: " .. tostring(err)) end
        end
    end
end

-- Amigo: recebe o retrato do host e grava no proprio AppData.
Keep.receive = function(payload)
    if payload == "clear" then
        LocalSave.text, LocalSave.down = nil, nil
        pcall(function() os.remove(Keep.appPath()) end)
        if not LocalSave.cleared then LocalSave.cleared = true; Log("Personagem do AppData apagado (morreu)") end
        return
    end
    local id, seq, total, chunk = payload:match("^(%d+)|(%d+)|(%d+)|(.*)$")
    seq, total = tonumber(seq), tonumber(total)
    if not id or not seq or not total or total < 1 or total > 64 or seq < 1 or seq > total then return end
    local down = LocalSave.down
    if not down or down.id ~= id or down.total ~= total then
        down = { id = id, total = total, got = 0, parts = {} }
        LocalSave.down = down
    end
    if down.parts[seq] then return end
    down.parts[seq] = chunk
    down.got = down.got + 1
    if down.got < total then return end
    local records = {}
    for i = 1, total do
        for line in (down.parts[i] or ""):gmatch("[^;]+") do records[#records + 1] = line end
    end
    LocalSave.down = nil
    local text = table.concat(records, "\n")
    if text == "" then return end
    LocalSave.text, LocalSave.cleared = text, false
    local f, err = io.open(Keep.appPath(), "w")
    if not f then
        if not LocalSave.warned then LocalSave.warned = true; Log("AVISO: nao consegui salvar o personagem no AppData: " .. tostring(err)) end
        return
    end
    f:write(text, "\n")
    f:close()
    if not LocalSave.told then
        LocalSave.told = true
        Log("Personagem guardado no AppData (" .. #records .. " itens): " .. Keep.appPath())
    end
end

-- Amigo -> host: quando conecta, manda o retrato do proprio AppData para o host
-- devolver caso a pasta do mod no host nao tenha o arquivo dele (host novo, por exemplo).
Keep.upload = function(pc)
    if not Valid(pc) then return end
    local at = Addr(pc)
    if LocalSave.uploadedFor ~= at then
        LocalSave.uploadedFor, LocalSave.uploadLeft = at, 3      -- manda 3 vezes: se um pedaco falhar, o host remonta
    end
    if (LocalSave.uploadLeft or 0) <= 0 then return end
    LocalSave.uploadLeft = LocalSave.uploadLeft - 1
    if not LocalSave.ready then
        LocalSave.ready = true
        local f = io.open(Keep.appPath(), "r")
        if f then
            LocalSave.text = (f:read("*a") or ""):gsub("\r\n", "\n")
            f:close()
            if LocalSave.text == "" then LocalSave.text = nil end
        end
    end
    local text = LocalSave.text
    if not text or text == "" then LocalSave.uploadLeft = 0; return end
    local chunks, count = Keep.split(text)
    for i, ch in ipairs(chunks) do
        pc:ServerExecRPC(MAIL_UPLOAD .. "1|" .. i .. "|" .. #chunks .. "|" .. ch)
    end
    if not LocalSave.sentLog then LocalSave.sentLog = true; Log("Itens do AppData enviados ao host: " .. count .. " itens") end
end

-- Host: remonta o retrato vindo do AppData do amigo e guarda pronto para quando ele nascer.
OnKeepUp = function(key, payload)
    local id, seq, total, chunk = payload:match("^(%d+)|(%d+)|(%d+)|(.*)$")
    seq, total = tonumber(seq), tonumber(total)
    if not id or not seq or not total or total < 1 or total > 64 or seq < 1 or seq > total then return end
    Keep.up = Keep.up or {}
    local u = Keep.up[key]
    if not u or u.id ~= id or u.total ~= total then
        u = { id = id, total = total, got = 0, parts = {} }
        Keep.up[key] = u
    end
    if u.parts[seq] then return end
    u.parts[seq] = chunk
    u.got = u.got + 1
    if u.got < total then return end
    local records = {}
    for i = 1, total do
        for line in (u.parts[i] or ""):gmatch("[^;]+") do records[#records + 1] = line end
    end
    Keep.up[key] = nil
    local list = ParseItems(table.concat(records, "\n"))
    if list then
        Keep.uploaded[key] = list
        if not Keep.toldUp then Keep.toldUp = true; Log("Itens do AppData de um amigo recebidos: " .. #list .. " itens") end
    end
end
OnKeepDown = Keep.receive

-- PROGRESSO: nivel, XP, habilidades, pontos e arvore. O jogo guarda isso no controle do
-- jogador, no PC de cada um; o host nao tem a conta certa do amigo. Por isso o amigo manda
-- a dele, o host grava ("amigo_NOMEDOPC_nivel.txt") e devolve quando ele entra de novo.
-- Ate a resposta do host chegar o amigo nao manda nada: assim o zero nunca apaga o que havia.
local Prog = { fields = {}, sent = {}, last = {}, told = {}, tries = 0 }
do
    local function add(comp, kind, ...) for _, f in ipairs({ ... }) do Prog.fields[#Prog.fields + 1] = { comp, f, kind } end end
    add("LevellingComponent", "i", "CurrentLevel")
    add("LevellingComponent", "d", "CurrentXP", "CurrentMaxXP", "CurrentPercentage")
    add("TechTreeComponent", "i", "SkillPoints", "CurrentPoints")
    for _, n in ipairs({ "Fitness", "Strength", "Toughness", "Sneaking", "FirstAid", "Marksmanship", "Reloading", "Thief", "Fishing", "Scavenging" }) do
        local own = n == "Toughness" and "Toughess" or n           -- o jogo escreveu errado este nome
        add("PassiveSkillsComponent", "d", "Current" .. own .. "XP", "Max" .. n .. "XP", "Current" .. own .. "Level", n .. "Percentage", n .. "Multiplier")
        add("PassiveSkillsComponent", "b", n .. "MultiplierUsed?")
    end
    add("PassiveSkillsComponent", "d", "StrengthSpeedMultiplier", "FitnessStaminaMultiplier", "FitnessStaminaRegainMultiplier", "FitnessSwimmingMultiplier")
end

-- Habilidades da arvore: { nome, o que o jogo usa para liberar, ja liberada }
function Prog.tree(pc)
    local out, tc = {}, Obj(pc, "TechTreeComponent")
    local tree = tc and Obj(tc, "TechnologyTree")
    if not tree then return out, tc end
    tree.TechNodes:ForEach(function(_, e)
        local node = e:get()
        local asset = Valid(node) and Obj(node, "TechnologyAsset")
        local name = asset and asset:GetFullName():match("([^%.:/]+)$")
        if name then out[#out + 1] = { name = name, asset = asset, on = tc:IsTechnologyUnlocked(asset) == true } end
    end)
    return out, tc
end

function Prog.read(pc)
    local v = {}
    for i, f in ipairs(Prog.fields) do
        local x = pc[f[1]][f[2]]
        if f[3] == "b" then v[i] = x and "1" or "0"
        else v[i] = string.format("%.3f", x):gsub("%.?0+$", "") end
    end
    local names = {}
    local ok, err = pcall(function() for _, t in ipairs(Prog.tree(pc)) do if t.on then names[#names + 1] = t.name end end end)
    if not ok and not Prog.treeErr then Prog.treeErr = true; Log("AVISO: arvore de habilidades nao lida: " .. tostring(err):sub(-150)) end
    return table.concat(v, ",") .. "|" .. table.concat(names, ",")
end

function Prog.parse(data)
    local nums, names = data:match("^([%d%.,%-]+)|([^|]*)$")
    local v = {}
    for x in (nums or ""):gmatch("[^,]+") do v[#v + 1] = tonumber(x) end
    if #v ~= #Prog.fields then return nil end
    return v, names
end

function Prog.text(v, names)
    local n = 0
    for _ in names:gmatch("[^,]+") do n = n + 1 end
    return string.format("nivel %d, XP %.0f de %.0f, pontos %d, habilidades da arvore %d", v[1], v[2], v[3], v[6], n)
end

function Prog.write(pc, v)
    for i, f in ipairs(Prog.fields) do
        local x = v[i]
        if f[3] == "b" then x = x == 1 elseif f[3] == "i" then x = math.floor(x) else x = x + 0.0 end
        pc[f[1]][f[2]] = x
    end
end

-- Escreve como o jogo faz ao abrir um save: valores, aviso de "carregado", valores de novo.
function Prog.apply(pc, data, here)
    local v, names = Prog.parse(data)
    if not v then return false end
    Prog.write(pc, v)
    if here then
        pcall(function() pc.LevellingComponent:ActorLoaded() end)
        pcall(function() pc.PassiveSkillsComponent:ComponentLoaded() end)
        local want = "," .. names .. ","
        local ok, err = pcall(function()
            local list, tc = Prog.tree(pc)
            for _, t in ipairs(list) do
                if not t.on and want:find("," .. t.name .. ",", 1, true) then tc:UnlockTechnology(t.asset) end
            end
        end)
        if not ok then Log("AVISO: arvore de habilidades nao voltou: " .. tostring(err):sub(-150)) end
        Prog.write(pc, v)
        pcall(function() pc.LevellingComponent:AddXP(0.0, {}, {}) end)     -- redesenha a barra de XP
    end
    return true, Prog.text(v, names)
end

function Prog.path(name, old) return modDir .. "amigo_" .. name .. "_nivel" .. (old and "_anterior" or "") .. ".txt" end
function Prog.mine() return (Keep.appPath():gsub("MPFix_personagem", "MPFix_nivel")) end
function Prog.load(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = (f:read("*a") or ""):match("[^\r\n]+")
    f:close()
    return text and Prog.parse(text) and text or nil
end
function Prog.save(path, data)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(data, "\n")
    f:close()
    return true
end

-- Host: "?" = o amigo entrou e quer o dele de volta; o resto e o progresso atual dele.
Mail.progUp = function(pc, data)
    local key = Addr(pc)
    local name = Keep.name[key]
    if not name then return end                             -- ainda nao disse quem e: ele pergunta de novo
    if data == "?" then
        local text = Prog.load(Prog.path(name))
        Prog.sent[key], Prog.last[name] = true, text
        pc:ClientMessage("MPFIXP|" .. (text or "nada"), FName("Event"), 0.0)
        if text then
            local ok, _, what = pcall(Prog.apply, pc, text, false)
            Log("Progresso devolvido a " .. name .. ": " .. tostring(ok and what or "?"))
        end
        return
    end
    if not Prog.sent[key] or Prog.last[name] == data then return end
    local v, names = Prog.parse(data)
    if not v then return end
    local old = Prog.last[name] and Prog.parse(Prog.last[name])
    if old and v[1] < old[1] then Prog.save(Prog.path(name, true), Prog.last[name]) end   -- nivel caiu: guarda o de antes
    if not Prog.save(Prog.path(name), data) then
        if not Prog.told.fail then Prog.told.fail = true; Log("AVISO: nao consegui gravar o progresso de " .. name) end
        return
    end
    Prog.last[name] = data
    if not old or old[1] ~= v[1] or not Prog.told[name] then
        Prog.told[name] = true
        Log("Progresso de " .. name .. " guardado: " .. Prog.text(v, names))
    end
end

-- Amigo: chegou a resposta do host. Host novo, sem o arquivo dele: usa a copia deste PC.
Mail.progDown = function(data)
    if Prog.ready or not Prog.pc or not Valid(Prog.pc) then return end
    Prog.ready = true
    if data == "nada" then data = Prog.load(Prog.mine()) end
    if not data then Log("Progresso: primeira vez neste host"); return end
    local ok, done, what = pcall(Prog.apply, Prog.pc, data, true)
    Log("Progresso de volta: " .. (ok and done and what or "ERRO " .. tostring(done):sub(-150)))
    if not ok then Prog.ready = "erro" end                  -- nao manda valores pela metade
end

function Prog.tick(pc)
    if not Same(Prog.pc, pc) then Prog.pc, Prog.ready, Prog.tries, Prog.at, Prog.now = pc, false, 0, os.clock() + 2, nil end
    local now = os.clock()
    if now < Prog.at or not IsPlayerCharacter(PawnOf(pc)) or not Obj(pc, "LevellingComponent") then return end
    if not Prog.ready then
        Prog.tries, Prog.at = Prog.tries + 1, now + (Prog.tries < 20 and 2 or 15)
        pc:ServerExecRPC("MPFIXP|?")
    elseif Prog.ready == true then
        Prog.at = now + 5
        local data = Prog.read(pc)
        if data ~= Prog.now then
            Prog.now = data
            pc:ServerExecRPC("MPFIXP|" .. data)
            Prog.save(Prog.mine(), data)
        end
    end
end
Mail.progTick = Prog.tick

-- Chama uma funcao do jogo cuja conta de parametros de saida nao aparece no despejo. Com a
-- conta errada o UE4SS recusa ANTES de executar, entao da para tentar a proxima.
local Fits = {}
local function CallFit(jig, fn, fixed, ...)
    local args, first = { ... }, nil
    for _, extra in ipairs(Fits[fn] and { Fits[fn] } or { 4, 5, 2, 3, 0, 1, 6 }) do
        for i = 1, extra do args[fixed + i] = {} end
        local ok, err = pcall(function() jig[fn](jig, table.unpack(args, 1, fixed + extra)) end)
        for i = 1, extra do args[fixed + i] = nil end
        if ok then Fits[fn] = extra; return end
        first = first or err
        if not tostring(err):lower():find("param", 1, true) then break end
    end
    error(first, 0)
end

local function FindAsset(path)
    local asset = StaticFindObject(path)
    if not Valid(asset) then pcall(function() LoadAsset(path) end); asset = StaticFindObject(path) end
    return Valid(asset) and asset or nil
end

-- Host: entrega o que os amigos criaram (roupa rasgada etc.), se o jogo ja nao entregou.
local function GiveGifts()
    while Gift.todo[1] and os.clock() - Gift.todo[1].at > 0.4 do
        local g = table.remove(Gift.todo, 1)
        local pawn = Valid(g.pc) and PawnOf(g.pc)
        local jig = IsPlayerCharacter(pawn) and not IsDead(pawn) and Obj(pawn, "BP_JigMultiplayer")
        if jig then
            local what, result = g.path:match("([^%.]+)$") .. " x" .. g.count, nil
            local asset = FindAsset(g.path)
            if (Gift.made[Addr(pawn) .. g.path] or -10) > g.at - 1.5 then result = "o jogo ja entregou"
            elseif not asset then result = "ERRO: item nao encontrado"
            else
                local ok, err = pcall(CallFit, jig, "AddNewItemSomewhere", 6, asset, g.count, nil, 0, true, FName("None"))
                result = ok and "entregue" or "ERRO: " .. tostring(err):sub(-140)
            end
            Gift.lines = Gift.lines + 1
            if Gift.lines < 40 then Log("Item criado por " .. Name(pawn) .. ": " .. what .. " | " .. result) end
        end
    end
end

-- Devolve antes de o amigo receber o personagem: o jogo manda tudo junto, como os itens iniciais.
function Keep.count(pawn)
    local n = 0
    EachItem(pawn, function(_, item) n = n + item[I_COUNT] end)
    return n
end

local function GiveItems(pawn, list)
    local jig = Obj(pawn, "BP_JigMultiplayer")
    if not jig then return 0 end
    local why, back, floor, lost, have = nil, 0, 0, {}, Keep.count(pawn)
    -- devolve quantos entraram de verdade (o jogo pode juntar numa pilha que ja existe)
    local function put(label, fn)
        local ok, err = pcall(fn)
        if not ok and not why then why = label .. ": " .. tostring(err):sub(-110) end
        local n = Keep.count(pawn)
        local got = math.max(0, n - have)
        have = n
        return got, ok
    end
    table.sort(list, function(a, b) return a.where ~= "-" and b.where == "-" end)   -- mochila antes do que vai dentro
    for _, it in ipairs(list) do
        local asset, left = FindAsset(it.path), it.count
        if asset then
            if it.where ~= "-" then
                left = left - put("no lugar", function() CallFit(jig, "AddItemToContainerByName", 6, FName(it.where), asset, left, true, nil, 0) end)
            end
            if left > 0 then
                left = left - put("solto", function() CallFit(jig, "AddNewItemSomewhere", 6, asset, left, nil, 0, false, FName("None")) end)
            end
            if left > 0 and back > 0 then                       -- nao coube: cai no chao, nao some
                local _, ok = put("no chao", function() CallFit(jig, "AddNewItemSomewhere", 6, asset, left, nil, 0, true, FName("None")) end)
                if ok then left = 0; floor = floor + 1 end
            end
        end
        if left < it.count then back = back + 1 end
        if left > 0 then lost[#lost + 1] = it.path:match("([^%.]+)$") end
    end
    local pending = {}
    for _, it in ipairs(list) do pending[#pending + 1] = it end
    EachItem(pawn, function(path, item)
        for i, it in ipairs(pending) do
            if it.path == path then
                pcall(function() item[I_DUR].X = it.dur end)
                table.remove(pending, i)
                return
            end
        end
    end)
    Log(string.format("Itens devolvidos: %d de %d%s%s%s", back, #list, floor > 0 and " | no chao: " .. floor or "",
        #lost > 0 and " | faltou: " .. table.concat(lost, ", "):sub(1, 150) or "", why and " | " .. why or ""))
    return back
end

------------------------------------------------------------------ MORTE
-- O jogo foi feito para um jogador: quando ALGUEM morre ou renasce, ele mexe em
-- GetPlayerController(0), que e sempre o jogador DESTE PC. Por isso quem esta vivo
-- travava, e o personagem novo de quem morreu ia parar na mao do host.
local Me = { dead = {} }   -- char: meu personagem | deaths: mortes ja vistas

local function CloseDeathScreens()
    local closed = false
    for _, class in ipairs({ "RespawnScreen_C", "ScreenPermadeath_C" }) do
        for _, w in ipairs(FindAllOf(class) or {}) do
            if Valid(w) and w:IsInViewport() then
                w:RemoveFromParent()
                closed = true
                Log("Tela fechada: " .. class)
            end
        end
    end
    return closed
end

local function CloseScreens(...)
    local closed = false
    for _, w in ipairs(FindAllOf("UserWidget") or {}) do
        if Valid(w) then
            local name = w:GetClass():GetFullName()
            for _, part in ipairs({ ... }) do
                if name:find(part, 1, true) and w:IsInViewport() then
                    w:RemoveFromParent()
                    closed = true
                    Log("Tela fechada: " .. (name:match("([^%.]+)$") or name))
                    break
                end
            end
        end
    end
    return closed
end

local function GameInput(pc)
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    lib:SetInputMode_GameOnly(pc, false)
    pc.bShowMouseCursor = false
end

local function Look(pc, pawn)
    if not Same(pc:GetViewTarget(), pawn) then
        pc:SetViewTargetWithBlend(pawn, 0, 0, 0, false)
        Log("Camera presa ao personagem")
    end
end

-- Devolve o controle a quem esta VIVO. Leve de proposito: roda no meio da luta.
local function Release(pc, pawn)
    Try("ResetIgnoreInputFlags", function() pc:ResetIgnoreInputFlags() end)
    Try("EnableInput", function() pawn:EnableInput(pc) end)
    Try("Movimento", function() FixMovement(pawn) end)
    Try("Camera", function() Look(pc, pawn) end)
end

-- Com o host morto, a morte ou volta de um amigo esconde o mouse dele. Mostra de novo.
local function DeathMouse(pc)
    for _, w in ipairs(FindAllOf("RespawnScreen_C") or {}) do
        if Valid(w) and w:IsInViewport() then
            if pc.bShowMouseCursor ~= true then
                Log("Mouse estava escondido na tela de morte; mostrando")
            end
            pc.bShowMouseCursor = true
            Static("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_UIOnlyEx(pc, w, 0, false)
            return true
        end
    end
end

-- Outro jogador morreu? Entao confere os meus controles por alguns segundos.
local function WatchDeaths(pc)
    local now, pawn = os.clock(), PawnOf(pc)
    Me.bodies = Me.bodies or {}
    local state = GS():GetGameState(Context())
    if not Valid(state) then return end
    state.PlayerArray:ForEach(function(_, item)
        local ps = item:get()
        if not Valid(ps) then return end
        local id, current = Addr(ps), Obj(ps, "PawnPrivate")
        -- guarda o ultimo corpo: o jogo solta ele logo que a pessoa morre
        if IsPlayerCharacter(current) then Me.bodies[id] = current end
        local c = Me.bodies[id]
        if not Valid(c) then return end
        local key = Addr(c)
        if not IsDead(c) then
            Me.dead[key] = nil
        elseif not Me.dead[key] then
            Me.dead[key] = true
            Me.deaths = (Me.deaths or 0) + 1
            if not Same(c, pawn) and not Same(c, Me.char) then
                Log("Outro jogador morreu: " .. Name(c))
                Me.otherDied = now
                Me.checks = { now + 2 }
            end
        end
    end)
    if Me.checks and Me.checks[1] and now >= Me.checks[1]
        and IsPlayerCharacter(pawn) and not IsDead(pawn) then
        table.remove(Me.checks, 1)
        Release(pc, pawn)
        if CloseDeathScreens() then GameInput(pc) end
    end
end

------------------------------------------------------------------ ROUPA E ARMA
-- O jogo avisa cada troca de roupa uma vez so (MC_AttachClothing). Quem entra depois
-- nunca recebe, e o dono as vezes recebe e nao aplica. O host guarda o ultimo aviso
-- de cada peca e repete; quem recebe confere se a peca foi mesmo vestida.
local WEAR_FN = "/Game/Blueprints/BP_PlayerCharacter.BP_PlayerCharacter_C:MC_AttachClothing"
local PARTS = {
    "MaleTorsoMesh_37_C39419A54F846168C8ACC7B8047249B8", "MaleArmsMesh_38_E3992D3D4D3FC15857DCCA96943DF404",
    "MaleBicepsMesh_58_A5C488CE417D90B275C89D85A579F848", "MaleHandsMesh_39_62A6D44C46074AB07761FD8486836B1E",
    "MaleLegsMesh_40_D743A1EA4C0458D9DB7686B580B34B55", "MaleLowerThighsMesh_60_1BB76DBD438060796E0670BACC379CFB",
    "MaleLowerLegsMesh_41_C71508734756C346F2E4E5B00E2D7D7A", "MaleFeetMesh_42_052101B64D2CB0C9572A4AAD3997D93B",
    "FemaleTorsoMesh_49_66B3BA484F8278F2133583B2677358EA", "FemaleArmsMesh_50_5D08A0FA4B92C459DDDD8E8043029F2F",
    "FemaleBicepsMesh_63_742947C24722CA2991518EA18DF1C2EC", "FemaleHandsMesh_51_994CCC674C6D50AFD49448941EA98F9F",
    "FemaleLegsMesh_52_7AE6631D44A06557F6DCB28A267ABCF0", "FemaleLowerThighsMesh_64_6FC37310431BCF7E935A9A80E8A8CEFD",
    "FemaleLowerLegsMesh_53_0981B7444A0C7933ABE436BAE54E9BC8", "FemaleFeetMesh_54_759E5B484609B6B259ECB5ACB9BFA58A",
}
local Wear = { chars = {}, check = {} }

local function Object(o) if Valid(o) then return o end end

local function OnWear(self, clothing, mesh, parts, male, part, all)
    if Wear.sending then return end
    local pawn, comp = self:get(), Object(clothing:get())
    if not IsPlayerCharacter(pawn) or not comp then return end
    -- a estrutura so existe durante a chamada: copia campo por campo
    local src, copy = parts:get(), {}
    for _, field in ipairs(PARTS) do copy[field] = Object(src[field]) end
    local e = { pawn = pawn, comp = comp, mesh = Object(mesh:get()), parts = copy,
        male = male:get(), part = part:get():ToString(), all = all:get(), at = os.clock() }
    local key = Addr(pawn)
    Wear.chars[key] = Wear.chars[key] or { pawn = pawn, items = {} }
    Wear.chars[key].items[Addr(comp)] = e
    Wear.chars[key].resend = os.clock() + 1.5
    Wear.check[#Wear.check + 1] = e
end

-- A classe do personagem pode ser recarregada junto com o mundo: engancha de novo.
local function HookWear()
    local fn = StaticFindObject(WEAR_FN)
    if not Valid(fn) or Wear.hook == Addr(fn) then return end
    Wear.hook = Addr(fn)
    RegisterHook(WEAR_FN, function(...)
        local ok, err = pcall(OnWear, ...)
        if not ok and not Wear.failed then Wear.failed = true; Log("ERRO Roupa: " .. tostring(err)) end
    end)
    Log("Acompanhando as roupas")
end

-- Vestiu mesmo? Se nao, veste aqui.
local function CheckWear()
    local list = Wear.check
    if #list == 0 then return end
    Wear.check = {}
    for _, e in ipairs(list) do
        if os.clock() - e.at < 0.3 then
            Wear.check[#Wear.check + 1] = e
        elseif Valid(e.pawn) and Valid(e.comp) then
            Try("Vestir", function()
                local now = Object(e.comp:GetSkeletalMeshAsset())
                if e.mesh and not Same(now, e.mesh) then
                    e.comp:SetSkeletalMeshAsset(e.mesh)
                    e.pawn:BodyPartVisibility(e.parts, e.male, FName(e.part), e.all)
                    Log("Roupa vestida pelo mod em " .. Name(e.pawn) .. ": " .. Name(e.mesh))
                elseif not e.mesh and now then
                    e.comp:SetSkeletalMeshAsset(nil)
                end
            end)
        end
    end
end

-- Host: repete para todo mundo as roupas de um personagem.
local function SendWear(c)
    if not Valid(c.pawn) then return end
    local n = 0
    for _, e in pairs(c.items) do
        if Valid(e.comp) and (e.mesh == nil or Valid(e.mesh)) then
            Wear.sending = true
            Try("Repetir roupa", function()
                c.pawn:MC_AttachClothing(e.comp, e.mesh, e.parts, e.male, FName(e.part), e.all)
            end)
            Wear.sending = false
            n = n + 1
        end
    end
    if n > 0 then Log("Roupas de " .. Name(c.pawn) .. " reenviadas: " .. n) end
end

local function WearTick(everyone)
    for key, c in pairs(Wear.chars) do
        if not Valid(c.pawn) then
            Wear.chars[key] = nil
        elseif everyone or (c.resend and os.clock() >= c.resend) then
            c.resend = nil
            SendWear(c)
        end
    end
end

-- Host: faca e armas sao objetos presos ao corpo. Se nao forem de rede, so o host ve.
local Held = {}
local function ShareHeld(pawn)
    local list = {}
    pawn:GetAttachedActors(list, true, false)
    for _, item in ipairs(list) do
        local a = item
        pcall(function() a = item:get() end)
        if Valid(a) then
            local key, shared = Addr(a), a.bReplicates
            if not Held[key] then
                Held[key] = true
                Log(string.format("Item com %s: %s | rede=%s escondido=%s", Name(pawn), Name(a),
                    tostring(shared), tostring(a.bHidden)))
                if not shared then
                    a:SetReplicates(true)
                    a:SetReplicateMovement(true)
                end
                a:SetNetDormancy(0)
                a.bOnlyRelevantToOwner = false
                a:ForceNetUpdate()
            end
        end
    end
end

-- Host: tamanho de cada pancada, para saber se o zumbi bate mais do que devia.
local Life = { lines = 0, last = {} }
local Rush = { lines = 0, at = 0 }
local function WatchRush(pawn)
    if Rush.lines >= 10 or os.clock() - Rush.at < 8 then return end
    local here, out = pawn:K2_GetActorLocation(), {}
    for _, z in ipairs(FindAllOf(ZOMBIE) or {}) do
        local move = Valid(z) and z["IsDead?"] ~= true and Obj(z, "CharacterMovement")
        if move and #out < 4 and Dist2(z:K2_GetActorLocation(), here.X, here.Y, here.Z) < 1500 ^ 2 then
            local v = z:GetVelocity()
            out[#out + 1] = string.format("%.0f de %.0f (alerta %.0f, ataque %.0f)", math.sqrt(v.X ^ 2 + v.Y ^ 2), move.MaxWalkSpeed,
                z.AlertMovementSpeed, z.AttackMovementSpeed)
        end
    end
    if #out > 0 then
        Rush.at, Rush.lines = os.clock(), Rush.lines + 1
        Log("Velocidade dos zumbis perto de " .. Name(pawn) .. ": " .. table.concat(out, " | "))
    end
end

local function WatchLife(pawn)
    local med = Obj(pawn, "MedicalComponent")
    if not med then return end
    local key, now = Addr(pawn), med.Health
    local old = Life.last[key]
    Life.last[key] = now
    if old and now < old - 1 and Life.lines < 40 then
        Life.lines = Life.lines + 1
        Log(string.format("Vida de %s: %.0f -> %.0f (max %.0f)", Name(pawn), old, now, med.MaxHealth))
        Try("Velocidade dos zumbis", function() WatchRush(pawn) end)
    end
end

------------------------------------------------------------------ HOST
local Players = {}   -- por endereco do controller

local function Trace(actor, from, to)
    local hit, white = {}, { R = 0, G = 0, B = 0, A = 0 }
    local ok, blocked = pcall(function()
        return KSL():LineTraceSingle(actor, from, to, 0, false, {}, 0, hit, true, white, white, 0.0)
    end)
    if not ok then return nil end
    return blocked == true, hit
end

-- Lugar para nascer: no chao, sem parede no caminho e o mais longe possivel dos zumbis.
local function SafeSpot(actor, loc, attempt)
    local a0 = ((attempt or 1) - 1) * (math.pi / 2)
    local fallback = { X = loc.X + 200 * math.cos(a0), Y = loc.Y + 200 * math.sin(a0), Z = loc.Z + 60 }
    local herd = {}
    for _, z in ipairs(FindAllOf(ZOMBIE) or {}) do
        if Valid(z) and z["IsDead?"] ~= true then
            local l = z:K2_GetActorLocation()
            if (l.X - loc.X) ^ 2 + (l.Y - loc.Y) ^ 2 < 4000 ^ 2 then herd[#herd + 1] = { l.X, l.Y } end
        end
    end
    local best, score
    for _, r in ipairs({ 200, 600, 1200 }) do
        for i = 0, 7 do
            local x, y = loc.X + r * math.cos(a0 + i * math.pi / 4), loc.Y + r * math.sin(a0 + i * math.pi / 4)
            local wall = Trace(actor, { X = loc.X, Y = loc.Y, Z = loc.Z + 40 }, { X = x, Y = y, Z = loc.Z + 40 })
            if wall == nil then return fallback end
            if not wall then
                local floor, hit = Trace(actor, { X = x, Y = y, Z = loc.Z + 60 }, { X = x, Y = y, Z = loc.Z - 350 })
                local z = floor and hit.ImpactPoint and hit.ImpactPoint.Z
                if type(z) == "number" then
                    local near = 3000
                    for _, h in ipairs(herd) do near = math.min(near, math.sqrt((h[1] - x) ^ 2 + (h[2] - y) ^ 2)) end
                    local points = near - r * 0.5          -- longe dos zumbis, mas sem se afastar a toa
                    if not score or points > score then score, best = points, { X = x, Y = y, Z = z + 95 } end
                end
            end
        end
    end
    return best or fallback
end

local function SpawnPoint(hostPawn, attempt)
    return SafeSpot(hostPawn, hostPawn:K2_GetActorLocation(), attempt)
end

-- Renascer: num dos pontos do proprio jogo (os mesmos do botao de renascer). O jogo sorteia
-- no mapa inteiro; aqui vai o mais perto do grupo, com chao, e nunca em cima da briga.
-- Antes deles vem a cama ou o saco de dormir: o do proprio jogador ou, se nao tiver, o do host.
local Beds = { own = {}, lines = 0 }
local function BedOf(pc)
    local ok, x, y, z = pcall(function()
        if pc.RespawnPointEnabled ~= true then return nil end
        local t = pc.RespawnLoc.Translation
        return t.X, t.Y, t.Z
    end)
    if ok and type(x) == "number" and (math.abs(x) + math.abs(y) + math.abs(z)) > 1 then return { X = x, Y = y, Z = z } end
end

local function BedPoint(pc, actor, hostPC)
    for i, bed in ipairs({ Beds.own[Addr(pc)] or false, BedOf(pc) or false, BedOf(hostPC) or false }) do
        if bed then
            local floor, hit = Trace(actor, { X = bed.X, Y = bed.Y, Z = bed.Z + 120 }, { X = bed.X, Y = bed.Y, Z = bed.Z - 300 })
            local z = floor and hit.ImpactPoint and hit.ImpactPoint.Z
            Log("Renasce na cama/saco de dormir " .. (i < 3 and "dele" or "do host"))
            return { X = bed.X, Y = bed.Y, Z = (type(z) == "number" and z or bed.Z) + 95 }
        end
    end
end

-- Um amigo usou a cama: anota se a opcao escolhida foi a de marcar o ponto.
local function OnBed(self, option, by)
    if lastRole ~= "host" then return end
    local bed, who = self:get(), by:get()
    if not Valid(bed) or not Valid(who) then return end
    local tag = option:get().TagName:ToString()
    local owner
    for _, pc in ipairs(select(2, Controllers())) do
        if Same(pc, who) or Same(PawnOf(pc), who) then owner = pc end
    end
    if Beds.lines < 8 then Beds.lines = Beds.lines + 1; Log("Cama usada por " .. (owner and Name(owner) or "voce") .. ": " .. tag) end
    Beds.use = { owner = owner, at = os.clock() }
    Beds.pair()
    if owner and tag:lower():find("spawn", 1, true) then
        local l = bed:K2_GetActorLocation()
        Beds.own[Addr(owner)] = { X = l.X, Y = l.Y, Z = l.Z }
        Log("Ponto de renascimento de " .. Name(owner) .. " marcado")
    end
end

-- O jogo marca o ponto sempre no jogador numero 1 (o host). Se quem usou a cama foi um
-- amigo, o ponto vai para ele e o do host volta a ser o que era.
function Beds.pair()
    local mark, use = Beds.mark, Beds.use
    if not mark or not use or math.abs(mark.at - use.at) > 0.3 then return end
    Beds.mark, Beds.use = nil, nil
    if not Valid(use.owner) then return end
    Beds.own[Addr(use.owner)] = mark.loc
    local h = Beds.host
    if h and Valid(h.pc) then
        pcall(function()
            local t = h.pc.RespawnLoc.Translation
            t.X, t.Y, t.Z = h.X, h.Y, h.Z
            h.pc.RespawnPointEnabled = h.on
        end)
    end
    Log("Ponto de renascimento de " .. Name(use.owner) .. " marcado na cama dele")
end

local function HookBeds()
    if Beds.pc and Valid(Beds.pc) and not Beds.mark then       -- guarda o ponto do host
        pcall(function()
            local t = Beds.pc.RespawnLoc.Translation
            Beds.host = { pc = Beds.pc, on = Beds.pc.RespawnPointEnabled, X = t.X, Y = t.Y, Z = t.Z }
        end)
    end
    if Beds.mark and os.clock() - Beds.mark.at > 1 then Beds.mark = nil end
    HookGame("/Game/Blueprints/Components/BedComponent.BedComponent_C:SetSpawnPoint", "ponto na cama", function(self)
        if lastRole ~= "host" then return end
        local l = self:get():GetOwner():K2_GetActorLocation()
        Beds.mark = { at = os.clock(), loc = { X = l.X, Y = l.Y, Z = l.Z } }
        Beds.pair()
    end)
    local dir = "/Game/Blueprints/BuildingSystem/Actors/Furniture/"
    for _, path in ipairs({ dir .. "Buildable_Bed.Buildable_Bed_C", dir .. "Buildable_SleepingBag.Buildable_SleepingBag_C",
        "/Game/Blueprints/Other/Objects/BP_SleepingBag.BP_SleepingBag_C" }) do
        HookGame(path .. ":OnServerExecuteInteract", "cama " .. path:match("([^%.]+)$"), OnBed)
    end
end

local function RespawnPoint(actor, loc, pc, hostPC)
    local bed = BedPoint(pc, actor, hostPC)
    if bed then return bed end
    local starts = {}
    for _, p in ipairs(FindAllOf("PlayerStart") or {}) do
        if Valid(p) and p:GetClass():GetFullName():find("/Script/Engine.PlayerStart", 1, true) then
            local l, tags = p:K2_GetActorLocation(), 0
            pcall(function() tags = #p.Tags end)
            starts[#starts + 1] = { X = l.X, Y = l.Y, Z = l.Z, tagged = tags > 0, name = Name(p),
                d = math.sqrt((l.X - loc.X) ^ 2 + (l.Y - loc.Y) ^ 2) }
        end
    end
    local anyTag = false
    for _, p in ipairs(starts) do anyTag = anyTag or p.tagged end
    table.sort(starts, function(a, b) return a.d < b.d end)
    for _, p in ipairs(starts) do
        if p.d > 3000 and (p.tagged or not anyTag) then
            local floor, hit = Trace(actor, { X = p.X, Y = p.Y, Z = p.Z + 50 }, { X = p.X, Y = p.Y, Z = p.Z - 500 })
            local z = floor and hit.ImpactPoint and hit.ImpactPoint.Z
            if type(z) == "number" then
                Log(string.format("Ponto de renascimento do jogo: %s, a %.0f m", p.name, p.d / 100))
                return { X = p.X, Y = p.Y, Z = z + 95 }
            end
        end
    end
    Log("Nenhum ponto de renascimento com chao por perto (" .. #starts .. " no mapa); usando um lugar seguro ao lado")
    return SafeSpot(actor, loc, 1)
end

-- Quem acaba de nascer: anda na hora e fica uns segundos sem levar dano.
local Fresh = {}
local function Protect(pawn)
    Fresh[#Fresh + 1] = { pawn = pawn, at = os.clock() }
    Try("Protecao", function() pawn.bCanBeDamaged = false end)
end

local function WatchFresh()
    if #Fresh == 0 then return end
    local keep, now = {}, os.clock()
    for _, f in ipairs(Fresh) do
        if Valid(f.pawn) and now - f.at < Config.SafeTime then
            keep[#keep + 1] = f
            FixMovement(f.pawn)
        elseif Valid(f.pawn) then
            f.pawn.bCanBeDamaged = true
        end
    end
    Fresh = keep
end

-- O motor ja sincroniza o andar. Se a capsula (raiz do boneco) TAMBEM for replicada, a
-- cada envio o host devolve a posicao antiga para o proprio dono: ele e puxado para
-- tras ~30 vezes por segundo, trava e corre na velocidade de quem anda.
local function StopPullingBack(pawn)
    for _, part in ipairs({ "CapsuleComponent", "Mesh" }) do
        local c = Obj(pawn, part)
        if c and c.bReplicates ~= false then
            local before = tostring(c.bReplicates)
            c:SetIsReplicated(false)
            Log(string.format("Posicao dupla desligada em %s: %s (%s -> %s)", Name(pawn), part, before, tostring(c.bReplicates)))
        end
    end
end

-- Quem entrou nasce com os itens iniciais do jogo (roupa, faca...), como em jogo novo.
-- O jogo decide isso no nascimento, por um interruptor da classe: liga, cria, desliga.
local function SpawnWithKit(hostPawn, where, bare)
    local class = hostPawn:GetClass()
    local pkg, name = class:GetFullName():match("(/Game/[^%.]+)%.(%S+)$")
    local cdo = pkg and StaticFindObject(pkg .. ".Default__" .. name)
    local ok, before = pcall(function() return cdo["SpawnStartingItems?"] end)
    local kit = Valid(cdo) and ok and type(before) == "boolean"
    if kit then cdo["SpawnStartingItems?"] = not bare end
    local done, pawn = pcall(function()
        return hostPawn:GetWorld():SpawnActor(class, where, { Pitch = 0, Yaw = 0, Roll = 0 })
    end)
    if kit then cdo["SpawnStartingItems?"] = before end
    if not done then error(pawn) end
    if not bare then Log("Itens iniciais: " .. (kit and "ligados (padrao era " .. tostring(before) .. ")" or "nao deu para ligar")) end
    return pawn
end

local function PrepareForNetwork(pawn)
    Try("Posicao dupla", function() StopPullingBack(pawn) end)
    -- SetReplicates rebaixa o papel de rede para "simulado" (quem recebe so assiste).
    -- Por isso so roda se faltar, e EnsureControl acerta o papel depois.
    Try("SetReplicates", function()
        if not pawn.bReplicates then pawn:SetReplicates(true) end
    end)
    Try("SetReplicateMovement", function() pawn:SetReplicateMovement(true) end)
    Try("SetNetDormancy", function() pawn:SetNetDormancy(0) end)
    Try("Relevancia", function()
        pawn.bOnlyRelevantToOwner = false
        pawn.bAlwaysRelevant = true
    end)
    Try("Visivel", function() pawn:SetActorHiddenInGame(false) end)
    Try("Movimento", function() FixMovement(pawn) end)
    Try("Prioridade", function()
        pawn.NetPriority = 6.0                 -- jogadores na frente dos zumbis
        pawn:SetNetUpdateFrequency(100.0)
        pawn:SetMinNetUpdateFrequency(60.0)
    end)
    Try("ForceNetUpdate", function() pawn:ForceNetUpdate() end)
end

-- 2 = AutonomousProxy: sem isso o dono ve o personagem, mas nao consegue andar.
local ROLE_OWNER = 2

local function EnsureControl(pc, pawn)
    if pawn.RemoteRole ~= ROLE_OWNER then
        local old = pawn.RemoteRole
        pawn.RemoteRole = ROLE_OWNER
        pawn:ForceNetUpdate()
        Log("Controle liberado para " .. Name(pc) .. " (papel " .. tostring(old) .. " -> 2)")
    end
end

-- O host recalcula cada passo do amigo e, se der diferente (a velocidade muda por
-- arma, peso, corrida...), puxa ele de volta: e o "teleporte" ao andar.
-- Entre amigos, o host pode aceitar a posicao que o PC do dono informa.
local function TrustMovement(pc, pawn)
    local move = Obj(pawn, "CharacterMovement")
    if not move then return end
    if move.bIgnoreClientMovementErrorChecksAndCorrection ~= true
        or move.bServerAcceptClientAuthoritativePosition ~= true then
        move.bIgnoreClientMovementErrorChecksAndCorrection = true
        move.bServerAcceptClientAuthoritativePosition = true
        Log("Movimento suave ligado para " .. Name(pc) .. " | " .. Movement(pawn))
    end
end

local function GiveCharacter(pc, st, hostPawn)
    st.attempts = st.attempts + 1
    st.lastAttempt = os.clock()
    Log(string.format("Criando personagem para %s (tentativa %d/%d). Pawn atual: %s",
        Name(pc), st.attempts, Config.MaxAttempts, Name(PawnOf(pc))))

    -- reaproveita o que ja criamos, para nunca encher o mapa de copias
    local pawn = st.spawned
    if not Valid(pawn) then
        pawn = Try("SpawnActor", function()
            local where = st.vanished and { X = st.loc.X, Y = st.loc.Y, Z = st.loc.Z + 20 } or st.deadAt and RespawnPoint(hostPawn, hostPawn:K2_GetActorLocation(), pc, Me.pc) or SpawnPoint(hostPawn, st.attempts)
            local key = Addr(pc)
            local list = not st.noGive and (st.vanished or not st.had and not st.returned) and LoadItems(key) or nil
            local fromApp = false
            if not list and not st.vanished and not st.had and not st.returned then
                list = Keep.uploaded[key]            -- host sem o arquivo dele: usa o AppData do amigo
                fromApp = list ~= nil
            end
            if list then
                st.returned = true                      -- uma vez por entrada
                local new = SpawnWithKit(hostPawn, where, true)
                local name = Keep.name[key]
                if Valid(new) then
                    local ok, given = pcall(GiveItems, new, list)
                    if ok and given > 0 then
                        if fromApp then
                            Keep.uploaded[key] = nil
                            Log("Itens devolvidos do AppData de " .. tostring(name) .. ": " .. given)
                        end
                        return new
                    end
                    st.later = { list = list, at = os.clock() + 2, tries = 0, err = not ok and tostring(given):sub(-120) or "" }
                    return new                          -- o inventario ainda nao abriu: devolve daqui a pouco
                end
            end
            return SpawnWithKit(hostPawn, where)
        end)
        if not Valid(pawn) then
            Log("SpawnActor nao criou nada (talvez sem espaco ao lado do host)")
            return
        end
        st.spawned = pawn
        Log("Criado: " .. Name(pawn))
        Protect(pawn)
    end

    if st.handed then
        st.handed = nil
        Try("Trazer", function() pawn:K2_SetActorLocation(SpawnPoint(hostPawn, st.attempts), false, {}, true) end)
    end
    PrepareForNetwork(pawn)
    Try("Possess", function() pc:Possess(pawn) end)
    if Same(PawnOf(pc), pawn) then
        Log("OK: " .. Name(pc) .. " agora controla " .. Name(pawn))
    else
        Log("FALHOU: o host nao conseguiu entregar o personagem para " .. Name(pc))
    end
end

local function CheckRemote(pc, hostPawn)
    local key, now = Addr(pc), os.clock()
    local st = Players[key]
    if not st then
        st = { seen = now, attempts = 0, lastAttempt = -1000, acks = 0 }
        Players[key] = st
        Log("Jogador entrou: " .. Name(pc))
    end
    st.alive = true
    Try("Rede", function() TuneNet(pc) end)

    local pawn = PawnOf(pc)

    -- o jogo pode soltar o corpo antes da nossa checagem: olha tambem o ultimo personagem
    local body = Valid(pawn) and pawn or st.ready
    if not st.deadAt and IsPlayerCharacter(body) and IsDead(body) then
        st.deadAt, st.attempts, st.had, st.gaveUp = now, 0, true, nil
        if Keep.name[key] and not Keep.hold[Keep.name[key]] and now - (Mail.heard[key] or -100) < 6 then MoveOld(Keep.name[key]) end
        Keep.uploaded[key] = nil
        Try("AppData", function() Keep.queue(pc, "") end)          -- apaga a copia do AppData do amigo
        Log(Name(pc) .. " morreu; renasce em " .. Config.RespawnDelay .. " s")
    end

    if IsPlayerCharacter(pawn) and IsDead(pawn) then
        if Same(st.spawned, pawn) then st.spawned = nil end   -- nunca reaproveita o corpo
        if now - st.deadAt < Config.RespawnDelay then return end
    elseif IsPlayerCharacter(pawn) then
        st.deadAt = nil
        if not Same(st.ready, pawn) then
            st.ready, st.had, st.attempts, st.acks, st.acked = pawn, true, 0, 0, false
            st.readyAt = now
            PrepareForNetwork(pawn)
        end
        st.lost, st.vanished = nil, nil
        Try("Onde esta", function()                    -- ultimo lugar com os pes no chao
            local l = pawn:K2_GetActorLocation()
            if pawn.CharacterMovement.MovementMode == 1 and l.Z >= Config.UndergroundZ then st.loc = { X = l.X, Y = l.Y, Z = l.Z } end
        end)
        Try("Controle", function() EnsureControl(pc, pawn) end)
        Try("Movimento suave", function() TrustMovement(pc, pawn) end)
        if now - st.readyAt < Config.MoveWatch then
            Try("Movimento", function() FixMovement(pawn) end)
        end
        if st.later and st.acked and now >= st.later.at then
            local l = st.later
            l.tries, l.at = l.tries + 1, now + 2
            local ok, given = pcall(GiveItems, pawn, l.list)
            if ok and given > 0 then st.later = nil; WearTick(true)
            elseif l.tries >= 3 then
                local name = Keep.name[key] or "?"
                Keep.hold[name], st.later, st.noGive = true, nil, true    -- nao grava por cima do que nao voltou
                Log("AVISO: nao consegui devolver os itens de " .. name .. "; o arquivo ficou guardado. " .. (ok and l.err or tostring(given):sub(-120)))
                local at = st.loc or pawn:K2_GetActorLocation()
                pawn:K2_DestroyActor()                       -- volta com os itens iniciais
                st.spawned, st.ready, st.loc = nil, nil, at
                return
            end
        end
        Try("Itens", function() ShareHeld(pawn) end)
        Try("Vida", function() WatchLife(pawn) end)
        Try("Guardar itens", function() KeepItems(key, pawn, st, pc) end)
        if st.acked and not st.versionOk and now - st.seen > 40 then
            st.versionOk = true
            if not Mail.version[key] then
                Log("AVISO: " .. Name(pc) .. " nao respondeu a versao. O mod dele esta antigo ou em outra copia do jogo: rode o atualizar.bat")
            end
        end
        -- com a tela dele pronta, manda a vida e as roupas de todos
        if st.ackedAt and now - st.ackedAt >= 5 then
            st.ackedAt = nil
            Try("Mandar vida", function() pawn:SendHealthToClient(pawn.MedicalComponent.Health) end)
            WearTick(true)
        end
        -- o cliente confirma quando recebeu o personagem; se nao, avisa de novo
        if not st.acked then
            if Same(Obj(pc, "AcknowledgedPawn"), pawn) then
                st.acked, st.ackedAt = true, now
                Log("CONFIRMADO: o PC de " .. Name(pc) .. " recebeu o personagem")
            elseif st.acks < Config.MaxAckRetries then
                st.acks = st.acks + 1
                Try("ClientRetryClientRestart", function() pc:ClientRetryClientRestart(pawn) end)
                if st.acks == Config.MaxAckRetries then
                    Log("AVISO: " .. Name(pc) .. " nao confirmou o personagem")
                end
            end
        end
        Try("Subsolo", function()
            if pawn:K2_GetActorLocation().Z < Config.UndergroundZ then
                pawn:K2_SetActorLocation(SpawnPoint(hostPawn, 1), false, {}, true)
                Log("Jogador estava embaixo do mapa; trazido para perto do host")
            end
        end)
        return
    -- Ja teve personagem e agora controla outra coisa (veiculo, por exemplo): nao mexe.
    elseif st.had and Valid(pawn) and not st.deadAt then
        st.lost = nil
        return
    elseif st.deadAt then
        if Valid(st.spawned) and IsDead(st.spawned) then st.spawned = nil end
        if now - st.deadAt < Config.RespawnDelay then return end
    elseif st.had then
        if Valid(st.spawned) and IsDead(st.spawned) then st.spawned = nil end
        st.lost = st.lost or now
        if now - st.lost < (st.loc and Config.VanishGrace or Config.DeathGrace) then return end
        if st.loc and not st.vanished then
            st.vanished, st.attempts = true, 0
            Log(Name(pc) .. " estava vivo e perdeu o boneco; volta onde estava, com os itens guardados")
            if Valid(st.ready) and not IsDead(st.ready) then st.spawned = st.ready end   -- o corpo ainda existe: e so devolver
        end
    elseif now - st.seen < Config.JoinGrace then
        return
    end

    if st.attempts >= Config.MaxAttempts then
        if not st.gaveUp then
            st.gaveUp = true
            Log("Desisti de " .. Name(pc) .. " apos " .. st.attempts .. " tentativas. F6 no host tenta de novo.")
        end
        return
    end
    if st.attempts > 0 and now - st.lastAttempt < Config.RetryEvery then return end
    -- jogo dele fechou ou caiu: nao fica revivendo um boneco sem ninguem
    if st.had and Mail.version[key] == VERSION and now - (Mail.heard[key] or now) > 6 then
        if not st.quiet then st.quiet = true; Log(Name(pc) .. " parou de responder (jogo fechado ou conexao caiu); espero ele voltar") end
        return
    end
    st.quiet = nil
    -- espera o PC dele dizer quem e, para achar os itens guardados
    if Mail.heard[key] then st.heardAt = st.heardAt or now end
    if Keep.name[key] then st.namedAt = st.namedAt or now end
    if not st.had and not Keep.name[key] and now - st.seen < 45 and not (st.heardAt and now - st.heardAt > 6) then return end
    -- host sem o arquivo dele: da tempo de chegar a copia que ele guarda no proprio PC
    if not st.had and st.namedAt and now - st.namedAt < 4 and not Keep.uploaded[key] and not LoadItems(key) then return end
    GiveCharacter(pc, st, hostPawn)
end

-- Quem deve receber um personagem que o jogo criou e entregou ao host por engano?
local function WhoDied(remote)
    for _, pc in ipairs(remote) do
        local st, pawn = Players[Addr(pc)], PawnOf(pc)
        if st and (st.deadAt or st.lost or (Valid(pawn) and IsPlayerCharacter(pawn) and IsDead(pawn))) then
            return st, pc
        end
    end
end

-- Devolve o corpo sem empilhar uma segunda barra de vida na tela.
local function TakeBack(pc, mine)
    local old = Obj(mine, "InGameUI")
    -- ao assumir um corpo, o motor vira a mira para a frente dele: guarda e devolve
    local aim
    pcall(function() local r = pc:GetControlRotation(); aim = { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } end)
    pc:Possess(mine)
    if aim then pcall(function() pc:SetControlRotation(aim) end) end
    local new = Obj(mine, "InGameUI")
    if old and new and not Same(old, new) and old:IsInViewport() then old:RemoveFromParent() end
end

-- O host nunca perde o proprio personagem vivo por causa da morte de outro.
local function KeepHostBody(pc, remote)
    local world = Addr(pc:GetWorld())
    if Me.world ~= world then Me = { dead = {}, world = world } end   -- outro mundo: esquece tudo
    local pawn, mine = PawnOf(pc), Me.char
    local alive = Valid(mine) and not IsDead(mine)
    if alive then
        Me.loc, Me.died = mine:K2_GetActorLocation(), false
    elseif Valid(mine) then
        Me.died = true
    end
    -- O jogo apagou o personagem do host (vivo) na morte de outro: faz um novo no mesmo lugar.
    if not Valid(pawn) and not Valid(mine) and Me.loc and not Me.died and #remote > 0
        and Me.otherDied and os.clock() - Me.otherDied < 60 then
        Me.missing = Me.missing or os.clock()
        if os.clock() - Me.missing < 4 then return end
        local class = StaticFindObject("/Game/Blueprints/BP_PlayerCharacter.BP_PlayerCharacter_C")
        local new = pc:GetWorld():SpawnActor(class, { X = Me.loc.X, Y = Me.loc.Y, Z = Me.loc.Z + 60 },
            { Pitch = 0, Yaw = 0, Roll = 0 })
        Me.otherDied, Me.missing = nil, nil                            -- uma tentativa por morte
        if Valid(new) then
            pc:Possess(new)
            Me.char = new
            Release(pc, new)
            Log("O jogo apagou o seu personagem; criei outro no mesmo lugar (sem os itens)")
        else
            Log("AVISO: o jogo apagou o seu personagem e nao consegui criar outro")
        end
        return
    end
    if #remote == 0 or not alive or Same(pawn, mine) then
        Me.missing = nil
        if IsPlayerCharacter(pawn) then Me.char = pawn end
        return
    end
    if IsPlayerCharacter(pawn) then
        Log("O jogo te passou para outro personagem (" .. Name(pawn) .. "); devolvendo o seu " .. Name(mine))
        TakeBack(pc, mine)
        if not Same(PawnOf(pc), mine) then
            Log("FALHOU: nao consegui devolver o personagem do host")
            Me.char = pawn
            return
        end
        local st, owner = WhoDied(remote)
        if not st and not Me.deaths and #remote == 1 then st, owner = Players[Addr(remote[1])], remote[1] end
        if st then
            st.spawned, st.handed, st.had = pawn, true, true
            st.deadAt, st.attempts = -1000, 0
            Log("Esse personagem era de " .. Name(owner) .. "; entregando")
        elseif Me.deaths then
            pawn:K2_DestroyActor()
            Log("Personagem sobrando removido")
        end
        Release(pc, mine)
    elseif not Valid(pawn) then
        local med = Obj(mine, "MedicalComponent")
        if med and med.Health <= 0 then return end          -- morrendo agora
        Log("O jogo te tirou do personagem com voce vivo; devolvendo")
        TakeBack(pc, mine)
        Release(pc, mine)
    end
end

-- Quando um amigo morre, o jogo solta o jogador numero 1 (o host). Devolve o corpo no
-- mesmo instante, antes de a tela mudar. A vigia de 50 ms continua como plano B.
local function KeepOnUnpossess(self)
    if lastRole ~= "host" or not next(Players) then return end
    local pc, mine = self:get(), Me.char
    if not Same(pc, Me.pc) or not Valid(mine) or IsDead(mine) or Valid(PawnOf(pc)) then return end
    local med = Obj(mine, "MedicalComponent")
    if med and med.Health <= 0 then return end
    TakeBack(pc, mine)
    Release(pc, mine)
    if (Me.kept or 0) < 5 then Me.kept = (Me.kept or 0) + 1; Log("Corpo do host mantido na hora") end
end

local unpossessHooked = false
local function HookUnpossess()
    if unpossessHooked then return end
    unpossessHooked = true
    RegisterHook("/Script/Engine.Controller:UnPossess", function() end, function(self)
        local ok, err = pcall(KeepOnUnpossess, self)
        if not ok and not Me.keepFailed then Me.keepFailed = true; Log("ERRO Manter corpo: " .. tostring(err)) end
    end)
end

-- Corpos que o host precisa manter visiveis (definida junto do loot dos zumbis).
local KeepHostBodies

-- Vigia leve, 20 vezes por segundo: so ve se o host ainda tem corpo.
local function QuickGuard()
    if lastRole == "cliente" then
        while #Dead.queue > 0 do
            local z = table.remove(Dead.queue, 1)
            Try("Morte do zumbi", function() KillHere(z) end)
        end
        Try("Corpo no lugar", function() Dead.watch(Me.char) end)
        if #Dead.list > 0 and os.clock() - (Dead.at or 0) >= 0.1 then
            Dead.at = os.clock()
            Try("Corpos", WatchBodies)                       -- o jogo desliga a colisao/fisica do corpo: refaz
        end
        if Me.pc and Valid(Me.pc) then
            SendSpeed(Me.pc)
            local pawn = PawnOf(Me.pc)                -- nasceu agora: liga o andar sem esperar 1 s
            if Me.walk and Me.walk.key == Addr(pawn) and os.clock() - Me.walk.at < 5 then Me.walk.fix(pawn) end
        end
        return
    end
    if lastRole ~= "host" then return end
    Try("Nascer", WatchFresh)
    if not Me.pc or not Valid(Me.pc) or not next(Players) then return end
    if Me.safe then Try("Tela de morte", function() Me.safe(Me.pc) end) end
    if not Valid(PawnOf(Me.pc)) and Valid(Me.char) and not IsDead(Me.char) then
        local _, remote = Controllers()
        KeepHostBody(Me.pc, remote)
    end
    if os.clock() - (Herd.at or 0) >= 0.25 then
        Herd.at = os.clock()
        local _, remote = Controllers()
        if #remote > 0 then ShareZombies(remote) end
        Try("Corpos do host", KeepHostBodies)
        Try("Itens criados", GiveGifts)
        if #remote > 0 and os.clock() - (Fit.at or 0) >= 3 then
            Fit.at = os.clock()
            local pawns = { Me.char }
            for _, pc in ipairs(remote) do pawns[#pawns + 1] = PawnOf(pc) end
            Try("Acessorios", function() ShareFit(pawns, remote) end)
        end
        Hits.me, Hits.pc = Me.char, Me.pc
    end
end

-- F6 com o host morto: volta no lugar onde caiu, sem depender da tela do jogo.
local function HostRespawn(pc)
    if not Me.loc or not Valid(Me.char) or not IsDead(Me.char) then return end
    local new = SpawnWithKit(Me.char, RespawnPoint(Me.char, Me.loc, pc, pc))
    if not Valid(new) then Log("Nao deu para renascer aqui; tente de novo"); return end
    pc:Possess(new)
    Me.char, Me.died = new, false
    Protect(new)
    CloseDeathScreens()
    GameInput(pc)
    Release(pc, new)
    Log("Host renasceu")
end

-- O botao de renascer do jogo apaga o boneco de TODO MUNDO, nao so o de quem morreu: o amigo
-- vivo, longe dali, ficava caindo para sempre. Com amigos na partida os dois botoes ficam
-- desligados e o mod renasce o host sozinho (cama; se nao tiver, ponto do jogo mais perto).
local function SafeRespawn(pc)
    local pawn = PawnOf(pc)
    if not Valid(Me.char) or not IsDead(Me.char) or (IsPlayerCharacter(pawn) and not IsDead(pawn)) then Me.screen = nil; return end
    local screen
    for _, w in ipairs(FindAllOf("RespawnScreen_C") or {}) do
        if Valid(w) and w:IsInViewport() then screen = w end
    end
    if not screen then return end
    local st = Me.screen
    if not st or st.key ~= Addr(Me.char) then
        st = { key = Addr(Me.char), at = os.clock(), tries = 0 }
        Me.screen = st
        Log("Voce morreu; o mod renasce voce em " .. Config.HostRespawnDelay .. " s (o botao do jogo tiraria os amigos do boneco)")
    end
    local mine = st.tries < 4                          -- se o mod nao conseguir, devolve os botoes
    if st.mine ~= mine then
        st.mine = mine
        for _, name in ipairs({ "RespawnRandomButton", "RespawnSpawnPointButton" }) do
            pcall(function() screen[name]:SetIsEnabled(not mine) end)
        end
    end
    if mine and os.clock() - st.at >= Config.HostRespawnDelay + st.tries * 2 then
        st.tries = st.tries + 1
        Try("Renascer", function() HostRespawn(pc) end)
    end
end

-- As armas nascem so no PC do host. Marcando o modelo de cada uma como objeto de rede,
-- ela ja chega ao amigo no momento em que ele equipa.
local WEAPONS = {
    "Firearms/BP_FirearmPickup.BP_FirearmPickup_C",
    "Firearms/LMG/BP_M249Pickup.BP_M249Pickup_C",
    "Firearms/LMG/BP_XM250Pickup.BP_XM250Pickup_C",
    "Firearms/Marksman/BP_CR308Pickup.BP_CR308Pickup_C",
    "Firearms/Marksman/BP_FNFalPickup.BP_FNFalPickup_C",
    "Firearms/Marksman/BP_SVDPickup.BP_SVDPickup_C",
    "Firearms/Named/BP_BattleReadyGlockPickup.BP_BattleReadyGlockPickup_C",
    "Firearms/Named/BP_CerberusPickup.BP_CerberusPickup_C",
    "Firearms/Named/BP_ColonelsRevengePickup.BP_ColonelsRevengePickup_C",
    "Firearms/Named/BP_CrusherPickup.BP_CrusherPickup_C",
    "Firearms/Named/BP_DeadeyePickup.BP_DeadeyePickup_C",
    "Firearms/Named/BP_ExterminatorPickup.BP_ExterminatorPickup_C",
    "Firearms/Named/BP_GuardianPickup.BP_GuardianPickup_C",
    "Firearms/Named/BP_LechiePickup.BP_LechiePickup_C",
    "Firearms/Named/BP_MarksmansLegacyPickup.BP_MarksmansLegacyPickup_C",
    "Firearms/Named/BP_PhantasmPickup.BP_PhantasmPickup_C",
    "Firearms/Named/BP_SurvivorPickup.BP_SurvivorPickup_C",
    "Firearms/Named/BP_ValkyriePickup.BP_ValkyriePickup_C",
    "Firearms/Rifles/BP_ACRPickup.BP_ACRPickup_C",
    "Firearms/Rifles/BP_AK15Pickup.BP_AK15Pickup_C",
    "Firearms/Rifles/BP_AK74Pickup.BP_AK74Pickup_C",
    "Firearms/Rifles/BP_AR15Pickup.BP_AR15Pickup_C",
    "Firearms/Rifles/BP_HK416Pickup.BP_HK416Pickup_C",
    "Firearms/Rifles/BP_KS1Pickup.BP_KS1Pickup_C",
    "Firearms/Rifles/BP_M4CQBPickup.BP_M4CQBPickup_C",
    "Firearms/Rifles/BP_RadianMod1Pickup.BP_RadianMod1Pickup_C",
    "Firearms/Rifles/BP_ScarHPickup.BP_ScarHPickup_C",
    "Firearms/Rifles/BP_SteyrAugPickup.BP_SteyrAugPickup_C",
    "Firearms/SMG/BP_AR45Pickup.BP_AR45Pickup_C",
    "Firearms/SMG/BP_BlackOpsMP5Pickup.BP_BlackOpsMP5Pickup_C",
    "Firearms/SMG/BP_KrissVectorPickup.BP_KrissVectorPickup_C",
    "Firearms/SMG/BP_MP5Pickup.BP_MP5Pickup_C",
    "Firearms/SMG/BP_P90Pickup.BP_P90Pickup_C",
    "Firearms/Shotgun/BP_BenelliM4Pickup.BP_BenelliM4Pickup_C",
    "Firearms/Shotgun/BP_PumpActionShotgunPickup.BP_PumpActionShotgunPickup_C",
    "Firearms/Sidearm/BP_BlackOpsUSPPickup.BP_BlackOpsUSPPickup_C",
    "Firearms/Sidearm/BP_DeaglePickup.BP_DeaglePickup_C",
    "Firearms/Sidearm/BP_G18Pickup.BP_G18Pickup_C",
    "Firearms/Sidearm/BP_M9Pickup.BP_M9Pickup_C",
    "Firearms/Sidearm/BP_MP7Pickup.BP_MP7Pickup_C",
    "Firearms/Sidearm/BP_SawnOffShotgunPickup.BP_SawnOffShotgunPickup_C",
    "Firearms/Sidearm/BP_Winchester45Pickup.BP_Winchester45Pickup_C",
    "Firearms/Sniper/BP_BarrettM82Pickup.BP_BarrettM82Pickup_C",
    "Firearms/Sniper/BP_HuntingRiflePickup.BP_HuntingRiflePickup_C",
    "Firearms/Sniper/BP_M2010Pickup.BP_M2010Pickup_C",
    "Firearms/Sniper/BP_MosinNagantPickup.BP_MosinNagantPickup_C",
    "Firearms/Special/BP_CrossbowPickup.BP_CrossbowPickup_C",
    "Firearms/Special/BP_FlareGunPickup.BP_FlareGunPickup_C",
    "Firearms/Special/BP_GrenadeLauncherPickup.BP_GrenadeLauncherPickup_C",
    "Firearms/Special/BP_RocketLauncherPickup.BP_RocketLauncherPickup_C",
    "Melee/1Handed/BP_ButcherKnifePickup.BP_ButcherKnifePickup_C",
    "Melee/1Handed/BP_DarkMachetePickup.BP_DarkMachetePickup_C",
    "Melee/1Handed/BP_HammerPickup.BP_HammerPickup_C",
    "Melee/1Handed/BP_IceAxePickup.BP_IceAxePickup_C",
    "Melee/1Handed/BP_KnifePickup.BP_KnifePickup_C",
    "Melee/1Handed/BP_MachetePickup.BP_MachetePickup_C",
    "Melee/1Handed/BP_PoliceBatonPickup.BP_PoliceBatonPickup_C",
    "Melee/1Handed/BP_TacticalHatchetPickup.BP_TacticalHatchetPickup_C",
    "Melee/2Handed/BP_BaseballBatPickup.BP_BaseballBatPickup_C",
    "Melee/2Handed/BP_CrowbarPickup.BP_CrowbarPickup_C",
    "Melee/2Handed/BP_FiremansAxePickup.BP_FiremansAxePickup_C",
    "Melee/2Handed/BP_KatanaPickup.BP_KatanaPickup_C",
    "Melee/2Handed/BP_PickaxePickup.BP_PickaxePickup_C",
    "Melee/2Handed/BP_SledgehammerPickup.BP_SledgehammerPickup_C",
    "Melee/BP_MeleePickup.BP_MeleePickup_C",
    "Throwables/BP_FragGrenadePickup.BP_FragGrenadePickup_C",
    "Throwables/BP_MolotovCocktailPickup.BP_MolotovCocktailPickup_C",
    "Throwables/BP_NoiseMakerPickup.BP_NoiseMakerPickup_C",
    "Throwables/BP_PipeBombPickup.BP_PipeBombPickup_C",
    "Throwables/BP_ThrowablePickup.BP_ThrowablePickup_C",
}
local Marked = { n = 0 }
local function MarkWeapons()
    if Marked.at and os.clock() - Marked.at < 10 then return end
    Marked.at = os.clock()
    local new = 0
    for _, path in ipairs(WEAPONS) do
        local pkg, class = path:match("^(.*)%.([^%.]+)$")
        local full = "/Game/Inventory/Items/Pickups/Weapons/" .. pkg .. ".Default__" .. class
        local cdo = StaticFindObject(full)
        if Valid(cdo) and Marked[full] ~= Addr(cdo) then
            Marked[full] = Addr(cdo)
            if cdo.bReplicates ~= true then cdo.bReplicates = true; new = new + 1 end
        end
    end
    if new > 0 then Marked.n = Marked.n + new; Log("Armas preparadas para a rede: " .. Marked.n) end
end

-- O item que o host joga no chao nasce so neste PC: o jogo cria um pickup novo em
-- RequestDropAsPickup (via JigMP_OnRequestDropItem) sem marcar o ator para a rede,
-- entao o amigo nao ve nem pega. Aqui todo pickup criado em tempo de execucao no
-- host passa a replicar, seja qual for o item (arma, municao, saco de dormir...).
local Dropped = { n = 0 }
local function SharePickup(a)
    if not Valid(a) then return end
    pcall(function() if a.bReplicates ~= true then a:SetReplicates(true) end end)
    pcall(function() a:SetReplicateMovement(true) end)
    pcall(function() a:SetNetDormancy(0) end)
    pcall(function() a.bOnlyRelevantToOwner = false end)
    pcall(function() a:ForceNetUpdate() end)
end
local function IsPickup(a)
    if not Valid(a) then return false end
    local ok, n = pcall(function() return a:GetClass():GetFullName() end)
    n = tostring(ok and n or "")
    return n:find("/Game/Inventory/Items/", 1, true) ~= nil and n:find("Pickup", 1, true) ~= nil
end

local function HookDrops()
    if lastRole ~= "host" then return end
    if not Dropped.spawn then
        -- pickup criado por qualquer caminho (inclusive OnMainAdded/SpawnPrimitiveActor)
        local ok = pcall(RegisterHook, "/Script/Engine.GameplayStatics:FinishSpawningActor", function() end,
            function(self, actor)
                if lastRole ~= "host" then return end
                local good, err = pcall(function()
                    local a = actor and actor:get()
                    if not Valid(a) or a.bReplicates == true or not IsPickup(a) then return end
                    SharePickup(a)
                    Dropped.n = Dropped.n + 1
                end)
                if not good and not Dropped.warned then Dropped.warned = true; Log("ERRO pickup na rede: " .. tostring(err)) end
            end)
        if ok then Dropped.spawn = true end          -- se a funcao nativa faltar, tenta de novo depois
    end
    if not Dropped.drop then
        -- caminho normal do drop: RequestDropAsPickup(ItemInfo, ContainerName, ActorRef)
        local path = "/Game/JigSInventory/Jigsaw/Components/BP_JigHelperComp.BP_JigHelperComp_C:RequestDropAsPickup"
        if Valid(StaticFindObject(path)) then
            local ok = pcall(RegisterHook, path, function(self, itemInfo, container, actorRef)
                if lastRole ~= "host" then return end
                local good, err = pcall(function()
                    local a = actorRef and actorRef:get()
                    if not Valid(a) then return end
                    SharePickup(a)
                    Dropped.n = Dropped.n + 1
                    if Dropped.n == 1 then Log("Pickup largado no chao liberado para a rede: " .. Name(a)) end
                end)
                if not good and not Dropped.warned then Dropped.warned = true; Log("ERRO pickup largado: " .. tostring(err)) end
            end)
            if ok then Dropped.drop = true end
        end
    end
end

------------------------------------------------------------------ LOOT DOS ZUMBIS NO CHAO
-- No jogo o loot do zumbi morto fica no inventario Jig do corpo (aba SAQUE), que so
-- existe no host: no PC do amigo o corpo nao abre. Com amigos na partida, assim que
-- um zumbi com loot morre o host derruba esses itens pelo caminho nativo do jogo
-- (HandleServerDropRequest no componente do zumbi chama o JigMP_OnRequestDropItem do
-- proprio dono, que cria o pickup no chao), marca o corpo como saqueado e garante
-- que os pickups entrem na rede para todos verem e pegarem.
local Loot = {
    info = "ItemInfo_25_937A083B4BD3D9B590E0A69C76A4F6F7",     -- ContainerPickupsInfo.ItemInfo (RepItemInfo)
    uid = "UniqueServerID_37_C49AE0DA449ACAE3BE4633A263303B68", -- ContainerPickupsInfo.UniqueServerID (Guid)
    comp = "BP_JigPickupComponent_C",                          -- componente de todo pickup do chao
    wait = {}, done = {}, keep = {}, lines = 0, total = 0, warns = 0,
}

local function Field(o, k)
    if o == nil then return nil end
    local ok, v = pcall(function() return o[k] end)
    if ok then return v end
    return nil
end

-- Itens que ainda estao no corpo: lista de { uid, count, name }.
local function CorpseLoot(z)
    local out, jig = {}, Obj(z, "BP_JigMultiplayer")
    if not jig then return out end
    pcall(function()
        jig.MainJigContainers:ForEach(function(_, e)
            local c = e:get()
            c[C_ITEMS]:ForEach(function(_, i)
                local item = i:get()
                local info = Field(item, Loot.info)
                local function get(k)
                    local v = Field(item, k)
                    if v == nil then v = Field(info, k) end
                    return v
                end
                local uid, id = get(Loot.uid), get(I_ID)
                if uid ~= nil and Valid(id) then
                    local path = id:GetFullName():match("(/Game/%S+)$") or ""
                    out[#out + 1] = {
                        uid = { A = uid.A, B = uid.B, C = uid.C, D = uid.D },
                        count = tonumber(get(I_COUNT)) or 1,
                        name = path:match("([^/%.]+)%.[^/%.]+$") or path:match("([^/]+)$") or "item",
                    }
                end
            end)
        end)
    end)
    return out
end

-- Item do zumbi que nasceu afundado sobe para onde o zumbi morreu.
function Loot.lift(a, spot)
    if not spot or not Valid(a) then return end
    local l = a:K2_GetActorLocation()
    if l.Z > spot.Z - 140 then return end
    Loot.lifted = (Loot.lifted or 0) + 1
    local side = Loot.lifted % 5
    a:K2_SetActorLocation({ X = spot.X + side * 14 - 28, Y = spot.Y + side * 9 - 18, Z = spot.Z - 40 }, false, {}, true)
    if Loot.lifted <= 5 then Log(string.format("Loot do zumbi estava %.0f cm abaixo; trazido para cima", spot.Z - l.Z)) end
end

local function DropCorpseLoot(hostPawn)
    if not IsPlayerCharacter(hostPawn) or IsDead(hostPawn) then return end
    local hostJig = Obj(hostPawn, "BP_JigMultiplayer")
    if not hostJig then return end
    local now = os.clock()
    if now - (Loot.pruned or -1000) > 60 then
        Loot.pruned = now
        for k, a in pairs(Loot.done) do if not Valid(a) then Loot.done[k] = nil end end
    end
    -- pickups novos perto do corpo (ou do host) entram na rede mesmo se o gancho falhar
    local function shareNear(z)
        local spots, n = {}, 0
        pcall(function() spots[#spots + 1] = z:K2_GetActorLocation() end)
        pcall(function() spots[#spots + 1] = hostPawn:K2_GetActorLocation() end)
        if #spots == 0 then return 0 end
        for _, c in ipairs(FindAllOf(Loot.comp) or {}) do
            if Valid(c) then
                local a
                pcall(function() a = c:GetOwner() end)
                if IsPickup(a) and a.bReplicates ~= true then
                    local l, near = a:K2_GetActorLocation(), false
                    for i = 1, #spots do
                        if Dist2(l, spots[i].X, spots[i].Y, spots[i].Z) <= 700 ^ 2 then near = true; break end
                    end
                    if near then SharePickup(a); n = n + 1 end
                end
            end
        end
        return n
    end
    local live = {}
    for _, z in ipairs(FindAllOf(ZOMBIE) or {}) do
        if Valid(z) then
            local key = Addr(z)
            local d = Loot.done[key]
            if d and not (Same(d, z) and z["IsDead?"] == true) then Loot.done[key], d = nil, nil end
            if d then
                Loot.wait[key] = nil
            elseif z["IsDead?"] == true and z["Looted?"] ~= true then
                local w = Loot.wait[key]
                if not (w and Same(w.a, z)) then w = { a = z, at = now + 0.5, tries = 0 }; Loot.wait[key] = w end
                live[key] = w
                if now >= w.at then
                    w.tries = w.tries + 1
                    local items = CorpseLoot(z)
                    if #items == 0 then
                        Loot.done[key], Loot.wait[key] = z, nil
                    else
                        local jig, err = Obj(z, "BP_JigMultiplayer"), nil
                        for _, it in ipairs(items) do
                            local ok, e = pcall(function() jig:HandleServerDropRequest(it.uid, -1, hostJig) end)
                            if not ok then err = tostring(e); break end
                        end
                        local left = CorpseLoot(z)
                        if #left == 0 then
                            -- o corpo continua no chao: nao marca como saqueado (isso escondia o corpo)
                            pcall(function() if z["Looted?"] == true then z["Looted?"] = false end end)
                            Loot.done[key], Loot.wait[key] = z, nil
                            Loot.keep[key] = { a = z, at = now }
                            Loot.total = Loot.total + #items
                            local shared = 0
                            pcall(function() shared = shareNear(z) end)
                            if Loot.lines < 25 then
                                Loot.lines = Loot.lines + 1
                                local names = {}
                                for i = 1, math.min(#items, 6) do
                                    names[i] = items[i].name .. (items[i].count > 1 and (" x" .. items[i].count) or "")
                                end
                                Log(string.format("Zumbi morto: %d item(ns) derrubado(s) no chao%s: %s", #items,
                                    shared > 0 and (" (" .. shared .. " pickup(s) na rede)") or "",
                                    table.concat(names, ", ") .. (#items > 6 and ", ..." or "")))
                            end
                        elseif w.tries >= 8 then
                            Loot.done[key], Loot.wait[key] = z, nil
                            if Loot.warns < 5 then
                                Loot.warns = Loot.warns + 1
                                Log("AVISO: nao deu para derrubar o loot do zumbi (" .. #left .. " item(ns) ficaram no corpo)"
                                    .. (err and ": " .. err:sub(1, 140) or ""))
                            end
                        else
                            w.at = now + 0.5
                        end
                    end
                end
            else
                Loot.wait[key] = nil
            end
        end
    end
    for key in pairs(Loot.wait) do if not live[key] then Loot.wait[key] = nil end end
end

-- O corpo do zumbi que largou o loot nao pode sumir do host: o jogo costuma esconder o
-- corpo marcado como saqueado. Mantem o corpo visivel e sem essa marca por ate 5 minutos
-- (o tempo normal de um corpo sumir no jogo).
KeepHostBodies = function()
    if next(Loot.keep) == nil then return end
    local now = os.clock()
    for key, e in pairs(Loot.keep) do
        local z = e.a
        if not Valid(z) or now - e.at > 300 or z["IsDead?"] ~= true then
            Loot.keep[key] = nil
        else
            pcall(function() if z["Looted?"] == true then z["Looted?"] = false end end)
            pcall(function() if z.bHidden == true then z:SetActorHiddenInGame(false) end end)
            pcall(function()
                if z.Mesh and not z.Mesh:IsVisible() then z.Mesh:SetVisibility(true, true) end
            end)
        end
    end
end

local waitingHost = false
local function HostTick(localPC, remote)
    Try("Armas", MarkWeapons)
    Try("Pickups no chao", HookDrops)
    Try("Loot dos zumbis", function()
        if not (localPC and Valid(localPC)) then return end
        HookGame("/Game/AI/Zombies/BP_MasterZombie.BP_MasterZombie_C:JigMP_OnItemDropped", "loot do zumbi no chao",
            function(self, uid, from, actorRef)
                if lastRole ~= "host" then return end
                local a = actorRef and actorRef:get()
                if IsPickup(a) then Loot.lift(a, Grave.spot[Addr(self:get())]); SharePickup(a); Dropped.n = Dropped.n + 1 end
            end)
        if #remote > 0 then DropCorpseLoot(PawnOf(localPC)) end
        Try("Corpos do host", KeepHostBodies)
    end)
    Try("AppData dos amigos", Keep.flush)
    Try("Manter corpo", HookUnpossess)
    Try("Camas", HookBeds)
    Try("Personagem do host", function() KeepHostBody(localPC, remote) end)
    Try("Mortes", function() WatchDeaths(localPC) end)
    Me.pc, Beds.pc = localPC, localPC
    Me.safe = #remote > 0 and SafeRespawn or nil
    if #remote > 0 and Valid(Me.char) and IsDead(Me.char) and not (Valid(PawnOf(localPC)) and not IsDead(PawnOf(localPC))) then
        Try("Mouse na morte", function() DeathMouse(localPC) end)
    end
    Try("Roupas", WearTick)
    if #remote > 0 and IsPlayerCharacter(Me.char) and not IsDead(Me.char) then
        Try("Itens", function() ShareHeld(Me.char) end)
        Try("Vida", function() WatchLife(Me.char) end)
        if Me.unpulled ~= Addr(Me.char) then
            Me.unpulled = Addr(Me.char)
            Try("Posicao dupla", function() StopPullingBack(Me.char) end)
        end
    end
    for _, st in pairs(Players) do st.alive = false end
    if #remote > 0 then
        local hostPawn = PawnOf(localPC) or Me.char   -- host morto tambem serve de referencia
        if IsPlayerCharacter(hostPawn) then
            waitingHost = false
            for _, pc in ipairs(remote) do
                Try("CheckRemote", function() CheckRemote(pc, hostPawn) end)
            end
        else
            for _, pc in ipairs(remote) do
                local st = Players[Addr(pc)]
                if st then st.alive = true end
            end
            if not waitingHost then
                waitingHost = true
                Log("Esperando o host ter personagem (a pe) para atender quem entrou")
            end
        end
    end
    for key, st in pairs(Players) do
        if not st.alive then Players[key] = nil; Log("Jogador saiu") end
    end
end

------------------------------------------------------------------ CLIENTE
local Client = { restarts = 0 }

local function EnsureInputMapping()
    local imc = StaticFindObject("/Game/Input/IMC_General.IMC_General")
    if not Valid(imc) then Log("AVISO: IMC_General nao encontrado"); return end
    for _, sub in ipairs(FindAllOf("EnhancedInputLocalPlayerSubsystem") or {}) do
        if Valid(sub) then
            local has = false
            pcall(function() has = sub:HasMappingContext(imc, {}) end)
            if has ~= true then
                sub:AddMappingContext(imc, 0, {
                    bIgnoreAllPressedKeysUntilRelease = true,
                    bForceImmediately = false,
                    bNotifyUserSettings = false,
                })
                Log("Teclas do jogo ativadas")
            end
        end
    end
end

-- Religa aqui e avisa o host pela funcao do proprio jogo, para os dois concordarem.
local function FixClientMovement(pawn)
    if FixMovement(pawn) then
        Try("Svr_SetMovement", function() pawn:Svr_SetMovement(1, false) end)
    end
end

-- Quando o host abre o mundo completo (PersistentLevel), o mapa do jogo e carregado
-- dentro dele. So liga o boneco depois disso, senao ele cai no vazio.
local function MapReady(pc)
    local world = pc:GetWorld()
    if not Valid(world) or not world:GetFullName():find("PersistentLevel.PersistentLevel", 1, true) then
        return true
    end
    for _, level in ipairs(FindAllOf("LevelStreamingDynamic") or {}) do
        if Valid(level) and level:GetWorldAssetPackageFName():ToString():find(GAME_MAP, 1, true) then
            if level:IsLevelVisible() then return true end
            local now = os.clock()
            if not Client.mapAsk or now - Client.mapAsk > 5 then
                Client.mapAsk = now
                Log("Carregando o mapa " .. GAME_MAP .. "...")
                level:SetShouldBeLoaded(true)
                level:SetShouldBeVisible(true)
            end
            return false
        end
    end
    if not Client.mapMissing then
        Client.mapMissing = true
        Log("AVISO: nao achei o mapa " .. GAME_MAP .. " neste mundo")
    end
    return true
end

-- Barra de vida, fome e barra de itens (InGameUI). O jogo cria quando o personagem nasce;
-- em quem entra isso chega cedo demais e se perde. Pede de novo quando ja da para criar.
local function EnsureHUD(pc, pawn)
    local ui = Obj(pawn, "InGameUI")
    if ui and ui:IsInViewport() then
        if Client.ui and not Same(Client.ui, ui) and Valid(Client.ui) and Client.ui:IsInViewport() then
            Client.ui:RemoveFromParent()         -- a do personagem que morreu
        end
        Client.ui, Client.hudOk = ui, true
        Log("Barra de vida na tela")
        return
    end
    Client.hudTries = (Client.hudTries or 0) + 1
    if Client.hudTries > 4 then
        Client.hudOk = true
        Log("AVISO: a barra de vida nao apareceu. Mande este UE4SS.log.")
        return
    end
    if not Obj(pawn, "PlayerController") then Try("Dono", function() pawn.PlayerController = pc end) end
    if ui then
        Log("Barra de vida existe mas nao estava na tela; colocando")
        ui:AddToViewport(0)
    else
        Log("Criando a barra de vida (tentativa " .. Client.hudTries .. ")")
        pawn:Client_AddUI()
    end
end

local function PrepareClient(pc, pawn)
    Log("Personagem chegou: " .. Name(pawn))
    Try("Telas", function() CloseScreens("MainMenu", "LoadingScreen", "RespawnScreen", "ScreenPermadeath") end)
    Try("ResetIgnoreInputFlags", function() pc:ResetIgnoreInputFlags() end)
    Try("EnableInput", function() pawn:EnableInput(pc) end)
    Try("InputMapping", EnsureInputMapping)
    Try("InputMode", function() GameInput(pc) end)
    Try("Movimento", function() FixClientMovement(pawn) end)
    Me.walk = { key = Addr(pawn), at = os.clock(), fix = FixClientMovement }
    Try("Camera", function() Look(pc, pawn) end)
end

local function Flag(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok and type(v) == "number" then return string.format("%.0f", v) end
    return ok and type(v) == "boolean" and (v and "sim" or "nao") or "?"
end

-- Correndo, mas com a velocidade de quem anda: usa a velocidade de corrida do jogo.
local function FixSprint(pawn)
    local move, st = Obj(pawn, "CharacterMovement"), Obj(pawn, "StaminaComponent")
    if not move or not st then return end
    local running = st.CurrentlySprinting == true or pawn["Sprinting?"] == true
    if running and st.CurrentStamina > 1 and st.SprintSpeed > move.MaxWalkSpeed + 20
        and move.MaxWalkSpeed >= st.WalkSpeed - 20 then
        if (Client.sprints or 0) < 5 then
            Client.sprints = (Client.sprints or 0) + 1
            Log(string.format("Corrida corrigida: %.0f -> %.0f", move.MaxWalkSpeed, st.SprintSpeed))
        end
        move.MaxWalkSpeed = st.SprintSpeed
    end
end

local Pulls = function() return 0 end
local function Report(pc, pawn)
    if Client.reported and os.clock() - Client.reported < 10 then return end
    Client.reported = os.clock()
    Client.reports = (Client.reports or 0) + 1
    if Client.reports > 40 then return end
    local v, move, st = pawn:GetVelocity(), Obj(pawn, "CharacterMovement"), Obj(pawn, "StaminaComponent")
    local items, names = {}, {}
    pawn:GetAttachedActors(items, true, false)
    for _, i in ipairs(items) do
        local a = i
        pcall(function() a = i:get() end)
        if Valid(a) then names[#names + 1] = Name(a) end
    end
    local ping = "?"
    pcall(function() ping = string.format("%.0f", pc.PlayerState:GetPingInMilliseconds()) end)
    Log(string.format("Estado: ping=" .. ping .. " vel %.0f max %s | correr=%s/%s folego=%s velCorrida=%s velAndar=%s | arma equipada=%s na mao=%s guarda=%s atacando=%s | itens: %s | tela=%s | puxadas=%d",
        math.sqrt(v.X ^ 2 + v.Y ^ 2), Flag(move, "MaxWalkSpeed"), Flag(st, "CurrentlySprinting"), Flag(pawn, "Sprinting?"),
        Flag(st, "CurrentStamina"), Flag(st, "SprintSpeed"), Flag(st, "WalkSpeed"), Flag(pawn, "MeleeWeaponEquipped?"),
        Flag(pawn, "HoldingMelee?"), Flag(pawn, "InMeleeStance?"), Flag(pawn, "Attacking?"),
        #names > 0 and table.concat(names, ",") or "nenhum", tostring(Obj(pawn, "InGameUI") ~= nil), Pulls()))
end

local function ClientTick(pc)
    Client.pc, Me.pc = pc, pc
    Try("Mortes", function() WatchDeaths(pc) end)
    local now, pawn = os.clock(), PawnOf(pc)
    if IsPlayerCharacter(pawn) then
        Me.char, Me.missing = pawn, nil
        if IsDead(pawn) then
            if LocalSave.text then Try("AppData", function() Keep.receive("clear") end) end
            return                            -- o host manda um personagem novo
        end
    elseif not Valid(pawn) and Valid(Me.char) and not IsDead(Me.char) and Me.deaths then
        Me.missing = Me.missing or now
        if now - Me.missing >= 2 then
            Me.missing = nil
            Log("O jogo te tirou do personagem com voce vivo; religando")
            pc:ClientRestart(Me.char)
        end
        return
    end
    if not IsPlayerCharacter(pawn) then
        if not Client.lastWait or now - Client.lastWait > 10 then
            Client.lastWait = now
            Log("Conectando ou esperando o host mandar o personagem. Pawn atual: " .. Name(pawn))
        end
        return
    end

    if Client.pawn ~= Addr(pawn) and Try("Mapa", function() return MapReady(pc) end) == false then return end
    if Client.pawn ~= Addr(pawn) then
        Client.pawn, Client.since, Client.restarts, Client.done = Addr(pawn), now, 0, false
        Client.arrived, Client.roleChecked = now, false
        Client.hudOk, Client.hudTries = false, 0
        PrepareClient(pc, pawn)
        return
    end
    if now - Client.arrived < Config.MoveWatch then
        Try("Movimento", function() FixClientMovement(pawn) end)
    end
    if Client.done then
        Try("Corrida", function() FixSprint(pawn) end)
        Try("Rede", function() TuneNet(pc) end)
        Try("Estado", function() Report(pc, pawn) end)
        if not Client.hudOk then Try("Barra de vida", function() EnsureHUD(pc, pawn) end) end
        -- Rede de seguranca: se o host ainda mandar como espectador, assume o controle aqui.
        if not Client.roleChecked and now - Client.since > 6 then
            Client.roleChecked = true
            Try("Papel", function()
                if pawn:GetLocalRole() == 1 then
                    pawn.Role = ROLE_OWNER
                    Log("O host mandou como espectador (atualize o mod nele). Controle assumido neste PC")
                end
                Log(Movement(pawn))
            end)
        end
        return
    end
    if now - Client.since < 2 then return end

    -- Sem confirmacao ou sem InputComponent o motor nunca ligou os controles.
    local acked, input = Same(Obj(pc, "AcknowledgedPawn"), pawn), Obj(pawn, "InputComponent")
    if acked and input then
        Client.done = true
        Log("PRONTO: personagem com controles ativos (papel de rede "
            .. tostring(Try("GetLocalRole", function() return pawn:GetLocalRole() end)) .. ", esperado 2)")
    elseif Client.restarts < Config.MaxClientRestarts then
        Client.restarts, Client.since = Client.restarts + 1, now
        Log(string.format("Religando controles (%d/%d) confirmado=%s input=%s",
            Client.restarts, Config.MaxClientRestarts, tostring(acked), tostring(input ~= nil)))
        Try("ClientRestart", function() pc:ClientRestart(pawn) end)
        PrepareClient(pc, pawn)
    else
        Client.done = true
        Log("AVISO: os controles nao ligaram. Mande este UE4SS.log.")
    end
end

------------------------------------------------------------------ TRAVADINHAS
-- So em quem entra. Mede, uma vez por partida, quantas puxadas para tras por segundo.
local function lastRoleIsClient() return lastRole == "cliente" end
local Probe = { need = 15, maxLines = 8 }

local function ProbeReset()
    Probe.lines, Probe.last, Probe.done, Probe.told = 0, nil, true, false
    Probe.frames, Probe.time, Probe.worst, Probe.slow, Probe.t, Probe.bad = 0, 0, 0, 0, 0, 0
end
ProbeReset()

local Hold = { n = 0, total = 0, saved = 0 }

Pulls = function() return Hold.total end

local function ProbeEnd()
    Probe.done = true
    Log(string.format("RESULTADO: %.2f travadas/s em %.0f s correndo | puxadas do host: %d, seguradas aqui: %d",
        Probe.bad / Probe.t, Probe.t, Hold.total, Hold.saved))
    Log(string.format("QUADROS: media %.0f FPS, pior quadro %.0f ms, %d quadros lentos (mais de 33 ms) em %.0f s",
        Probe.frames / math.max(Probe.time, 0.001), Probe.worst * 1000, Probe.slow, Probe.time))
end

-- Rede de seguranca: se o host ainda puxar o dono para tras, este PC desfaz a puxada
-- (o host aceita a posicao de quem anda). So liga se acontecer muito.
local function HoldFrame()
    if lastRole ~= "cliente" or not Client.done then Hold.last = nil; return end
    local pawn = Valid(Client.pc) and PawnOf(Client.pc) or nil
    local move = IsPlayerCharacter(pawn) and Obj(pawn, "CharacterMovement")
    if not move or move.MovementMode ~= 1 then Hold.last = nil; return end
    local dt, loc, vel, clock = GS():GetWorldDeltaSeconds(pawn), pawn:K2_GetActorLocation(), pawn:GetVelocity(), os.clock()
    local now = { key = Addr(pawn), x = loc.X, y = loc.Y, vx = vel.X, vy = vel.Y, v = math.sqrt(vel.X ^ 2 + vel.Y ^ 2) }
    local old = Hold.last
    Hold.last = now
    if clock - (Hold.at or -10) >= 3 then
        if not Hold.on and Hold.at and Hold.n >= 12 then
            Hold.on = true
            Log(string.format("O host ainda puxa para tras (%.0f por segundo); segurando a posicao neste PC", Hold.n / 3))
        end
        Hold.at, Hold.n = clock, 0
    end
    if not old or old.key ~= now.key or old.v < 150 or now.v < old.v * 0.7 or dt <= 0 or dt > 0.1 then return end
    local step = old.v * dt
    local lost = step - ((now.x - old.x) * old.vx + (now.y - old.y) * old.vy) / old.v
    if lost < step * 0.5 or lost > 150 then return end
    Hold.n, Hold.total = Hold.n + 1, Hold.total + 1
    if not Hold.on then return end
    pawn:K2_SetActorLocation({ X = loc.X + old.vx / old.v * lost, Y = loc.Y + old.vy / old.v * lost, Z = loc.Z + 2 }, true, {}, true)
    Hold.saved = Hold.saved + 1
    loc = pawn:K2_GetActorLocation()
    now.x, now.y = loc.X, loc.Y
end

local function ProbeFrame()
    if Probe.done or lastRoleIsClient() ~= true or not Client.done then return end
    local pc = Client.pc
    local pawn = Valid(pc) and PawnOf(pc) or nil
    if not IsPlayerCharacter(pawn) then Probe.last = nil; return end
    if not Probe.told then Probe.told = true; Log("Medindo as travadinhas enquanto voce corre") end

    local move = Obj(pawn, "CharacterMovement")
    if not move then return end
    local dt = GS():GetWorldDeltaSeconds(pawn)
    local loc, vel = pawn:K2_GetActorLocation(), pawn:GetVelocity()
    local now = { x = loc.X, y = loc.Y, z = loc.Z, vx = vel.X, vy = vel.Y,
        mode = move.MovementMode, max = move.MaxWalkSpeed }
    now.v = math.sqrt(now.vx ^ 2 + now.vy ^ 2)
    local old = Probe.last
    Probe.last = now
    if old and dt > 0 and dt < 1 then
        Probe.frames, Probe.time = Probe.frames + 1, Probe.time + dt
        Probe.worst = math.max(Probe.worst, dt)
        if dt > 0.033 then Probe.slow = Probe.slow + 1 end
    end
    -- so conta correndo de verdade, dois quadros seguidos
    if not old or old.v < 200 or dt <= 0 or dt > 0.1 then return end

    local dx, dy = now.x - old.x, now.y - old.y
    local along = (dx * old.vx + dy * old.vy) / old.v       -- quanto avancou
    local ratio = along / (old.v * dt)                      -- 1.0 = normal
    Probe.t = Probe.t + dt
    if ratio < 0.5 or ratio > 1.7 then
        Probe.bad = Probe.bad + 1
        if Probe.lines < Probe.maxLines then
            Probe.lines = Probe.lines + 1
            local push = move:GetCurrentAcceleration()
            Log(string.format("travada: andou %.2fx do normal | empurrando=%s dt=%.1fms vel %.0f->%.0f max %.0f->%.0f modo %s->%s dz=%.1f",
                ratio, (push.X ^ 2 + push.Y ^ 2 > 1) and "sim" or "nao", dt * 1000, old.v, now.v, old.max, now.max, tostring(old.mode), tostring(now.mode), now.z - old.z))
        end
    end
    if Probe.t >= Probe.need then ProbeEnd() end
end

------------------------------------------------------------------ LOOP

local function Tick()
    local pc, remote = Controllers()
    if not pc then return end
    local role = Role(pc)
    if role ~= lastRole then
        lastRole, Players, Client, Me = role, {}, { restarts = 0 }, { dead = {} }
        Keep.out, Keep.up, Keep.uploaded = {}, nil, {}
        LocalSave.uploadedFor, LocalSave.down = nil, nil
        Log("Papel neste PC: " .. tostring(role))
        ProbeReset()
    end
    if role == "host" or role == "cliente" then
        Try("Gancho das roupas", HookWear)
        Try("Correio", function() HookMail(role) end)
        Try("Conferir roupas", CheckWear)
        Try("Golpes", function() HookFight(role) end)
        if role == "cliente" then Mail.me = pc end
    end
    if role == "host" then HostTick(pc, remote)
    elseif role == "cliente" then
        ClientTick(pc)
        if Valid(pc) then Try("Progresso", function() Mail.progTick(pc) end) end
        if Valid(pc) then Try("AppData", function() Keep.upload(pc) end) end    -- manda o personagem local ao host
        -- mede as travadinhas sozinho, uma vez, depois de um tempo de jogo
        if Client.done and not Mail.probed and os.clock() - Client.arrived > 40 then
            Mail.probed = true
            ProbeReset()
            Probe.done = false
        end
        if Valid(PawnOf(pc)) then Try("Recados", function() SendMail(pc) end) end
        if Client.done and not Client.smooth then
            Client.smooth = true
            -- espera a arma chegar antes de processar o aviso de que ela foi equipada
            Try("Avisos", function() KSL():ExecuteConsoleCommand(pc, "net.DelayUnmappedRPCs 1", pc) end)
        end
    end
end

-- Cronometra o proprio mod: se ele pesar, aparece no log.
local Cost = { n = 0, sum = 0, max = 0, heavy = 0 }
local function SafeTick()
    local t = os.clock()
    Try("Tick", Tick)
    local ms = (os.clock() - t) * 1000
    Cost.n, Cost.sum, Cost.max = Cost.n + 1, Cost.sum + ms, math.max(Cost.max, ms)
    if ms > 8 and Cost.heavy < 10 then
        Cost.heavy = Cost.heavy + 1
        Log(string.format("Checagem pesada: %.0f ms", ms))
    end
    if Cost.n == 60 then
        Log(string.format("Peso do mod no ultimo minuto: media %.1f ms, pior %.0f ms", Cost.sum / 60, Cost.max))
        Cost.n, Cost.sum, Cost.max = 0, 0, 0
        Cost.reports = (Cost.reports or 0) + 1
        if Cost.reports >= 10 then
            Cost.n = 61
        end
    end
end

local function Info()
    local pc, remote = Controllers()
    Log("===== MPFix v" .. VERSION .. " =====")
    Log("Papel: " .. tostring(pc and Role(pc)) .. " | jogadores remotos: " .. #remote)
    local all = { pc }
    for _, r in ipairs(remote) do all[#all + 1] = r end
    for _, c in ipairs(all) do
        Log("  " .. Name(c) .. " -> " .. Name(PawnOf(c)) .. " | confirmado: " .. Name(Obj(c, "AcknowledgedPawn")))
        if Valid(PawnOf(c)) then Log("    " .. Movement(PawnOf(c))) end
    end
end

-- F6: host libera novas tentativas; cliente religa os controles.
local function Retry()
    Log("F6: tentando de novo")
    for _, st in pairs(Players) do
        st.attempts, st.lastAttempt, st.gaveUp, st.acks, st.acked = 0, -1000, nil, 0, false
        st.lost = st.lost and -1000 or nil
    end
    Client = { restarts = 0 }
    local pc = Controllers()
    local pawn = pc and PawnOf(pc)
    if lastRole == "host" and pc and (not Valid(pawn) or IsDead(pawn)) then Try("Renascer", function() HostRespawn(pc) end) end
    if lastRole ~= "solo" and IsPlayerCharacter(pawn) and not IsDead(pawn) then Release(pc, pawn) end
    Tick()
    Info()
    if lastRole == "host" then Try("IA", AICensus) end
    if lastRole == "cliente" then
        ProbeReset()
        Probe.done = false
        Log("Medindo as travadinhas: corra em linha reta por uns 15 segundos")
    end
end

local function OnGameThread(label, fn)
    return function() ExecuteInGameThread(function() Try(label, fn) end) end
end

RegisterKeyBind(Key.F6, OnGameThread("F6", Retry))
RegisterConsoleCommandHandler("mpfix", function() Try("mpfix", Retry); return true end)
RegisterConsoleCommandHandler("mpinfo", function() Try("mpinfo", Info); return true end)

-- Objetos do Unreal so podem ser usados na thread do jogo.
if LoopInGameThreadWithDelay then
    LoopInGameThreadWithDelay(Config.LoopMs, SafeTick)
    LoopInGameThreadWithDelay(50, function()
        local ok, err = pcall(QuickGuard)
        if not ok and not Me.guardFailed then Me.guardFailed = true; Log("ERRO Vigia: " .. tostring(err)) end
    end)
else
    local busy = false
    LoopAsync(Config.LoopMs, function()
        if not busy then
            busy = true
            ExecuteInGameThread(function() SafeTick(); busy = false end)
        end
        return false
    end)
end

if LoopInGameThreadAfterFrames and EngineTickAvailable ~= false then
    LoopInGameThreadAfterFrames(1, function()
        local held, why = pcall(HoldFrame)
        if not held and not Hold.failed then Hold.failed = true; Log("ERRO Segurar: " .. tostring(why)) end
        local ok, err = pcall(ProbeFrame)
        if not ok then Probe.done = true; Log("ERRO na medicao (desligada): " .. tostring(err)) end
    end)
end

Log("v" .. VERSION .. " carregado | F6 = tentar de novo | console: mpinfo, mpfix")
