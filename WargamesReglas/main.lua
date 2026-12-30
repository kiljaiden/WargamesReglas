--[[
    Wargames Reglas 5.3 (WotLK 3.3.5)
    Guarda las reglas de banda y lánzalas con un botón: alerta de banda (partida en mensajes de 240 caracteres)
    y una ventana emergente para quien tenga el addon, con "He leído y acepto" y recuento de quién aceptó.
      * barra lateral: Inicio, categorías de reglas (las de siempre + las que crees), Buffos de banda
      * editor grande con guardado automático, vista previa de los mensajes y contador
      * canal elegible (aviso de banda, banda, grupo, hermandad, decir); prueba local si no estás en grupo
      * cola de envío (una línea cada 0,3 s) para no desconectarte
    Sin librerías. Antes se llamaba RuleSeparator Eternal Edition; se entiende con quien aún lo tenga (mismos prefijos).
    Addon creado para Eternal Reapers por Kiljaiden - Comunidad Wargames.
]]

WargamesReglas = WargamesReglas or {}
local RS = WargamesReglas
RS.VERSION = "5.4.1"
RS.PREFIX = "RS5"
local OLD_PREFIX = "RS_POPUPS"
local LIMITE = 240

local floor, min, max = math.floor, math.min, math.max
local format = string.format

local BLANCO = "Interface\\Buttons\\WHITE8X8"
local FUENTE = "Fonts\\FRIZQT__.TTF"
local FUENTE2 = "Fonts\\ARIALN.TTF"

-- Paleta: modo oscuro, azul Battle.net y el naranja de Eternal Reapers
local C = {
    fondo   = { 0.043, 0.051, 0.071, 0.98 },
    lateral = { 0.035, 0.040, 0.055, 1 },
    panel   = { 0.075, 0.086, 0.110, 1 },
    panel2  = { 0.110, 0.125, 0.160, 1 },
    hundido = { 0.030, 0.035, 0.048, 1 },
    borde   = { 0.160, 0.190, 0.240, 1 },
    acento  = { 0.00, 0.50, 0.95, 1 },
    naranja = { 0.87, 0.38, 0.01, 1 },
    texto   = { 0.92, 0.94, 0.97, 1 },
    tenue   = { 0.55, 0.60, 0.68, 1 },
    rojo    = { 1.00, 0.35, 0.35, 1 },
    verde   = { 0.35, 0.85, 0.45, 1 },
    oro     = { 1.00, 0.82, 0.25, 1 },
}
local function Hex(c) return format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- Categorías de reglas de siempre (las de la 4.x)
local BASE_CATS = {
    { key = "guild", name = "Reglas de la hermandad", icon = "Interface\\Icons\\INV_Misc_Note_02" },
    { key = "icc",   name = "Ciudadela (ICC)",        icon = "Interface\\Icons\\Achievement_Boss_LichKing" },
    { key = "hero",  name = "ICC heroico",            icon = "Interface\\Icons\\Spell_Shadow_RaiseDead" },
    { key = "arma",  name = "Armas de LK",            icon = "Interface\\Icons\\INV_Sword_122" },
    { key = "sr",    name = "Sagrario Rubí (SR)",     icon = "Interface\\Icons\\Achievement_Boss_Halion" },
    { key = "toc",   name = "Prueba del Cruzado",     icon = "Interface\\Icons\\Achievement_Reputation_ArgentCrusader" },
    { key = "raid",  name = "Otras bandas",           icon = "Interface\\Icons\\INV_Misc_Bone_TaunkaHelmet_01" },
}
local ICONOS_NUEVAS = {
    "Interface\\Icons\\INV_Misc_Note_01", "Interface\\Icons\\INV_Misc_Book_09", "Interface\\Icons\\Ability_Warrior_BattleShout",
    "Interface\\Icons\\Spell_Holy_AuraMastery", "Interface\\Icons\\INV_Misc_Head_Dragon_01",
}

-- Campos de buffos (section1/section2 venían de una versión intermedia y se conservan)
local BUFFS = {
    { key = "fragmentador",      label = "Fragmentador",                    tag = "Fragmentador" },
    { key = "agonia",            label = "Misiones de Agonía",              tag = "Misiones Agonía" },
    { key = "reyes_salva",       label = "Paladines: Reyes / Salvaguardia", tag = "Paladines [Reyes / Salva]" },
    { key = "poderio_sabiduria", label = "Paladines: Poderío / Sabiduría",  tag = "Paladines [Poderío / Sabiduría]" },
    { key = "section1",          label = "Bendiciones detalladas",          tag = "Bendiciones", multi = true },
    { key = "section2",          label = "Nota para chamanes / tótems",     tag = "Nota" },
    { key = "otros",             label = "Otros buffos / notas",            tag = "Otros", multi = true },
}

RS.CANALES = {
    { key = "RAID_WARNING", text = "Aviso de banda" },
    { key = "RAID",         text = "Banda" },
    { key = "PARTY",        text = "Grupo" },
    { key = "GUILD",        text = "Hermandad" },
    { key = "SAY",          text = "Decir" },
}

-------------------------------------------------------------------------------
-- Utilidades
-------------------------------------------------------------------------------
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff0080f2[Wargames Reglas]|r " .. tostring(msg)) end
RS.Print = Print
local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function EnBanda() return GetNumRaidMembers() > 0 end
local function EnGrupo() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end
local function TieneRango()
    if EnBanda() then return IsRaidLeader() or IsRaidOfficer() end
    return false
end

