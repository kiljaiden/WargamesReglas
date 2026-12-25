--[[
    Wargames Reglas - Traer las reglas de RuleSeparator
      * Entiende todos sus formatos: 5.x y los antiguos 2.x - 4.x (perfiles).
      * No pisa nada: rellena lo vacío; si tú ya tienes otro texto en esa categoría, el suyo entra como categoría aparte.
      * Se puede repetir sin duplicar y deshacer en /rs sync -> «Deshacer la última».
      * Un addon solo ve los datos de otro si está cargado: RuleSeparator debe estar activado en ese momento.
    Addon creado para Eternal Reapers por Kiljaiden - Comunidad Wargames.
]]
local RS = WargamesReglas
local Migrar = {}
RS.Migrar = Migrar
local format = string.format

local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function Copiar(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copiar(v) end
    return c
end

-- Nombres de las categorías que las versiones antiguas no guardaban
local NOMBRES = { guild = "Reglas de la hermandad", icc = "Ciudadela (ICC)", hero = "ICC heroico", arma = "Armas de LK",
    sr = "Sagrario Rubí (SR)", toc = "Prueba del Cruzado", raid = "Otras bandas" }

-- Cualquier formato -> { cats = { {key, name, icon, texto} }, buffs, general } solo con lo que tiene texto
function Migrar:Leer(db, personaje)
    if type(db) ~= "table" then return end
    local f = db
    if type(db.rules) ~= "table" then
        if type(db.profiles) ~= "table" then return end
        local clave = type(db.profileKeys) == "table" and db.profileKeys[personaje or ""]
        f = db.profiles[clave or "Default"] or db.profiles.Default or select(2, next(db.profiles))
        if type(f) ~= "table" then return end
    end
    local r, visto = { cats = {}, buffs = {}, general = {} }, {}
    local reglas = type(f.rules) == "table" and f.rules or {}
    local function Poner(key, nombre, icono)
        if visto[key] then return end
        visto[key] = true
        local texto = reglas[key]
        if type(texto) ~= "string" or Trim(texto) == "" then return end
        local destino = key == "generic" and "raid" or key      -- la 2.x llamaba «generic» a «Otras bandas»
        r.cats[#r.cats + 1] = { key = destino, name = nombre or NOMBRES[destino] or key, icon = icono, texto = texto }
    end
    for _, c in ipairs(type(f.cats) == "table" and f.cats or {}) do Poner(c.key, c.name, c.icon) end
    local resto = {}
    for k in pairs(reglas) do if type(k) == "string" then resto[#resto + 1] = k end end
    table.sort(resto)
    for _, k in ipairs(resto) do Poner(k) end
    for k, v in pairs(type(f.buffs) == "table" and f.buffs or {}) do if type(v) == "string" and Trim(v) ~= "" then r.buffs[k] = v end end
    local g = type(f.general) == "table" and f.general or {}
    for _, k in ipairs({ "guildName", "discord" }) do if type(g[k]) == "string" and Trim(g[k]) ~= "" then r.general[k] = g[k] end end
    if #r.cats == 0 and not next(r.buffs) and not r.general.discord then return end
    return r
end

-- Mete lo leído en «d» (la base de este addon). Devuelve rellenadas, añadidas aparte, iguales y buffos
function Migrar:Fusionar(d, r, quien)
    local puestas, aparte, iguales, buffos = 0, 0, 0, 0
    d.meta = d.meta or {}
    local function Existe(key) for _, c in ipairs(d.cats) do if c.key == key then return c end end end
    local function YaEsta(texto) for _, t in pairs(d.rules) do if Trim(t) == Trim(texto) then return true end end end
    for _, c in ipairs(r.cats) do
        local key, nombre = c.key, c.name
        if YaEsta(c.texto) then
            iguales = iguales + 1
        else
            if Existe(key) and Trim(d.rules[key]) ~= "" then
                local n = 1
                while Existe("rs" .. n .. key) do n = n + 1 end
                key, nombre = "rs" .. n .. key, nombre .. " (RuleSeparator)"
                aparte = aparte + 1
            else
                puestas = puestas + 1
            end
            if not Existe(key) then
                d.cats[#d.cats + 1] = { key = key, name = nombre, icon = c.icon or "Interface\\Icons\\INV_Misc_Note_01" }
            end
            d.rules[key] = c.texto
            d.meta[key] = { ts = time(), by = quien }
        end
    end
    for k, v in pairs(r.buffs) do
        if Trim(d.buffs[k]) == "" then d.buffs[k] = v; buffos = buffos + 1 end
    end
    if Trim(d.general.discord) == "" and r.general.discord then d.general.discord = r.general.discord end
    if Trim(d.general.guildName) == "" and r.general.guildName then d.general.guildName = r.general.guildName end
    return puestas, aparte, iguales, buffos
end

local function LeerViejo() return Migrar:Leer(rsDB, UnitName("player") .. " - " .. GetRealmName()) end

-- true si había algo que traer
function Migrar:Traer()
    local r = LeerViejo()
    if not r then
        RS.Print(IsAddOnLoaded("RuleSeparator") and "RuleSeparator está cargado, pero no tiene reglas escritas en esta cuenta."
            or "no veo los datos de RuleSeparator. Actívalo en la lista de addons, recarga y vuelve a probar.")
        return false
    end
    local copia = { t = time(), from = "RuleSeparator", cats = Copiar(RS.db.cats), rules = Copiar(RS.db.rules), meta = Copiar(RS.db.meta or {}) }
    local puestas, aparte, iguales, buffos = Migrar:Fusionar(RS.db, r, UnitName("player"))
    if puestas + aparte > 0 then
        RS.db.sync = RS.db.sync or {}
        RS.db.sync.backup = copia
    end
    RS.Print(format("traído de RuleSeparator: %d categorías rellenadas, %d añadidas aparte porque ya tenías otro texto, %d que ya tenías y %d buffos.", puestas, aparte, iguales, buffos))
    RS:Refrescar()
    return true
end

StaticPopupDialogs["WARGAMESREGLAS_MIGRAR"] = {
    text = "RuleSeparator también está activado. Wargames Reglas lo sustituye: con los dos a la vez se repiten ventanas y la orden /rs.\n\n%s\n\nNo se borra ni se pisa nada.",
    button1 = "Traer y desactivarlo", button2 = "Ahora no",
    OnAccept = function()
        if LeerViejo() then Migrar:Traer() end
        DisableAddOn("RuleSeparator")
        ReloadUI()
    end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    if not IsAddOnLoaded("RuleSeparator") then return end
    local r = LeerViejo()
    StaticPopup_Show("WARGAMESREGLAS_MIGRAR", r and format("Tiene %d categorías con reglas que puedo traer.", #r.cats) or "No tiene reglas escritas en esta cuenta.")
end)
