--[[
    Wargames Reglas - Sincronización de reglas entre oficiales (SOLO CON BOTONES, nada automático)
      * "Enviar mis reglas a los oficiales": manda todas tus categorías por la hermandad. A cada oficial conectado
        con el addon le sale una ventana para ACEPTAR o RECHAZAR; nada se cambia sin aceptar.
      * "Buscar oficiales con reglas": pregunta quién tiene reglas; salen en una lista con cuántas categorías y la
        fecha de su último cambio, y con "Recibir" pides las suyas (también hay que aceptarlas al llegar).
      * Solo cuenta lo que mandan los oficiales: rangos de la hermandad hasta el que elijas, o nombres de confianza.
      * Antes de aplicar se guarda una copia de tus reglas: "Deshacer la última" las devuelve.
      * Las categorías que solo tienes tú no se borran al recibir.
    Addon creado para Eternal Reapers por Kiljaiden - Comunidad Wargames.
]]
local RS = WargamesReglas
local PREFIX = "RSS1"
local CHUNK = 100   -- letras de texto por mensaje (codificado cabe de sobra en 255)
local format = string.format

local Sync = { peers = {}, incoming = {}, roster = {} }
RS.Sync = Sync

local function Print(m) RS.Print(m) end
local function Me() return UnitName("player") end

local function cfg()
    RS.db.sync = RS.db.sync or {}
    local s = RS.db.sync
    if s.enabled == nil then s.enabled = true end
    if s.maxRank == nil then s.maxRank = 1 end
    s.trusted = s.trusted or ""
    s.log = s.log or {}
    return s
end

local function Log(text)
    local s = cfg()
    table.insert(s.log, 1, date("%d/%m %H:%M") .. "  " .. text)
    while #s.log > 12 do table.remove(s.log) end
    if RS.Refrescar then RS:Refrescar() end
end

-------------------------------------------------------------------------------
-- Quién es oficial
-------------------------------------------------------------------------------
local function UpdateRoster()
    wipe(Sync.roster)
    for i = 1, GetNumGuildMembers(true) do
        local name, _, rankIndex = GetGuildRosterInfo(i)
        if name then Sync.roster[name] = rankIndex end
    end
end

local function Trusted(name)
    for n in (cfg().trusted or ""):gmatch("[^,%s]+") do if n:lower() == (name or ""):lower() then return true end end
    return false
end

function Sync:IsOfficer(name)
    if Trusted(name) then return true end
    local r
    if name == Me() then r = select(3, GetGuildInfo("player")) else r = Sync.roster[name] end
    return r ~= nil and r <= (cfg().maxRank or 1)
end