-- Parte el texto en mensajes de chat: cada línea es un párrafo; las palabras se juntan hasta LIMITE caracteres
function RS:Partir(texto)
    local mensajes = {}
    for linea in tostring(texto or ""):gmatch("[^\r\n]+") do
        local actual = ""
        for palabra in linea:gmatch("%S+") do
            while #palabra > LIMITE do
                if actual ~= "" then mensajes[#mensajes + 1] = actual; actual = "" end
                mensajes[#mensajes + 1] = palabra:sub(1, LIMITE)
                palabra = palabra:sub(LIMITE + 1)
            end
            if actual == "" then actual = palabra
            elseif #actual + 1 + #palabra <= LIMITE then actual = actual .. " " .. palabra
            else mensajes[#mensajes + 1] = actual; actual = palabra end
        end
        if actual ~= "" then mensajes[#mensajes + 1] = actual end
    end
    return mensajes
end

-------------------------------------------------------------------------------
-- Datos (WargamesReglasDB). La 4.x guardaba con AceDB: WargamesReglasDB.profiles.Default.{rules,buffs,general}
-------------------------------------------------------------------------------
local function Defaults()
    local d = {
        version = 5, rules = {}, buffs = {}, cats = {},
        general = { guildName = "Eternal Reapers", discord = "", canal = "RAID_WARNING", popup = true, recibir = true, pos = nil },
        ultimo = nil,
    }
    for _, c in ipairs(BASE_CATS) do
        d.cats[#d.cats + 1] = { key = c.key, name = c.name, icon = c.icon, base = true }
        d.rules[c.key] = ""
    end
    for _, b in ipairs(BUFFS) do d.buffs[b.key] = "" end
    return d
end

local function Cargar()
    local old = WargamesReglasDB
    if type(old) == "table" and old.version == 5 then
        RS.db = old
    else
        local d = Defaults()
        if type(old) == "table" and type(old.profiles) == "table" then
            local p = old.profiles.Default
            if not p then for _, v in pairs(old.profiles) do p = v; break end end
            if p then
                for k, v in pairs(p.rules or {}) do d.rules[k] = v end
                for k, v in pairs(p.buffs or {}) do d.buffs[k] = v end
                for k, v in pairs(p.general or {}) do d.general[k] = v end
            end
            RS.migrado = true
        end
        WargamesReglasDB = d
        RS.db = d
    end
    -- completar lo que falte (actualizaciones futuras)
    local def = Defaults()
    for k, v in pairs(def.general) do if RS.db.general[k] == nil then RS.db.general[k] = v end end
    for k, v in pairs(def.buffs) do if RS.db.buffs[k] == nil then RS.db.buffs[k] = v end end
    for _, c in ipairs(RS.db.cats) do if RS.db.rules[c.key] == nil then RS.db.rules[c.key] = "" end end
end

function RS:Cat(key)
    for i, c in ipairs(RS.db.cats) do if c.key == key then return c, i end end
end

-- (5.1) Marca la hora del último cambio de una categoría (la sincronización entre oficiales se guía por ella)
function RS:Touch(key, borrada)
    RS.db.meta = RS.db.meta or {}
    RS.db.meta[key] = { ts = time(), by = UnitName("player"), del = borrada or nil }
    if RS.OnLocalChange then RS.OnLocalChange(key) end
end

-------------------------------------------------------------------------------
-- Cola de envío: una línea cada 0,3 s (chat) y mensajes de addon sin pausa larga
-------------------------------------------------------------------------------
local cola = {}
local colaFrame = CreateFrame("Frame")
colaFrame:Hide()
local espera = 0
colaFrame:SetScript("OnUpdate", function(self, el)
    espera = espera - el
    if espera > 0 then return end
    local m = table.remove(cola, 1)
    if not m then self:Hide() return end
    if m.addon then
        SendAddonMessage(RS.PREFIX, m.text, m.canal, m.destino)
        espera = 0.05
    elseif m.canal == "LOCAL" then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff7f00[Prueba]|r " .. m.text)
        espera = 0
    else
        SendChatMessage(m.text, m.canal)
        espera = 0.3
    end
end)
local function Encolar(text, canal, addon, destino)
    table.insert(cola, { text = text, canal = canal, addon = addon, destino = destino })
    colaFrame:Show()
end

-------------------------------------------------------------------------------
-- Lanzar
-------------------------------------------------------------------------------
local function CanalReal(canal)
    if canal == "RAID_WARNING" then
        if not EnBanda() then return EnGrupo() and "PARTY" or "LOCAL" end
        if not TieneRango() then return "RAID", "Sin rango de líder o asistente: se envía por /banda." end
        return "RAID_WARNING"
    end
    if canal == "RAID" then return EnBanda() and "RAID" or (EnGrupo() and "PARTY" or "LOCAL") end
    if canal == "PARTY" then return EnGrupo() and "PARTY" or "LOCAL" end
    if canal == "GUILD" then return IsInGuild() and "GUILD" or "LOCAL" end
    return canal
end

local lanzamientos = 0
function RS:Lanzar(texto, titulo)
    texto = Trim(texto)
    if texto == "" then Print("No hay nada escrito en esa sección.") return end
    local canal, aviso = CanalReal(RS.db.general.canal)
    if aviso then Print(aviso) end
    if canal == "LOCAL" then Print("No estás en grupo: así se vería (solo tú lo ves).") end
    for _, m in ipairs(RS:Partir(texto)) do Encolar(m, canal) end
    -- ventana emergente para quien tenga el addon
    if RS.db.general.popup and EnGrupo() then
        lanzamientos = lanzamientos + 1
        local id = format("%d%d", time() % 100000, lanzamientos)
        local cuerpo = texto:gsub("|", "/")
        local trozos = {}
        local tam = 220
        for i = 1, #cuerpo, tam do trozos[#trozos + 1] = cuerpo:sub(i, i + tam - 1) end
        local grupo = EnBanda() and "RAID" or "PARTY"
        Encolar(format("H|%s|%d|%s", id, #trozos, (titulo or "Reglas"):gsub("|", "/"):sub(1, 60)), grupo, true)
        for i, t in ipairs(trozos) do Encolar(format("C|%s|%d|%s", id, i, t), grupo, true) end
        RS.db.ultimo = { id = id, titulo = titulo or "Reglas", ts = time(), total = max(GetNumRaidMembers(), GetNumPartyMembers() + 1) - 1, acepta = {} }
        if RS.Refrescar then RS:Refrescar() end
    end
end

function RS:LanzarCategoria(key)
    local c = RS:Cat(key)
    if not c then return false end
    RS:Lanzar(RS.db.rules[key], c.name)
    return true
end

function RS:TextoBuffos()
    local b = RS.db.buffs
    local lineas = { "===== ASIGNACIONES DE BUFFOS Y ROLES =====" }
    for _, f in ipairs(BUFFS) do
        local v = Trim(b[f.key])
        if v ~= "" then
            v = v:gsub("[\r\n]+", " / ")
            lineas[#lineas + 1] = "• " .. f.tag .. ": " .. v
        elseif not f.multi and f.key ~= "section2" then
            lineas[#lineas + 1] = "• " .. f.tag .. ": Por asignar"
        end
    end
    lineas[#lineas + 1] = "=========================================="
    return table.concat(lineas, "\n")
end

function RS:LanzarDiscord()
    local dc = Trim(RS.db.general.discord)
    if dc == "" then Print("No has guardado el enlace de Discord (Inicio).") return end
    local canal = CanalReal(RS.db.general.canal)
    Encolar(">> Discord de " .. (RS.db.general.guildName or "la hermandad") .. " <<", canal)
    Encolar(dc, canal)
end

-------------------------------------------------------------------------------
-- Ventana emergente recibida
-------------------------------------------------------------------------------
local Popup
local function Plano(f, bg, borde)
    f:SetBackdrop({ bgFile = BLANCO, edgeFile = BLANCO, edgeSize = 1 })
    f:SetBackdropColor(unpack(bg or C.panel))
    f:SetBackdropBorderColor(unpack(borde or C.borde))
end
local function Texto(padre, tam, color, fuente, flags)
    local t = padre:CreateFontString(nil, "OVERLAY")
    t:SetFont(fuente or FUENTE, tam or 12, flags or "")
    t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 0.8)
    local c = color or C.texto
    t:SetTextColor(c[1], c[2], c[3])
    t:SetJustifyH("LEFT")
    return t
end
local function Textura(padre, capa, color)
    local t = padre:CreateTexture(nil, capa or "ARTWORK")
    t:SetTexture(BLANCO)
    if color then t:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
    return t
end
local function Boton(padre, texto, ancho, alto, onClick, tipo)
    local b = CreateFrame("Button", nil, padre)
    b:SetWidth(ancho or 100); b:SetHeight(alto or 26)
    local bg = (tipo == "acento" and { 0.00, 0.33, 0.66, 1 }) or (tipo == "naranja" and { 0.45, 0.20, 0.02, 1 })
        or (tipo == "peligro" and { 0.38, 0.10, 0.12, 1 }) or C.panel2
    local bd = (tipo == "acento" and C.acento) or (tipo == "naranja" and C.naranja) or (tipo == "peligro" and C.rojo) or C.borde
    Plano(b, bg, bd)
    b.texto = Texto(b, 11, C.texto)
    b.texto:SetPoint("CENTER", 0, 0); b.texto:SetJustifyH("CENTER")
    b.texto:SetText(texto)
    local hl = Textura(b, "HIGHLIGHT", { 1, 1, 1, 0.08 }); hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(1, 1, 1, 0.6)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.texto:GetText(), 1, 1, 1)
            GameTooltip:AddLine(self.tip, 0.8, 0.8, 0.8, true); GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(bd)); GameTooltip:Hide() end)
    function b:SetLabel(t) self.texto:SetText(t) end
    return b
end

-- Cuadro de texto con desplazamiento fino (editor de reglas, pop-up)
local nScroll = 0
local function AreaTexto(padre, soloLectura)
    nScroll = nScroll + 1
    local caja = CreateFrame("Frame", nil, padre)
    Plano(caja, C.hundido, C.borde)
    local sf = CreateFrame("ScrollFrame", "WargamesReglasScroll" .. nScroll, caja)
    sf:SetPoint("TOPLEFT", 8, -8); sf:SetPoint("BOTTOMRIGHT", -16, 8)
    local eb = CreateFrame("EditBox", "WargamesReglasEdit" .. nScroll, sf)
    eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetMaxLetters(0)
    eb:SetFont(FUENTE2, 14, ""); eb:SetTextColor(unpack(C.texto))
    eb:SetWidth(400)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
    eb:SetScript("OnUpdate", function(self, el) ScrollingEdit_OnUpdate(self, el, sf) end)
    if soloLectura then eb:EnableMouse(false) end
    sf:SetScrollChild(eb)
    sf:SetScript("OnSizeChanged", function(self, w) eb:SetWidth(max(50, w or self:GetWidth())) end)
    -- barra fina
    local barra = CreateFrame("Slider", nil, caja)
    barra:SetOrientation("VERTICAL"); barra:SetWidth(6)
    barra:SetPoint("TOPRIGHT", -5, -8); barra:SetPoint("BOTTOMRIGHT", -5, 8)
    local thumb = barra:CreateTexture(nil, "OVERLAY"); thumb:SetTexture(BLANCO)
    thumb:SetVertexColor(C.acento[1], C.acento[2], C.acento[3], 0.7); thumb:SetWidth(6); thumb:SetHeight(36)
    barra:SetThumbTexture(thumb); barra:SetMinMaxValues(0, 0); barra:SetValue(0); barra:Hide()
    barra:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    sf:SetScript("OnScrollRangeChanged", function(_, _, yr)
        yr = yr or 0
        barra:SetMinMaxValues(0, yr)
        if yr > 1 then barra:Show() else barra:Hide() end
    end)
    sf:SetScript("OnVerticalScroll", function(_, off) barra:SetValue(off) end)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local _, maxV = barra:GetMinMaxValues()
        local v = min(maxV, max(0, self:GetVerticalScroll() - d * 40))
        self:SetVerticalScroll(v); barra:SetValue(v)
    end)
    caja:EnableMouse(true)
    caja:SetScript("OnMouseDown", function() if not soloLectura then eb:SetFocus() end end)
    caja.eb, caja.sf = eb, sf
    eb:SetScript("OnEditFocusGained", function() caja:SetBackdropBorderColor(unpack(C.acento)) end)
    eb:SetScript("OnEditFocusLost", function() caja:SetBackdropBorderColor(unpack(C.borde)) end)
    return caja
end

local recibidos = {}
local function MostrarPopup(titulo, contenido, emisor, id)
    if not Popup then
        Popup = CreateFrame("Frame", "WargamesReglasPopup", UIParent)
        Popup:SetWidth(640); Popup:SetHeight(460); Popup:SetPoint("CENTER", 0, 40)
        Popup:SetFrameStrata("DIALOG"); Popup:SetToplevel(true)
        Plano(Popup, C.fondo, { 0, 0, 0, 1 })
        Popup:EnableMouse(true); Popup:SetMovable(true); Popup:RegisterForDrag("LeftButton")
        Popup:SetScript("OnDragStart", Popup.StartMoving); Popup:SetScript("OnDragStop", Popup.StopMovingOrSizing)
        local linea = Textura(Popup, "ARTWORK", C.naranja); linea:SetHeight(3)
        linea:SetPoint("TOPLEFT", 1, -1); linea:SetPoint("TOPRIGHT", -1, -1)
        local icono = Popup:CreateTexture(nil, "ARTWORK")
        icono:SetWidth(36); icono:SetHeight(36); icono:SetPoint("TOPLEFT", 16, -14)
        icono:SetTexture("Interface\\Icons\\Ability_Warrior_BattleShout"); icono:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        Popup.titulo = Texto(Popup, 17, C.texto); Popup.titulo:SetPoint("TOPLEFT", icono, "TOPRIGHT", 12, -1)
        Popup.sub = Texto(Popup, 11, C.tenue, FUENTE2); Popup.sub:SetPoint("TOPLEFT", Popup.titulo, "BOTTOMLEFT", 0, -4)
        Popup.area = AreaTexto(Popup, true)
        Popup.area:SetPoint("TOPLEFT", 16, -62); Popup.area:SetPoint("BOTTOMRIGHT", -16, 58)
        Popup.area.eb:SetFont(FUENTE2, 15, "")
        Popup.aceptar = Boton(Popup, "HE LEÍDO Y ACEPTO LAS REGLAS", 300, 32, function()
            if Popup.emisor and Popup.id then SendAddonMessage(RS.PREFIX, "A|" .. Popup.id, "WHISPER", Popup.emisor) end
            Popup:Hide()
        end, "acento")
        Popup.aceptar:SetPoint("BOTTOM", 0, 16)
    end
    Popup.emisor, Popup.id = emisor, id
    Popup.titulo:SetText("Reglas: " .. Hex(C.naranja) .. titulo .. "|r")
    Popup.sub:SetText("Enviadas por " .. (emisor or "?") .. "  ·  " .. date("%H:%M"))
    Popup.area.eb:SetText(contenido)
    Popup.area.sf:SetVerticalScroll(0)
    Popup:Show()
    PlaySound("RaidWarning")
end

local function OnAddon(prefix, msg, canal, emisor)
    if emisor == UnitName("player") then return end
    if prefix == OLD_PREFIX then -- versión 4.x
        local tag, content = msg:match("([^:]+):(.*)")
        if tag and RS.db.general.recibir then MostrarPopup(tag:upper(), (content:gsub("@@", "\n")), emisor) end
        return
    end
    if prefix ~= RS.PREFIX then return end
    local tipo = msg:sub(1, 1)
    if tipo == "H" then
        local id, total, titulo = msg:match("^H|([^|]+)|(%d+)|(.*)$")
        if id then recibidos[emisor .. id] = { total = tonumber(total), titulo = titulo, partes = {}, n = 0 } end
    elseif tipo == "C" then
        local id, i, t = msg:match("^C|([^|]+)|(%d+)|(.*)$")
        local r = id and recibidos[emisor .. id]
        if r and not r.partes[tonumber(i)] then
            r.partes[tonumber(i)] = t; r.n = r.n + 1
            if r.n >= r.total then
                recibidos[emisor .. id] = nil
                if RS.db.general.recibir then MostrarPopup(r.titulo, table.concat(r.partes), emisor, id) end
            end
        end
    elseif tipo == "A" then
        local id = msg:match("^A|(.+)$")
        local u = RS.db.ultimo
        if u and u.id == id and not u.acepta[emisor] then
            u.acepta[emisor] = true
            if RS.Refrescar then RS:Refrescar() end
        end
    end
end

-------------------------------------------------------------------------------
-- Menú desplegable y selector planos
-------------------------------------------------------------------------------
local menu
local function AbrirMenu(ancla, items, onPick)
    if not menu then
        menu = CreateFrame("Frame", "WargamesReglasMenu", UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        Plano(menu, C.panel, C.acento)
        menu:EnableMouse(true)
        menu.botones = {}
        tinsert(UISpecialFrames, "WargamesReglasMenu")
    end
    for _, b in ipairs(menu.botones) do b:Hide() end
    for i, it in ipairs(items) do
        local b = menu.botones[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(22)
            local hl = Textura(b, "HIGHLIGHT", { 1, 1, 1, 0.08 }); hl:SetAllPoints()
            b.texto = Texto(b, 12, C.texto, FUENTE2); b.texto:SetPoint("LEFT", 10, 0)
            menu.botones[i] = b
        end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 22); b:SetPoint("RIGHT", -2, 0)
        b.texto:SetText(it.text)
        b:SetScript("OnClick", function() menu:Hide(); onPick(it) end)
        b:Show()
    end
    menu:SetWidth(max(ancla:GetWidth(), 140)); menu:SetHeight(#items * 22 + 4)
    menu:ClearAllPoints(); menu:SetPoint("TOPLEFT", ancla, "BOTTOMLEFT", 0, -2)
    menu:Show()
end

local function Selector(padre, ancho, items, get, set)
    local b = CreateFrame("Button", nil, padre)
    b:SetWidth(ancho); b:SetHeight(26)
    Plano(b, C.hundido, C.borde)
    b.texto = Texto(b, 12, C.texto, FUENTE2); b.texto:SetPoint("LEFT", 10, 0)
    local flecha = Texto(b, 10, C.tenue); flecha:SetPoint("RIGHT", -9, 0); flecha:SetText("v")
    function b:Actualizar()
        for _, it in ipairs(items) do if it.key == get() then self.texto:SetText(it.text) end end
    end
    b:SetScript("OnClick", function(self)
        if menu and menu:IsShown() then menu:Hide() return end
        AbrirMenu(self, items, function(it) set(it.key); self:Actualizar() end)
    end)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(C.acento)) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(C.borde)) end)
    b:Actualizar()
    return b
end

local function Casilla(padre, texto, get, set, tip)
    local cb = CreateFrame("CheckButton", nil, padre)
    cb:SetWidth(16); cb:SetHeight(16)
    Plano(cb, C.hundido, C.borde)
    local marca = Textura(cb, "ARTWORK", C.acento); marca:SetPoint("TOPLEFT", 3, -3); marca:SetPoint("BOTTOMRIGHT", -3, 3)
    cb.lbl = Texto(cb, 12, C.texto, FUENTE2); cb.lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0); cb.lbl:SetText(texto)
    local function upd() if get() then marca:Show() else marca:Hide() end end
    cb:SetScript("OnClick", function() set(not get()); upd() end)
    cb:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(C.acento))
        if tip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(texto, 1, 1, 1); GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true); GameTooltip:Show() end
    end)
    cb:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(C.borde)); GameTooltip:Hide() end)
    cb.Actualizar = upd
    upd()
    return cb
