-- media_spec.lua — FR-158: si a la copia ganadora le falta media/, las rutas se
-- resuelven contra la carpeta de otra copia (o, sin ninguna, la fuente del juego).
--
-- Runner: local (tests/run.lua) o busted en CI — API común describe/it/assert.*.

require("tests.mock_wow")

dofile("Craft/Craft.lua")
dofile("Craft/theme/Presets.lua")
dofile("Craft/theme/Theme.lua")

local Craft = LibStub("Craft-2.0")
local T = Craft.Theme

local HOME = Craft._mediaHome
local OLD  = "Interface\\AddOns\\OldHost\\libs\\Craft\\media\\"   -- build 40
local NEW  = "Interface\\AddOns\\NewHost\\libs\\Craft\\media\\"   -- build 50
local LATE = "Interface\\AddOns\\LateHost\\libs\\Craft\\media\\"  -- build 30

local function fontString()
    return CreateFrame("Frame"):CreateFontString(nil, "ARTWORK")
end

-- Deja el estado global como lo encontró: el resto de specs corre en el mismo proceso.
local function reset()
    _G.MockMissingFiles = {}
    _G.MockLoadingFiles = {}
    for _, r in ipairs({ OLD, NEW, LATE, "Interface\\AddOns\\Bis\\libs\\Craft\\media\\" }) do
        Craft._mediaRoots[r] = nil
    end
    Craft._setMediaBroken()
end