-------------------------------------------------------------------------------
-- Envío con pausa (para no desconectar a nadie)
-------------------------------------------------------------------------------
local cola, espera = {}, 0
local colaF = CreateFrame("Frame")
colaF:Hide()
colaF:SetScript("OnUpdate", function(self, el)
    espera = espera - el
    if espera > 0 then return end
    local m = table.remove(cola, 1)
    if not m then self:Hide() return end
    SendAddonMessage(PREFIX, m[1], m[2], m[3])
    espera = 0.12
end)
local function Send(msg, canal, destino)
    cola[#cola + 1] = { msg, canal, destino }
    colaF:Show()
end

local function Enc(s) return (tostring(s or ""):gsub("~", "~~"):gsub("\r", ""):gsub("\n", "~n"):gsub("|", "~p")) end
local function Dec(s)
    return (tostring(s or ""):gsub("~(.)", function(c) if c == "n" then return "\n" elseif c == "p" then return "|" else return c end end))
end

-------------------------------------------------------------------------------
-- Paquete con todas mis reglas
-------------------------------------------------------------------------------
local function LastChange()
    local last = 0
    for _, m in pairs(RS.db.meta or {}) do if not m.del and (m.ts or 0) > last then last = m.ts end end
    return last
end

function Sync:SendAll(canal, destino)
    local id = tostring(time() % 100000) .. math.random(10, 99)
    local cats = RS.db.cats
    Send(format("B|%s|%d", id, #cats), canal, destino)
    for _, c in ipairs(cats) do
        local text = RS.db.rules[c.key] or ""
        local parts = {}
        for i = 1, #text, CHUNK do parts[#parts + 1] = text:sub(i, i + CHUNK - 1) end
        local m = (RS.db.meta or {})[c.key] or {}
        Send(format("K|%s|%s|%d|%s|%s|%d|%d", id, Enc(c.key), m.ts or 0, Enc(c.name), Enc(c.icon), c.base and 1 or 0, #parts), canal, destino)
        for i, t in ipairs(parts) do Send(format("T|%s|%s|%d|%s", id, Enc(c.key), i, Enc(t)), canal, destino) end
    end
    Send("E|" .. id, canal, destino)
end

-- Botón: mandar mis reglas a todos los oficiales conectados
function Sync:Broadcast()
    if not IsInGuild() then Print("No estás en una hermandad.") return end
    if not Sync:IsOfficer(Me()) then Print("Solo los oficiales (o los nombres de confianza) pueden enviar reglas.") return end
    Sync:SendAll("GUILD")
    Log("Enviaste tus reglas a los oficiales (" .. #RS.db.cats .. " categorías).")
    Print("Reglas enviadas. A cada oficial con el addon le saldrá una ventana para aceptarlas.")
end

-- Botón: preguntar quién tiene reglas
function Sync:Discover()
    if not IsInGuild() then Print("No estás en una hermandad.") return end
    wipe(Sync.peers)
    GuildRoster()
    Send("R", "GUILD")
    Sync.discoverAt = time()
    Print("Buscando oficiales con Wargames Reglas...")
    if RS.Refrescar then RS:Refrescar() end
end

-- Botón: pedir las reglas de un oficial concreto
function Sync:Request(name)
    Send("Q", "WHISPER", name)
    Print("Pidiendo las reglas de " .. name .. "...")
end

-------------------------------------------------------------------------------
-- Aplicar lo recibido (siempre con confirmación)
-------------------------------------------------------------------------------
StaticPopupDialogs["WARGAMESREGLAS_SYNC"] = {
    text = "%s", button1 = ACCEPT, button2 = CANCEL, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnAccept = function(self) if self.data then Sync:Apply(self.data) end end,
    OnCancel = function(self) if self.data then Log("Rechazaste las reglas de " .. self.data.from .. ".") end end,
}

local function Copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = Copy(v) end
    return o
end

function Sync:Apply(pkg)
    cfg().backup = { t = time(), from = pkg.from, cats = Copy(RS.db.cats), rules = Copy(RS.db.rules), meta = Copy(RS.db.meta or {}) }
    RS.db.meta = RS.db.meta or {}
    local n = 0
    for _, rc in ipairs(pkg.cats) do
        local c = RS:Cat(rc.key)
        if not c then
            c = { key = rc.key, name = rc.name, icon = rc.icon, base = rc.base or nil }
            table.insert(RS.db.cats, c)
        else
            c.name = rc.name ~= "" and rc.name or c.name
            if rc.icon ~= "" then c.icon = rc.icon end
        end
        RS.db.rules[rc.key] = table.concat(rc.parts)
        RS.db.meta[rc.key] = { ts = rc.ts, by = pkg.from }
        n = n + 1
    end
    Log(format("Aceptaste las reglas de %s (%d categorías).", pkg.from, n))
    Print(format("Reglas de %s aplicadas (%d categorías). Si no te convencen: /rs sync → Deshacer la última.", pkg.from, n))
    if RS.RefrescarNav and RS.db then pcall(RS.RefrescarNav, RS) end
    if RS.Refrescar then RS:Refrescar() end
end

function Sync:Undo()
    local b = cfg().backup
    if not b then Print("No hay nada que deshacer.") return end
    RS.db.cats, RS.db.rules, RS.db.meta = b.cats, b.rules, b.meta
    cfg().backup = nil
    Log("Deshiciste la sincronización con " .. (b.from or "?") .. ".")
    if RS.RefrescarNav then pcall(RS.RefrescarNav, RS) end
    if RS.Refrescar then RS:Refrescar() end
end

local function Ask(pkg)
    -- resumen: qué categorías cambian
    local nuevas, cambian, iguales = 0, 0, 0
    for _, rc in ipairs(pkg.cats) do
        local local_ = RS.db.rules[rc.key]
        local texto = table.concat(rc.parts)
        if local_ == nil then nuevas = nuevas + 1 elseif local_ == texto then iguales = iguales + 1 else cambian = cambian + 1 end
    end
    if nuevas + cambian == 0 then
        Print(pkg.from .. " te ha enviado sus reglas: son iguales a las tuyas.")
        Log("Reglas de " .. pkg.from .. ": iguales a las tuyas.")
        return
    end
    local d = StaticPopup_Show("WARGAMESREGLAS_SYNC", format(
        "%s te envía sus reglas de Wargames Reglas.\n\n%d categorías nuevas, %d con cambios, %d iguales.\n\n¿Aplicarlas? (se guarda una copia de las tuyas)",
        pkg.from, nuevas, cambian, iguales))
    if d then d.data = pkg; d:SetFrameStrata("FULLSCREEN_DIALOG") end
end

-------------------------------------------------------------------------------
-- Mensajes
-------------------------------------------------------------------------------
local function OnAddon(prefix, msg, canal, emisor)
    if prefix ~= PREFIX or emisor == Me() then return end
    local s = cfg()
    local tipo = msg:sub(1, 1)
    if tipo == "R" then
        -- alguien busca reglas: contesto con un resumen (no se manda nada más sin que lo pidan)
        if s.enabled and Sync:IsOfficer(Me()) then
            Send(format("S|%d|%d", #RS.db.cats, LastChange()), "WHISPER", emisor)
        end
    elseif tipo == "S" then
        local n, ts = msg:match("^S|(%d+)|(%d+)$")
        if n and Sync:IsOfficer(emisor) then
            Sync.peers[emisor] = { n = tonumber(n), ts = tonumber(ts), seen = time() }
            if RS.Refrescar then RS:Refrescar() end
        end
    elseif tipo == "Q" then
        -- me piden mis reglas (un oficial pulsó "Recibir")
        if not s.enabled then return end
        if not Sync:IsOfficer(Me()) then return end
        if not Sync:IsOfficer(emisor) then return end
        Sync:SendAll("WHISPER", emisor)
        Log(emisor .. " te pidió tus reglas y se las enviaste.")
    elseif tipo == "B" then
        local id, n = msg:match("^B|([^|]+)|(%d+)$")
        -- por la hermandad solo lo reciben los oficiales; por susurro, quien lo pidió
        if id and s.enabled and Sync:IsOfficer(emisor) and (canal ~= "GUILD" or Sync:IsOfficer(Me())) then
            Sync.incoming[emisor .. id] = { from = emisor, total = tonumber(n), cats = {}, byKey = {} }
        end
    elseif tipo == "K" then
        local id, key, ts, name, icon, base, partes = msg:match("^K|([^|]+)|([^|]*)|(%d+)|([^|]*)|([^|]*)|(%d)|(%d+)$")
        local pkg = id and Sync.incoming[emisor .. id]
        if pkg then
            local rc = { key = Dec(key), ts = tonumber(ts), name = Dec(name), icon = Dec(icon), base = base == "1",
                         total = tonumber(partes), parts = {} }
            pkg.cats[#pkg.cats + 1] = rc
            pkg.byKey[rc.key] = rc
        end
    elseif tipo == "T" then
        local id, key, i, t = msg:match("^T|([^|]+)|([^|]*)|(%d+)|(.*)$")
        local pkg = id and Sync.incoming[emisor .. id]
        local rc = pkg and pkg.byKey[Dec(key)]
        if rc then rc.parts[tonumber(i)] = Dec(t) end
    elseif tipo == "E" then
        local id = msg:match("^E|(.+)$")
        local pkg = id and Sync.incoming[emisor .. id]
        if not pkg then return end
        Sync.incoming[emisor .. id] = nil
        -- ¿llegó todo?
        local ok = #pkg.cats == pkg.total
        for _, rc in ipairs(pkg.cats) do
            for k = 1, rc.total do if not rc.parts[k] then ok = false end end
        end
        if not ok then
            Print("Las reglas de " .. emisor .. " llegaron incompletas. Pídeselas otra vez.")
            Log("Reglas de " .. emisor .. ": llegaron incompletas.")
            return
        end
        Ask(pkg)
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("GUILD_ROSTER_UPDATE")
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" then OnAddon(...) else UpdateRoster() end
end)

function RS.SyncInit()
    cfg()
    if IsInGuild() then GuildRoster() end
end

-------------------------------------------------------------------------------
-- Página "Sincronización"
-------------------------------------------------------------------------------
function RS.CrearSync(p)
    local U = RS.UI
    local C = U.C
    U.Cabecera(p, "Interface\\Icons\\Spell_Holy_PrayerOfHealing02", "Sincronización entre oficiales",
        "Comparte las reglas con los oficiales de la hermandad. Solo con botones: nada se envía ni se cambia solo.")
    -- opciones
    local o = U.Tarjeta(p, "QUIÉN CUENTA COMO OFICIAL")
    o:SetPoint("TOPLEFT", 0, -54); o:SetPoint("RIGHT", p, "CENTER", -6, 0); o:SetHeight(190)
    p.activo = U.Casilla(o, "Permitir la sincronización", function() return cfg().enabled end, function(v) cfg().enabled = v end,
        "Apagado: no contestas a nadie y no te salen ventanas con reglas de otros.")
    p.activo:SetPoint("TOPLEFT", 12, -34)
    local lr = U.Texto(o, 11, C.tenue, U.FUENTE2); lr:SetPoint("TOPLEFT", p.activo, "BOTTOMLEFT", 0, -14)
    lr:SetText("Rangos de la hermandad que son oficiales (hasta):")
    local function RankItems()
        local items = {}
        local n = (GuildControlGetNumRanks and GuildControlGetNumRanks()) or 0
        for i = 1, math.max(n, 1) do
            local nombre = GuildControlGetRankName and GuildControlGetRankName(i) or ("Rango " .. i)
            items[#items + 1] = { key = i - 1, text = (nombre ~= "" and nombre or ("Rango " .. i)) .. (i == 1 and " (maestro)" or "") }
        end
        return items
    end
    p.rango = U.Selector(o, 220, RankItems(), function() return cfg().maxRank end, function(k) cfg().maxRank = k end)
    p.rango:SetPoint("TOPLEFT", lr, "BOTTOMLEFT", 0, -4)
    local lt = U.Texto(o, 11, C.tenue, U.FUENTE2); lt:SetPoint("TOPLEFT", p.rango, "BOTTOMLEFT", 0, -10)
    lt:SetText("Nombres de confianza (separados por comas):")
    p.confianza = U.Caja(o, 10, "Nombre1, Nombre2")
    p.confianza:SetPoint("TOPLEFT", lt, "BOTTOMLEFT", 0, -4); p.confianza:SetPoint("RIGHT", -12, 0)
    p.confianza.onChange = function(v) cfg().trusted = U.Trim(v) end

    -- acciones
    local a = U.Tarjeta(p, "SINCRONIZAR")
    a:SetPoint("TOPLEFT", p, "TOP", 6, -54); a:SetPoint("RIGHT", 0, 0); a:SetHeight(190)
    p.yo = U.Texto(a, 12, C.texto, U.FUENTE2); p.yo:SetPoint("TOPLEFT", 12, -32); p.yo:SetPoint("RIGHT", -12, 0)
    local enviar = U.Boton(a, "ENVIAR MIS REGLAS A LOS OFICIALES", 280, 30, function() Sync:Broadcast() end, "naranja")
    enviar:SetPoint("TOPLEFT", 12, -58)
    enviar.tip = "Manda todas tus categorías. A cada oficial conectado con Wargames Reglas le sale una ventana para aceptarlas o no."
    local buscar = U.Boton(a, "Buscar oficiales con reglas", 280, 28, function() Sync:Discover() end, "acento")
    buscar:SetPoint("TOPLEFT", enviar, "BOTTOMLEFT", 0, -8)
    buscar.tip = "Pregunta por la hermandad quién tiene reglas. Abajo sale la lista y con \"Recibir\" pides las de uno."
    p.deshacer = U.Boton(a, "Deshacer la última", 280, 26, function()
        U.Confirmar("¿Volver a tus reglas de antes de la última sincronización?", function() Sync:Undo() end)
    end, "peligro")
    p.deshacer:SetPoint("TOPLEFT", buscar, "BOTTOMLEFT", 0, -8)

    -- oficiales encontrados
    local l = U.Tarjeta(p, "OFICIALES CON REGLAS")
    l:SetPoint("TOPLEFT", o, "BOTTOMLEFT", 0, -12); l:SetPoint("RIGHT", p, "CENTER", -6, 0); l:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    p.filas = {}
    for i = 1, 7 do
        local f = CreateFrame("Frame", nil, l)
        f:SetHeight(28); f:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 30); f:SetPoint("RIGHT", -10, 0)
        f.t = U.Texto(f, 12, C.texto, U.FUENTE2); f.t:SetPoint("LEFT", 2, 0); f.t:SetPoint("RIGHT", -96, 0)
        f.b = U.Boton(f, "Recibir", 86, 24, function(self) if self.nombre then Sync:Request(self.nombre) end end, "acento")
        f.b:SetPoint("RIGHT", 0, 0)
        f:Hide()
        p.filas[i] = f
    end
    p.vacio = U.Texto(l, 12, C.tenue, U.FUENTE2); p.vacio:SetPoint("TOPLEFT", 12, -34); p.vacio:SetPoint("RIGHT", -12, 0)

    -- historial
    local h = U.Tarjeta(p, "HISTORIAL")
    h:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -12); h:SetPoint("RIGHT", 0, 0); h:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    p.log = U.Texto(h, 11, C.texto, U.FUENTE2); p.log:SetPoint("TOPLEFT", 12, -30); p.log:SetPoint("RIGHT", -12, 0)
    p.log:SetJustifyV("TOP"); p.log:SetSpacing(3)

    function p:Refrescar()
        local c = cfg()
        self.activo:Actualizar(); self.rango:Actualizar()
        self.confianza:SetText(c.trusted or ""); self.confianza:Refrescar(self.confianza)
        local g, rango = GetGuildInfo("player")
        if not g then self.yo:SetText(U.Hex(C.rojo) .. "No estás en una hermandad.|r")
        elseif Sync:IsOfficer(Me()) then self.yo:SetText(U.Hex(C.verde) .. "Eres oficial|r (" .. (rango or "?") .. ") en " .. g .. ": puedes enviar y recibir.")
        else self.yo:SetText(U.Hex(C.oro) .. (rango or "?") .. "|r: no cuentas como oficial; puedes buscar y recibir, no enviar.") end
        if c.backup then self.deshacer:Enable() else self.deshacer:Disable() end
        local lista = {}
        for n, info in pairs(Sync.peers) do lista[#lista + 1] = { n = n, i = info } end
        table.sort(lista, function(x, y) return (x.i.ts or 0) > (y.i.ts or 0) end)
        for i, f in ipairs(self.filas) do
            local e = lista[i]
            if e then
                f.t:SetText(format("%s%s|r  ·  %d categorías  ·  %s", U.Hex(C.naranja), e.n, e.i.n,
                    (e.i.ts or 0) > 0 and ("cambio " .. date("%d/%m %H:%M", e.i.ts)) or "sin fecha"))
                f.b.nombre = e.n
                f:Show()
            else f:Hide() end
        end
        if #lista > 0 then self.vacio:SetText("")
        elseif Sync.discoverAt and time() - Sync.discoverAt < 10 then self.vacio:SetText("Buscando...")
        elseif Sync.discoverAt then self.vacio:SetText("Nadie ha contestado: ningún oficial conectado tiene Wargames Reglas.")
        else self.vacio:SetText("Pulsa \"Buscar oficiales con reglas\" para ver quién las tiene.") end
        local mio = LastChange()
        self.log:SetText((mio > 0 and ("Tu último cambio: " .. date("%d/%m %H:%M", mio) .. "\n\n") or "") ..
            (#c.log > 0 and table.concat(c.log, "\n") or "Todavía no has sincronizado nada."))
    end
end