end

local nCaja = 0
local function Caja(padre, ancho, placeholder)
    nCaja = nCaja + 1
    local e = CreateFrame("EditBox", "WargamesReglasCaja" .. nCaja, padre)
    e:SetWidth(ancho); e:SetHeight(26)
    Plano(e, C.hundido, C.borde)
    e:SetFont(FUENTE2, 13, ""); e:SetTextColor(unpack(C.texto))
    e:SetTextInsets(8, 8, 0, 0); e:SetAutoFocus(false); e:SetMaxLetters(250)
    e.ph = Texto(e, 12, C.tenue, FUENTE2); e.ph:SetPoint("LEFT", 9, 0); e.ph:SetText(placeholder or "")
    local function ph(self) if (self:GetText() or "") == "" and not self:HasFocus() then self.ph:Show() else self.ph:Hide() end end
    e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(C.acento)); self.ph:Hide() end)
    e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(C.borde)); ph(self) end)
    e:SetScript("OnTextChanged", function(self) ph(self); if self.onChange then self.onChange(self:GetText()) end end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e.Refrescar = ph
    return e
end

-------------------------------------------------------------------------------
-- Ventana principal
-------------------------------------------------------------------------------
local F
local actual = "inicio"
local NAV_W = 210

StaticPopupDialogs["WARGAMESREGLAS_NOMBRE"] = {
    text = "%s", button1 = ACCEPT, button2 = CANCEL, hasEditBox = 1, maxLetters = 40, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnShow = function(self) local eb = self.editBox or _G[self:GetName() .. "EditBox"]; eb:SetText(self.data and self.data.texto or ""); eb:SetFocus() end,
    OnAccept = function(self)
        local eb = self.editBox or _G[self:GetName() .. "EditBox"]
        if self.data and self.data.fn then self.data.fn(Trim(eb:GetText())) end
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        if p.data and p.data.fn then p.data.fn(Trim(self:GetText())) end
        p:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}
StaticPopupDialogs["WARGAMESREGLAS_CONFIRM"] = {
    text = "%s", button1 = ACCEPT, button2 = CANCEL, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnAccept = function(self) if self.data then self.data() end end,
}
local function PedirNombre(texto, inicial, fn)
    local d = StaticPopup_Show("WARGAMESREGLAS_NOMBRE", texto)
    if d then d.data = { texto = inicial, fn = fn }; local eb = d.editBox or _G[d:GetName() .. "EditBox"]; eb:SetText(inicial or "") end
end
local function Confirmar(texto, fn)
    local d = StaticPopup_Show("WARGAMESREGLAS_CONFIRM", texto)
    if d then d.data = fn end
end

-- Barra lateral --------------------------------------------------------------
local function NavItems()
    local items = {
        { seccion = "GENERAL" },
        { key = "inicio", text = "Inicio", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
        { key = "sync", text = "Sincronización", icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02" },
        { seccion = "REGLAS" },
    }
    for _, c in ipairs(RS.db.cats) do
        items[#items + 1] = { key = "cat:" .. c.key, text = c.name, icon = c.icon, vacia = Trim(RS.db.rules[c.key]) == "" }
    end
    items[#items + 1] = { nueva = true, text = "+ Nueva categoría" }
    items[#items + 1] = { seccion = "BANDA" }
    items[#items + 1] = { key = "buffs", text = "Buffos de banda", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings" }
    return items
end

local function NavBoton(i)
    local b = F.nav[i]
    if b then return b end
    b = CreateFrame("Button", nil, F.lateral)
    b:SetHeight(26)
    b:SetPoint("LEFT", 0, 0); b:SetPoint("RIGHT", 0, 0)
    b.sel = Textura(b, "BACKGROUND", { C.acento[1], C.acento[2], C.acento[3], 0.16 }); b.sel:SetAllPoints()
    b.barra = Textura(b, "ARTWORK", C.acento); b.barra:SetWidth(3); b.barra:SetPoint("TOPLEFT"); b.barra:SetPoint("BOTTOMLEFT")
    b.hl = Textura(b, "HIGHLIGHT", { 1, 1, 1, 0.05 }); b.hl:SetAllPoints()
    b.icono = b:CreateTexture(nil, "ARTWORK"); b.icono:SetWidth(16); b.icono:SetHeight(16); b.icono:SetPoint("LEFT", 14, 0)
    b.icono:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.texto = Texto(b, 12, C.texto, FUENTE2); b.texto:SetPoint("LEFT", b.icono, "RIGHT", 9, 0); b.texto:SetPoint("RIGHT", -18, 0)
    b.punto = Textura(b, "ARTWORK", C.tenue); b.punto:SetWidth(5); b.punto:SetHeight(5); b.punto:SetPoint("RIGHT", -10, 0)
    b:SetScript("OnClick", function(self)
        local it = self.item
        if not it then return end
        if it.nueva then
            PedirNombre("Nombre de la nueva categoría de reglas:", "", function(nombre)
                if nombre == "" then return end
                local key = "c" .. time() .. math.random(100)
                table.insert(RS.db.cats, { key = key, name = nombre, icon = ICONOS_NUEVAS[(#RS.db.cats % #ICONOS_NUEVAS) + 1] })
                RS.db.rules[key] = ""
                RS:Touch(key)
                RS:Mostrar("cat:" .. key)
            end)
        elseif it.key then
            RS:Mostrar(it.key)
        end
    end)
    F.nav[i] = b
    return b
end

function RS:RefrescarNav()
    local y = -12
    for i, it in ipairs(NavItems()) do
        local b = NavBoton(i)
        b.item = it
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, y); b:SetPoint("RIGHT", F.lateral, "RIGHT", 0, 0)
        b:Show()
        if it.seccion then
            if i > 1 then
                y = y - 10
                b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, y); b:SetPoint("RIGHT", F.lateral, "RIGHT", 0, 0)
            end
            b:SetHeight(22); b:EnableMouse(false)
            b.icono:Hide(); b.sel:Hide(); b.barra:Hide(); b.punto:Hide()
            b.texto:ClearAllPoints(); b.texto:SetPoint("LEFT", 16, 0)
            b.texto:SetFont(FUENTE, 9, ""); b.texto:SetText(it.seccion); b.texto:SetTextColor(unpack(C.tenue))
            y = y - 22
        else
            b:SetHeight(26); b:EnableMouse(true)
            b.texto:ClearAllPoints()
            b.texto:SetFont(FUENTE2, 13, "")
            if it.nueva then
                b.icono:Hide()
                b.texto:SetPoint("LEFT", 14, 0)
                b.texto:SetTextColor(unpack(C.acento))
            else
                b.icono:SetTexture(it.icon); b.icono:Show()
                b.texto:SetPoint("LEFT", b.icono, "RIGHT", 9, 0)
                b.texto:SetTextColor(unpack(C.texto))
            end
            b.texto:SetPoint("RIGHT", -18, 0)
            b.texto:SetText(it.text)
            local sel = it.key == actual
            if sel then b.sel:Show(); b.barra:Show() else b.sel:Hide(); b.barra:Hide() end
            if it.vacia then b.punto:Show() else b.punto:Hide() end
            y = y - 26
        end
    end
    for i = #NavItems() + 1, #F.nav do F.nav[i]:Hide() end
end

-- Páginas --------------------------------------------------------------------
local function CabeceraPagina(p, icono, titulo, desc)
    local ic = p:CreateTexture(nil, "ARTWORK"); ic:SetWidth(32); ic:SetHeight(32); ic:SetPoint("TOPLEFT", 0, 0)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); ic:SetTexture(icono)
    local t = Texto(p, 16, C.texto); t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 12, -1); t:SetText(titulo)
    local d = Texto(p, 11, C.tenue, FUENTE2); d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4); d:SetText(desc or "")
    local l = Textura(p, "ARTWORK", C.borde); l:SetHeight(1); l:SetPoint("TOPLEFT", 0, -42); l:SetPoint("TOPRIGHT", 0, -42)
    p.icono, p.titulo, p.desc = ic, t, d
end

local function Tarjeta(padre, titulo)
    local c = CreateFrame("Frame", nil, padre)
    Plano(c, C.panel, C.borde)
    local t = Texto(c, 11, C.acento); t:SetPoint("TOPLEFT", 12, -10); t:SetText(titulo)
    return c
end

-- Inicio
local function CrearInicio(p)
    CabeceraPagina(p, "Interface\\Icons\\INV_Misc_Gear_01", "Inicio", "Datos de la hermandad, opciones y el resultado de la última alerta.")
    local g = RS.db.general
    -- Hermandad
    local h = Tarjeta(p, "HERMANDAD")
    h:SetPoint("TOPLEFT", 0, -54); h:SetPoint("RIGHT", p, "CENTER", -6, 0); h:SetHeight(150)
    local l1 = Texto(h, 11, C.tenue, FUENTE2); l1:SetPoint("TOPLEFT", 12, -32); l1:SetText("Nombre de la hermandad")
    p.guild = Caja(h, 10, "Eternal Reapers")
    p.guild:SetPoint("TOPLEFT", l1, "BOTTOMLEFT", 0, -4); p.guild:SetPoint("RIGHT", -12, 0)
    p.guild.onChange = function(v) g.guildName = Trim(v); F.sub:SetText(RS:Subtitulo()) end
    local l2 = Texto(h, 11, C.tenue, FUENTE2); l2:SetPoint("TOPLEFT", p.guild, "BOTTOMLEFT", 0, -10); l2:SetText("Enlace de Discord")
    p.discord = Caja(h, 10, "https://discord.gg/...")
    p.discord:SetPoint("TOPLEFT", l2, "BOTTOMLEFT", 0, -4); p.discord:SetPoint("RIGHT", -96, 0)
    p.discord.onChange = function(v) g.discord = Trim(v) end
    local lanzarDc = Boton(h, "Lanzar", 76, 26, function() RS:LanzarDiscord() end, "acento")
    lanzarDc:SetPoint("LEFT", p.discord, "RIGHT", 8, 0)
    -- Opciones
    local o = Tarjeta(p, "OPCIONES")
    o:SetPoint("TOPLEFT", p, "TOP", 6, -54); o:SetPoint("RIGHT", 0, 0); o:SetHeight(150)
    local lc = Texto(o, 11, C.tenue, FUENTE2); lc:SetPoint("TOPLEFT", 12, -32); lc:SetText("Canal para lanzar")
    p.canal = Selector(o, 180, RS.CANALES, function() return g.canal end, function(k) g.canal = k end)
    p.canal:SetPoint("TOPLEFT", lc, "BOTTOMLEFT", 0, -4)
    local traer = Boton(o, "Traer RuleSeparator", 136, 22, function() RS.Migrar:Traer() end)
    traer:SetPoint("TOPRIGHT", -12, -8)
    traer.tip = "Trae las reglas, los buffos y el Discord de RuleSeparator (tiene que estar activado). No pisa lo que ya tengas. También: /rs migrar"
    p.c1 = Casilla(o, "Enviar ventana emergente al lanzar", function() return g.popup end, function(v) g.popup = v end,
        "Quien tenga Wargames Reglas (o la versión anterior) verá las reglas en una ventana con el botón \"He leído y acepto\".")
    p.c1:SetPoint("TOPLEFT", p.canal, "BOTTOMLEFT", 0, -14)
    p.c2 = Casilla(o, "Mostrarme las reglas que lancen otros", function() return g.recibir end, function(v) g.recibir = v end)
    p.c2:SetPoint("TOPLEFT", p.c1, "BOTTOMLEFT", 0, -10)
    -- Última alerta
    local u = Tarjeta(p, "ÚLTIMA ALERTA")
    u:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); u:SetPoint("RIGHT", p, "CENTER", -6, 0); u:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    p.ultimo = Texto(u, 13, C.texto, FUENTE2); p.ultimo:SetPoint("TOPLEFT", 12, -32); p.ultimo:SetPoint("RIGHT", -12, 0)
    p.ultimo:SetJustifyV("TOP")
    p.aceptados = Texto(u, 12, C.tenue, FUENTE2); p.aceptados:SetPoint("TOPLEFT", p.ultimo, "BOTTOMLEFT", 0, -8)
    p.aceptados:SetPoint("RIGHT", -12, 0); p.aceptados:SetPoint("BOTTOM", 0, 12); p.aceptados:SetJustifyV("TOP")
    -- Comandos
    local cm = Tarjeta(p, "COMANDOS")
    cm:SetPoint("TOPLEFT", o, "BOTTOMLEFT", 0, -12); cm:SetPoint("RIGHT", 0, 0); cm:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    p.comandos = Texto(cm, 12, C.texto, FUENTE2); p.comandos:SetPoint("TOPLEFT", 12, -32); p.comandos:SetPoint("RIGHT", -12, 0)
    p.comandos:SetJustifyV("TOP"); p.comandos:SetSpacing(4)
    function p:Refrescar()
        self.guild:SetText(g.guildName or ""); self.guild:Refrescar(self.guild)
        self.discord:SetText(g.discord or ""); self.discord:Refrescar(self.discord)
        self.canal:Actualizar(); self.c1:Actualizar(); self.c2:Actualizar()
        local ul = RS.db.ultimo
        if ul then
            self.ultimo:SetText(Hex(C.naranja) .. ul.titulo .. "|r  ·  " .. date("%d/%m %H:%M", ul.ts))
            local nombres = {}
            for n in pairs(ul.acepta) do nombres[#nombres + 1] = n end
            table.sort(nombres)
            self.aceptados:SetText(format("%sAceptadas: %d%s|r\n%s", Hex(C.verde), #nombres, ul.total > 0 and (" de " .. ul.total) or "",
                #nombres > 0 and table.concat(nombres, ", ") or "Nadie ha aceptado todavía (solo cuentan quienes tienen la 5.0)."))
        else
            self.ultimo:SetText("Aún no has lanzado reglas con la ventana emergente.")
            self.aceptados:SetText("")
        end
        local lin = { Hex(C.acento) .. "/rs|r  abrir esta ventana", Hex(C.acento) .. "/rs dc|r  lanzar el Discord",
                      Hex(C.acento) .. "/rs buffs|r  lanzar las asignaciones de buffos" }
        for _, c in ipairs(RS.db.cats) do
            if #lin < 11 and c.base then lin[#lin + 1] = Hex(C.acento) .. "/rs " .. c.key .. "|r  " .. c.name end
        end
        self.comandos:SetText(table.concat(lin, "\n"))
    end
end

-- Reglas
local function CrearReglas(p)
    CabeceraPagina(p, "Interface\\Icons\\INV_Misc_Note_02", "", "")
    -- barra de herramientas
    p.lanzar = Boton(p, "LANZAR REGLAS", 130, 28, function()
        p.area.eb:ClearFocus()
        RS:LanzarCategoria(p.key)
    end, "naranja")
    p.lanzar:SetPoint("TOPLEFT", 0, -54)
    p.lanzar.tip = "Alerta en el canal elegido + ventana emergente para quien tenga el addon."
    p.canal = Selector(p, 124, RS.CANALES, function() return RS.db.general.canal end, function(k) RS.db.general.canal = k end)
    p.canal:SetPoint("LEFT", p.lanzar, "RIGHT", 8, 0)
    p.popup = Casilla(p, "Pop-up", function() return RS.db.general.popup end, function(v) RS.db.general.popup = v end)
    p.popup:SetPoint("LEFT", p.canal, "RIGHT", 12, 0)
    p.vista = Boton(p, "Vista previa", 96, 26, function()
        p.previa = not p.previa
        p:Refrescar()
    end)
    p.vista:SetPoint("TOPRIGHT", 0, -55)
    p.vista.tip = "Muestra los mensajes exactos que se enviarán al chat."
    p.borrar = Boton(p, "Borrar", 64, 26, function()
        local c = RS:Cat(p.key)
        Confirmar(format("¿Borrar la categoría \"%s\" y sus reglas?", c and c.name or "?"), function()
            local _, i = RS:Cat(p.key)
            if i then table.remove(RS.db.cats, i); RS.db.rules[p.key] = nil; RS:Touch(p.key, true) end
            RS:Mostrar("inicio")
        end)
    end, "peligro")
    p.borrar:SetPoint("RIGHT", p.vista, "LEFT", -6, 0)
    p.renombrar = Boton(p, "Renombrar", 80, 26, function()
        local c = RS:Cat(p.key)
        if not c then return end
        PedirNombre("Nuevo nombre de la categoría:", c.name, function(nombre)
            if nombre ~= "" then c.name = nombre; RS:Touch(p.key); RS:Mostrar(p.key) end
        end)
    end)
    p.renombrar:SetPoint("RIGHT", p.borrar, "LEFT", -6, 0)
    -- editor
    p.area = AreaTexto(p)
    p.area:SetPoint("TOPLEFT", 0, -92); p.area:SetPoint("BOTTOMRIGHT", 0, 24)
    p.area.eb:SetScript("OnTextChanged", function(self)
        if p.key and not p.previa and RS:Cat(p.key) then
            local t = self:GetText()
            if RS.db.rules[p.key] ~= t then RS.db.rules[p.key] = t; RS:Touch(p.key) end
            p:Contador()
        end
    end)
    p.info = Texto(p, 11, C.tenue, FUENTE2); p.info:SetPoint("BOTTOMLEFT", 2, 4)
    p.guardado = Texto(p, 11, C.verde, FUENTE2); p.guardado:SetPoint("BOTTOMRIGHT", -2, 4); p.guardado:SetText("Guardado automático")
    function p:Contador()
        local t = RS.db.rules[self.key] or ""
        local lineas = 0
        for _ in t:gmatch("[^\r\n]+") do lineas = lineas + 1 end
        local msgs = #RS:Partir(t)
        self.info:SetText(format("%d líneas  ·  %d caracteres  ·  %s%d mensaje%s al chat|r", lineas, #t, Hex(C.acento), msgs, msgs == 1 and "" or "s"))
    end
    function p:Refrescar()
        local c = RS:Cat(self.key)
        if not c then return end
        self.icono:SetTexture(c.icon)
        self.titulo:SetText(c.name)
        self.desc:SetText(c.base and ("Comando rápido: " .. Hex(C.acento) .. "/rs " .. c.key .. "|r") or "Categoría propia: puedes renombrarla o borrarla.")
        if c.base then self.borrar:Hide(); self.renombrar:Hide() else self.borrar:Show(); self.renombrar:Show() end
        self.canal:Actualizar(); self.popup:Actualizar()
        if self.previa then
            local lin = {}
            for i, m in ipairs(RS:Partir(RS.db.rules[self.key])) do lin[#lin + 1] = Hex(C.naranja) .. i .. ".|r " .. m end
            self.area.eb:SetText(#lin > 0 and table.concat(lin, "\n\n") or "(no hay nada que enviar)")
            self.area.eb:EnableMouse(false); self.area.eb:ClearFocus()
            self.vista:SetLabel("Editar")
            self.guardado:SetText("Vista previa (solo lectura)"); self.guardado:SetTextColor(unpack(C.oro))
        else
            self.area.eb:SetText(RS.db.rules[self.key] or "")
            self.area.eb:EnableMouse(true)
            self.vista:SetLabel("Vista previa")
            self.guardado:SetText("Guardado automático"); self.guardado:SetTextColor(unpack(C.verde))
        end
        self.area.sf:SetVerticalScroll(0)
        self:Contador()
    end
end

-- Buffos
local function CrearBuffos(p)
    CabeceraPagina(p, "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", "Buffos de banda",
        "Asignaciones que se anuncian con " .. Hex(C.acento) .. "/rs buffs|r. Los campos vacíos salen como \"Por asignar\".")
    p.lanzar = Boton(p, "LANZAR ASIGNACIONES", 180, 28, function()
        for _, w in pairs(p.campos) do w:ClearFocus() end
        RS:Lanzar(RS:TextoBuffos(), "Buffos de banda")
    end, "naranja")
    p.lanzar:SetPoint("TOPLEFT", 0, -54)
    p.campos = {}
    local y = -98
    local col = 0
    for _, f in ipairs(BUFFS) do
        local lbl = Texto(p, 11, C.tenue, FUENTE2)
        if f.multi then
            if col == 1 then y = y - 52; col = 0 end
            lbl:SetPoint("TOPLEFT", 0, y)
            local area = AreaTexto(p)
            area:SetPoint("TOPLEFT", 0, y - 16); area:SetPoint("RIGHT", p, "RIGHT", 0, 0); area:SetHeight(70)
            area.eb:SetFont(FUENTE2, 13, "")
            area.eb:SetScript("OnTextChanged", function(self) RS.db.buffs[f.key] = self:GetText() end)
            p.campos[f.key] = area.eb
            y = y - 98
        else
            if col == 0 then lbl:SetPoint("TOPLEFT", 0, y) else lbl:SetPoint("TOPLEFT", p, "TOP", 6, y) end
            local caja = Caja(p, 10, "Por asignar")
            caja:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -4)
            if col == 0 then caja:SetPoint("RIGHT", p, "CENTER", -6, 0) else caja:SetPoint("RIGHT", p, "RIGHT", 0, 0) end
            caja.onChange = function(v) RS.db.buffs[f.key] = v end
            p.campos[f.key] = caja
            if col == 1 then y = y - 52; col = 0 else col = 1 end
        end
        lbl:SetText(f.label)
    end
    function p:Refrescar()
        for k, w in pairs(self.campos) do
            w:SetText(RS.db.buffs[k] or "")
            if w.Refrescar then w:Refrescar(w) end
        end
    end
end

RS.UI = { C = C, Hex = Hex, Plano = Plano, Texto = Texto, Textura = Textura, Boton = Boton, Selector = Selector,
          Casilla = Casilla, Caja = Caja, Tarjeta = Tarjeta, Cabecera = CabeceraPagina, Confirmar = Confirmar,
          FUENTE = FUENTE, FUENTE2 = FUENTE2, Trim = Trim }

function RS:Subtitulo()
    return "v" .. RS.VERSION .. "  ·  " .. (RS.db.general.guildName ~= "" and RS.db.general.guildName or "Eternal Reapers")
end

function RS:Estado()
    if not F then return end
    local t, c
    if EnBanda() then
        if IsRaidLeader() then t, c = "Líder de banda", C.verde
        elseif IsRaidOfficer() then t, c = "Asistente", C.verde
        else t, c = "En banda · sin rango", C.oro end
    elseif EnGrupo() then t, c = "En grupo", C.oro
    else t, c = "Sin grupo · prueba local", C.tenue end
    F.estado:SetText(t); F.estado:SetTextColor(c[1], c[2], c[3])
    F.estadoPunto:SetVertexColor(c[1], c[2], c[3], 1)
end

function RS:Mostrar(clave)
    if not F then return end
    actual = clave
    for _, p in pairs(F.paginas) do p:Hide() end
    local p
    if clave == "inicio" then p = F.paginas.inicio
    elseif clave == "buffs" then p = F.paginas.buffs
    elseif clave == "sync" then p = F.paginas.sync
    elseif clave:sub(1, 4) == "cat:" then
        p = F.paginas.reglas
        if p.key ~= clave:sub(5) then p.previa = false end
        p.key = clave:sub(5)
        if not RS:Cat(p.key) then return RS:Mostrar("inicio") end
    end
    if p then p:Show(); p:Refrescar() end
    RS:RefrescarNav()
end

function RS:Refrescar()
    if not F or not F:IsShown() then return end
    RS:Estado()
    if actual == "inicio" then F.paginas.inicio:Refrescar() end
    if actual == "sync" and F.paginas.sync then F.paginas.sync:Refrescar() end
end

local function Crear()
    local g = RS.db.general
    F = CreateFrame("Frame", "WargamesReglasFrame", UIParent)
    F:SetWidth(920); F:SetHeight(620)
    F:SetFrameStrata("HIGH"); F:SetToplevel(true)
    Plano(F, C.fondo, { 0, 0, 0, 1 })
    F:EnableMouse(true); F:SetMovable(true); F:SetClampedToScreen(true)
    if g.pos then F:SetPoint(g.pos[1], UIParent, g.pos[2], g.pos[3], g.pos[4]) else F:SetPoint("CENTER") end
    F:Hide()
    tinsert(UISpecialFrames, "WargamesReglasFrame")
    F.nav, F.paginas = {}, {}

    -- Cabecera
    local cab = CreateFrame("Frame", nil, F)
    cab:SetPoint("TOPLEFT"); cab:SetPoint("TOPRIGHT"); cab:SetHeight(60)
    Plano(cab, C.lateral, { 0, 0, 0, 0 })
    cab:EnableMouse(true); cab:RegisterForDrag("LeftButton")
    cab:SetScript("OnDragStart", function() F:StartMoving() end)
    cab:SetScript("OnDragStop", function()
        F:StopMovingOrSizing()
        local pt, _, rp, x, y = F:GetPoint()
        g.pos = { pt, rp, x, y }
    end)
    local brillo = Textura(cab, "BORDER")
    brillo:SetAllPoints()
    brillo:SetGradientAlpha("HORIZONTAL", C.naranja[1], C.naranja[2], C.naranja[3], 0.14, C.acento[1], C.acento[2], C.acento[3], 0.04)
    local linea = Textura(cab, "ARTWORK", C.naranja); linea:SetHeight(2)
    linea:SetPoint("TOPLEFT", 1, -1); linea:SetPoint("TOPRIGHT", -1, -1)
    local sep = Textura(cab, "ARTWORK", C.borde); sep:SetHeight(1)
    sep:SetPoint("BOTTOMLEFT"); sep:SetPoint("BOTTOMRIGHT")
    local logo = cab:CreateTexture(nil, "ARTWORK")
    logo:SetWidth(38); logo:SetHeight(38); logo:SetPoint("LEFT", 16, 0)
    logo:SetTexture("Interface\\AddOns\\WargamesReglas\\Media\\Logo"); logo:SetTexCoord(0, 1, 0, 1)
    local titulo = Texto(cab, 19, C.texto)
    titulo:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -1)
    titulo:SetText("Wargames  " .. Hex(C.naranja) .. "Reglas|r")
    F.sub = Texto(cab, 11, C.tenue, FUENTE2)
    F.sub:SetPoint("TOPLEFT", titulo, "BOTTOMLEFT", 0, -4)
    F.sub:SetText(RS:Subtitulo())
    local cerrar = CreateFrame("Button", nil, cab)
    cerrar:SetWidth(28); cerrar:SetHeight(28); cerrar:SetPoint("RIGHT", -16, 0)
    Plano(cerrar, C.panel2, C.borde)
    local x = Texto(cerrar, 13, C.tenue); x:SetPoint("CENTER", 1, 0); x:SetText("X")
    cerrar:SetScript("OnEnter", function(self) x:SetTextColor(unpack(C.rojo)); self:SetBackdropBorderColor(unpack(C.rojo)) end)
    cerrar:SetScript("OnLeave", function(self) x:SetTextColor(unpack(C.tenue)); self:SetBackdropBorderColor(unpack(C.borde)) end)
    cerrar:SetScript("OnClick", function() F:Hide() end)
    -- píldora de estado (rango en la banda)
    local pill = CreateFrame("Frame", nil, cab)
    pill:SetHeight(24); pill:SetWidth(170); pill:SetPoint("RIGHT", cerrar, "LEFT", -12, 0)
    Plano(pill, C.panel, C.borde)
    F.estadoPunto = Textura(pill, "ARTWORK"); F.estadoPunto:SetWidth(7); F.estadoPunto:SetHeight(7); F.estadoPunto:SetPoint("LEFT", 10, 0)
    F.estado = Texto(pill, 11, C.texto, FUENTE2); F.estado:SetPoint("LEFT", F.estadoPunto, "RIGHT", 7, 0)

    -- Barra lateral
    F.lateral = CreateFrame("Frame", nil, F)
    F.lateral:SetPoint("TOPLEFT", 0, -60); F.lateral:SetPoint("BOTTOMLEFT", 0, 30); F.lateral:SetWidth(NAV_W)
    Plano(F.lateral, C.lateral, { 0, 0, 0, 0 })
    local sepL = Textura(F.lateral, "ARTWORK", C.borde); sepL:SetWidth(1)
    sepL:SetPoint("TOPRIGHT"); sepL:SetPoint("BOTTOMRIGHT")

    -- Contenido
    local cont = CreateFrame("Frame", nil, F)
    cont:SetPoint("TOPLEFT", NAV_W + 22, -78); cont:SetPoint("BOTTOMRIGHT", -22, 44)
    for _, k in ipairs({ "inicio", "reglas", "buffs", "sync" }) do
        local p = CreateFrame("Frame", nil, cont)
        p:SetAllPoints(cont); p:Hide()
        F.paginas[k] = p
    end
    CrearInicio(F.paginas.inicio)
    CrearReglas(F.paginas.reglas)
    CrearBuffos(F.paginas.buffs)
    if RS.CrearSync then RS.CrearSync(F.paginas.sync) end

    -- Pie
    local pie = CreateFrame("Frame", nil, F)
    pie:SetPoint("BOTTOMLEFT"); pie:SetPoint("BOTTOMRIGHT"); pie:SetHeight(30)
    Plano(pie, C.lateral, { 0, 0, 0, 0 })
    local sepP = Textura(pie, "ARTWORK", C.borde); sepP:SetHeight(1); sepP:SetPoint("TOPLEFT"); sepP:SetPoint("TOPRIGHT")
    local cred = Texto(pie, 11, C.tenue, FUENTE2); cred:SetPoint("CENTER", 0, 0); cred:SetJustifyH("CENTER")
    cred:SetText("Addon creado para " .. Hex(C.naranja) .. "Eternal Reapers|r por " .. Hex({ 0.41, 0.80, 0.94 }) .. "Kiljaiden|r  ©  Comunidad Wargames")

    F:SetScript("OnShow", function() RS:Estado(); RS:Mostrar(actual) end)
    F:SetScript("OnHide", function() if menu then menu:Hide() end end)
end

function RS:Toggle()
    if not F then Crear() end
    if F:IsShown() then F:Hide() else F:Show() end
end

-------------------------------------------------------------------------------
-- Comandos y eventos
-------------------------------------------------------------------------------
SLASH_WARGAMESREGLAS1 = "/rs"
SLASH_WARGAMESREGLAS2 = "/reglas"
SlashCmdList["WARGAMESREGLAS"] = function(input)
    input = Trim(input):lower()
    if input == "" then RS:Toggle()
    elseif input == "dc" or input == "discord" then RS:LanzarDiscord()
    elseif input == "buffs" or input == "buffos" then RS:Lanzar(RS:TextoBuffos(), "Buffos de banda")
    elseif input == "migrar" or input == "importar" then RS.Migrar:Traer()
    elseif input == "sync" or input == "sincronizar" then if not F then Crear() end; F:Show(); RS:Mostrar("sync")
    elseif not RS:LanzarCategoria(input) then
        -- también por nombre de categoría
        for _, c in ipairs(RS.db.cats) do
            if c.name:lower() == input then RS:LanzarCategoria(c.key) return end
        end
        Print("No existe la categoría \"" .. input .. "\". Escribe /rs para ver todas.")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... == "WargamesReglas" then Cargar(); if RS.SyncInit then RS.SyncInit() end end
    elseif event == "PLAYER_LOGIN" then
        Print("v" .. RS.VERSION .. " cargado. Escribe |cff0080f2/rs|r para abrir.")
        if RS.migrado then Print("Tus reglas de la versión anterior se han pasado a la 5.0.") end
    elseif event == "CHAT_MSG_ADDON" then
        OnAddon(...)
    else
        RS:Refrescar()
    end
end)