describe("FR-158 media fallback", function()
    it("con la media completa no toca ninguna ruta", function()
        reset()
        assert.equals("ok", Craft.mediaState)
        assert.equals(HOME, Craft.mediaPath)
        assert.equals(HOME .. "Inter-Bold.ttf", Craft.resolveMedia(HOME .. "Inter-Bold.ttf"))
    end)

    it("una copia que pierde la carrera registra su carpeta sin sondearla", function()
        reset()
        local tbl = {}
        loadfile("Craft/Craft.lua")("Bis", tbl)          -- mismo build: early return
        local root = "Interface\\AddOns\\Bis\\libs\\Craft\\media\\"
        assert.equals(tbl.CRAFT_BUILD, Craft._mediaRoots[root])
        assert.is_nil(Craft._mediaProbe[root])            -- la ganadora está sana: no se paga un error
        reset()
    end)

    it("sondea de verdad: sin el TTF centinela, cae a la carpeta sana de build mayor", function()
        reset()
        Craft.addMediaRoot(OLD, 40)
        Craft.addMediaRoot(NEW, 50)
        _G.MockMissingFiles[HOME .. Craft.MEDIA_SENTINEL] = true
        Craft._setMediaBroken()                           -- olvida sondeos: se re-sondea
        assert.equals("rebased", Craft.mediaState)
        assert.equals(NEW, Craft.mediaPath)
        assert.is_false(Craft._mediaProbe[HOME])
        assert.equals(NEW .. "Inter-Medium.ttf", Craft.resolveMedia(HOME .. "Inter-Medium.ttf"))
        assert.equals(NEW .. "lucide.tga", Craft.resolveMedia(HOME .. "lucide.tga"))
        -- una ruta ajena (LSM, del usuario) no se toca
        assert.equals("Fonts\\FRIZQT__.TTF", Craft.resolveMedia("Fonts\\FRIZQT__.TTF"))
        reset()
    end)

    it("salta las carpetas rotas por orden de build", function()
        reset()
        Craft.addMediaRoot(OLD, 40)
        Craft.addMediaRoot(NEW, 50)
        Craft._setMediaBroken({ HOME, NEW })
        assert.equals("rebased", Craft.mediaState)
        assert.equals(OLD, Craft.mediaPath)
        reset()
    end)

    it("sin ninguna carpeta sana: fuentes del juego, texturas intactas", function()
        reset()
        _G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
        Craft.addMediaRoot(OLD, 40)
        Craft._setMediaBroken({ HOME, OLD })
        assert.equals("fallback", Craft.mediaState)
        assert.equals(HOME, Craft.mediaPath)
        assert.equals("Fonts\\FRIZQT__.TTF", Craft.resolveMedia(HOME .. "Inter-Regular.ttf"))
        assert.equals("Fonts\\FRIZQT__.TTF", Craft.resolveMedia(OLD .. "GeistMono-Regular.ttf"))
        assert.equals(HOME .. "lucide.tga", Craft.resolveMedia(HOME .. "lucide.tga"))
        _G.STANDARD_TEXT_FONT = nil
        reset()
    end)

    it("applyFont pinta con la carpeta elegida aunque el token apunte a la rota", function()
        reset()
        Craft.addMediaRoot(NEW, 50)
        Craft._setMediaBroken({ HOME })
        local fs = fontString()
        T.applyFont(fs, T.get().font, 12)
        assert.equals(NEW .. "Inter-Regular.ttf", (fs:GetFont()))
        reset()
    end)

    it("una carpeta sana que llega en 'fallback' la rescata y re-aplica el tema", function()
        reset()
        _G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
        Craft._setMediaBroken({ HOME })
        assert.equals("fallback", Craft.mediaState)
        local fired = 0
        local orig = T._onMediaChanged
        T._onMediaChanged = function() fired = fired + 1 end
        Craft.addMediaRoot(LATE, 30)
        T._onMediaChanged = orig
        assert.equals("rebased", Craft.mediaState)
        assert.equals(LATE, Craft.mediaPath)
        assert.equals(1, fired)
        _G.STANDARD_TEXT_FONT = nil
        reset()
    end)

    it("avisa una sola vez por chat, con el addon roto y el elegido", function()
        reset()
        local lines = {}
        local origPrint, origLogged = _G.print, _G.IsLoggedIn
        _G.print = function(m) lines[#lines + 1] = m end
        _G.IsLoggedIn = function() return true end
        Craft.addMediaRoot(NEW, 50)
        Craft._setMediaBroken({ HOME })
        Craft._pickMedia()                                -- misma decisión: no repite
        _G.print, _G.IsLoggedIn = origPrint, origLogged
        assert.equals(1, #lines)
        assert.is_true(lines[1]:find("NewHost", 1, true) ~= nil)
        reset()
    end)

    it("FR-159: una fuente que aún carga (SetFont → false, sin error) NO es carpeta rota", function()
        reset()
        local lines = {}
        local origPrint, origLogged = _G.print, _G.IsLoggedIn
        _G.print = function(m) lines[#lines + 1] = m end
        _G.IsLoggedIn = function() return true end
        Craft.addMediaRoot(NEW, 50)
        _G.MockLoadingFiles[HOME .. Craft.MEDIA_SENTINEL] = true  -- primera vez en la máquina
        Craft._setMediaBroken()
        _G.print, _G.IsLoggedIn = origPrint, origLogged
        assert.equals("ok", Craft.mediaState)
        assert.equals(HOME, Craft.mediaPath)
        assert.is_true(Craft._mediaProbe[HOME])
        assert.equals(HOME .. "Inter-Bold.ttf", Craft.resolveMedia(HOME .. "Inter-Bold.ttf"))
        assert.equals(0, #lines)                          -- sin aviso falso por chat
        reset()
    end)

    it("FR-159: el error 'file not found' de la sonda no se propaga", function()
        reset()
        Craft.addMediaRoot(NEW, 50)
        _G.MockMissingFiles[HOME .. Craft.MEDIA_SENTINEL] = true
        _G.MockLoadingFiles[NEW .. Craft.MEDIA_SENTINEL] = true  -- la sana aún carga: sirve igual
        Craft._setMediaBroken()                           -- no lanza
        assert.equals("rebased", Craft.mediaState)
        assert.equals(NEW, Craft.mediaPath)
        reset()
    end)

    it("lee la carpeta de la copia que llama a register() desde la pila", function()
        local R = Craft._mediaRootFromStack
        assert.equals("Interface\\AddOns\\Bis\\libs\\Craft\\media\\",
            R("[Interface/AddOns/Bis/libs/Craft/components/Slider.lua]:12: in main chunk"))
        assert.equals("Interface\\AddOns\\Spotter\\libs\\Craft\\media\\",
            R("[Spotter/libs/Craft/theme/Theme.lua]:950: in function"))
        assert.equals("Interface\\AddOns\\Craft\\media\\",
            R("[Interface/AddOns/Craft/components/Button.lua]:3: in main chunk"))
        -- se salta el propio register() (Craft.lua) y toma el llamador
        assert.equals("Interface\\AddOns\\SMRT\\libs\\Craft\\media\\",
            R("[Interface/AddOns/Spotter/libs/Craft/Craft.lua]:40: in function 'register'\n"
           .. "[Interface/AddOns/SMRT/libs/Craft/components/Tabs.lua]:900: in main chunk"))
        assert.is_nil(R("[string \"=(tail call)\"]: ?"))
    end)
end)
