-- Craft.lua — entry point
-- ADR-0001: shared library architecture using LibStub
-- Registers the library with LibStub so multiple addons can share one instance.

local ADDON_NAME, _addonTable = ...  -- "Craft" standalone, or the embedding addon's name + its per-addon table
local CRAFT_NAME  = "Craft-2.0"  -- API name. Bumped from Craft-1.0 on the v2.0.0 break (ADR-0010 §3.2).
local CRAFT_BUILD = 56            -- Integer. Reset to 1 with the MAJOR (new LibStub name); +1 per release.

-- Propagate THIS copy's build to its sibling files via the per-addon table (2nd vararg).
-- Done BEFORE the early return below so that even when this Craft.lua bails (a newer
-- build already won the LibStub race), this copy's component files still call
-- Craft.register() with the correct build and cannot overwrite the newer components.
-- See CLAUDE.md § "Bugs encontrados en producción WoW" #1 (LibStub namespace collision).
if _addonTable then _addonTable.CRAFT_BUILD = CRAFT_BUILD end

-- mediaPath: absolute WoW path to Craft/media/. Changes when Craft is embedded in another addon.
-- Standalone:  Interface\AddOns\Craft\media\
-- Embedded:    Interface\AddOns\<hostAddon>\libs\Craft\media\  (per .pkgmeta convention)
-- Computed BEFORE the early return: a copy that loses the LibStub race still hands
-- its media folder to the winner as a fallback (FR-158).
local _hostName  = ADDON_NAME or "Craft"  -- nil under headless dofile() (tests)
local _mediaRoot = (_hostName == "Craft")
    and "Interface\\AddOns\\Craft"
    or  ("Interface\\AddOns\\" .. _hostName .. "\\libs\\Craft")
local _MEDIA = _mediaRoot .. "\\media\\"

-- Before the upgrade overwrites them: the previous winner's folder and build (a
-- copy older than FR-158 never registered its folder any other way).
local _prev = LibStub:GetLibrary(CRAFT_NAME, true)
local _prevMedia, _prevBuild = _prev and _prev.mediaPath, _prev and _prev.BUILD

local Craft = LibStub:NewLibrary(CRAFT_NAME, CRAFT_BUILD)
if not Craft then
    -- A newer build is already loaded. Leave it our media folder as a fallback in
    -- case its own is incomplete (FR-158); nothing else to do.
    if _prev and _prev.addMediaRoot then _prev.addMediaRoot(_MEDIA, CRAFT_BUILD) end
    return
end

Craft.VERSION = "2.53.1"
Craft.BUILD   = CRAFT_BUILD
_G.Craft      = Craft  -- global convenience accessor for consumer addons (e.g. Craft_Browser pages)

-- ─── Versioned component registration (ADR-0001, production bug #1) ──────────
-- Every embedded copy of Craft shares the LibStub key "Craft-2.0", so the LAST
-- addon to load would otherwise overwrite Craft.Slider, Craft.Tabs, … with its
-- (possibly older) implementation. Component/module files call Craft.register()
-- instead of assigning Craft.X directly: a name is only (re)bound when the
-- incoming build is strictly newer than the one already registered.
Craft._builds = Craft._builds or {}

-- FR-158: the folder of the copy calling register(), read from the call stack
-- ("…/AddOns/Bis/libs/Craft/components/Slider.lua" or "Bis/libs/Craft/…" as
-- BugSack prints it). This is how a copy older than FR-158, which never calls
-- addMediaRoot, still offers its media/ as a fallback. nil if unknown.
function Craft._mediaRootFromStack(stack)
    if type(stack) ~= "string" then return nil end
    for line in stack:gmatch("[^\n]+") do
        -- Skip register() itself (Craft.lua): the caller is a component file.
        if not line:match("[\\/]Craft%.lua") then
            local host = line:match("([%w_%-%.]+)[\\/]libs[\\/]Craft[\\/]")
            if host then return "Interface\\AddOns\\" .. host .. "\\libs\\Craft\\media\\" end
            if line:match("AddOns[\\/]Craft[\\/]") or line:match("%[Craft[\\/]") then
                return "Interface\\AddOns\\Craft\\media\\"
            end
        end
    end
end

function Craft.register(name, impl, build)
    build = build or 0
    if debugstack and Craft.addMediaRoot then
        local root = Craft._mediaRootFromStack(debugstack(1, 3, 0))
        if root then Craft.addMediaRoot(root, build) end
    end
    local current = Craft._builds[name]
    if current ~= nil and current >= build then
        return Craft[name]  -- a newer or equal build already owns this name; keep it
    end
    Craft[name]         = impl
    Craft._builds[name] = build
    return impl
end

-- ─── Layering scale (FR-033) ────────────────────────────────────────────────
-- Semantic z-order for the WHOLE library, mapped onto WoW's fixed frame stratas.
-- WoW strata order (low → high):
--   BACKGROUND < LOW < MEDIUM < HIGH < DIALOG < FULLSCREEN < FULLSCREEN_DIALOG < TOOLTIP
-- Components pick a LAYER, not a raw strata, so the invariant
--     page (Window) < modal backdrop < modal frame < popover
-- holds no matter how a consumer nests them. In particular a modal opened FROM a
-- Craft.Window must float ABOVE it and its backdrop must dim it — the bug FR-033
-- fixes (before, both Window and Dialog sat at DIALOG and the backdrop at HIGH,
-- BELOW the window, so the modal was buried and the backdrop never covered it).
--
-- IMPORTANT: the modal frame and its backdrop live in DIFFERENT stratas (frame one
-- rung above the backdrop), NOT the same strata separated by frame-level. The
-- backdrop uses EnableMouse(true) to swallow clicks to the UI behind; if it shared
-- the frame's strata it would also swallow the dialog's own buttons/close (only Esc
-- would work). A strictly-higher strata for the frame guarantees its children win
-- the mouse — the same relationship the original DIALOG-over-HIGH setup had.
--   BACKGROUND/LOW/MEDIUM  content
--   DIALOG                 page          (Craft.Window)
--   FULLSCREEN             modalOverlay  (Craft.Dialog backdrop — above any Window)
--   FULLSCREEN_DIALOG      modal         (Craft.Dialog frame — above its own backdrop)
--   TOOLTIP                popover       (Select/Combobox/Menu/Popover/Tooltip panels)
--   TOOLTIP (high level)   toast         (Craft.Toast — above popovers via frame level, FR-093)
Craft.Strata = {
    content      = "MEDIUM",             -- default in-page content (Panels inherit their parent)
    page         = "DIALOG",             -- Craft.Window — the addon's main frame / "page"
    modalOverlay = "FULLSCREEN",         -- Craft.Dialog backdrop (above any Window, below its frame)
    modal        = "FULLSCREEN_DIALOG",  -- Craft.Dialog frame (above its own backdrop + any Window)
    popover      = "TOOLTIP",            -- Select/Combobox/Menu/Popover/Tooltip panels (topmost)
    toast        = "TOOLTIP",            -- Craft.Toast; sits over popovers by frame level (sonner z-index max)
}

-- ─── Frame-level ceiling (FR-146) ────────────────────────────────────────────
-- The client caps frame levels at 10000 and silently clips anything above, which
-- would reorder layers (the Badge ✕ or a button over a drag zone ending up BELOW
-- its parent) once Craft frames stack on an already-high parent: other addons'
-- windows, Dialog over Window over Popover (FR-033). Every Craft call that raises
-- a frame goes through these, so none can pass the ceiling.
Craft.MAX_FRAME_LEVEL = 10000

-- level(n) → n clamped to [0, MAX_FRAME_LEVEL].
function Craft.Strata.level(n)
    return math.max(0, math.min(n or 0, Craft.MAX_FRAME_LEVEL))
end

-- above(frame, n) → frame's level + n (default 1), clamped to the ceiling.
function Craft.Strata.above(frame, n)
    return Craft.Strata.level(((frame and frame:GetFrameLevel()) or 0) + (n or 1))
end

Craft.mediaPath = _MEDIA
-- (FR-158: may later point at ANOTHER copy's folder if this one is incomplete;
-- see the media fallback section below.)

-- ─── Media fallback (FR-158) ─────────────────────────────────────────────────
-- The winning copy's paths (fonts, icon atlas, shapes) are what EVERY consumer
-- draws with. If that copy shipped an incomplete media/ (a consumer vendored it
-- with `git archive`, and the generated TTF/TGA files are gitignored), one badly
-- packaged addon used to break the text of all the others. So:
--   1. Every copy registers its media folder (+ build) here: the winner in this
--      section, a loser from its early return, and an old copy (pre-FR-158) via
--      the previous winner's mediaPath or the stack of its Craft.register calls.
--   2. The winner probes ITS folder once, with one sentinel font. If it does not
--      load, it takes the highest-build folder whose sentinel loads
--      (mediaState "rebased") and Craft.mediaPath points there.
--   3. With no good folder, fonts fall back to the game's (mediaState
--      "fallback") so text is still readable; icons/shapes have nothing to fall
--      back to. One chat line names the broken addon.
-- Paths captured before a switch (preset font tokens) are rewritten at the single
-- SetFont chokepoint, Theme's applyFont, through Craft.resolveMedia().
-- Probing a folder that lacks the file raises "Invalid font asset": the probe
-- catches it with pcall, and that error is the only sign of a broken folder
-- (FR-159: a plain `false` from SetFont is a font still loading).
Craft.MEDIA_SENTINEL = "Inter-Regular.ttf"
Craft._mediaRoots = Craft._mediaRoots or {}   -- [folder] = build of the copy that ships it
Craft._mediaProbe = Craft._mediaProbe or {}   -- [folder] = true (loads) / false (broken)
Craft._mediaHome  = _MEDIA                    -- the winning copy's own folder
Craft._mediaRoots[_MEDIA] = CRAFT_BUILD
if _prevMedia and _prevMedia ~= _MEDIA and Craft._mediaRoots[_prevMedia] == nil then
    Craft._mediaRoots[_prevMedia] = _prevBuild or 0
end

-- FR-159: only an ERROR means "broken". The client tells two cases apart:
--   * file missing  → SetFont raises "Invalid font asset (…): file not found";
--   * file present but never used on this machine → SetFont returns false for a
--     few seconds while the client converts it (its slug cache, _<flavor>_\Fonts),
--     then true. Measured in WoW Forever 1.60.1: false at file load and at
--     PLAYER_LOGIN, true 5 s later, for every new TTF path.
-- FR-158 read that `false` as "missing", so a well-packaged copy installed fresh
-- was declared broken, its fonts were never requested again and never converted:
-- the false negative repeated on every restart. A `false` now counts as loadable
-- (Theme's font probes re-measure when it settles, bug #4).
local function probeMedia(root)
    local known = Craft._mediaProbe[root]
    if known ~= nil then return known end
    local ok = true
    if CreateFrame then
        if not Craft._mediaProbeFS then
            Craft._mediaProbeFS = CreateFrame("Frame"):CreateFontString(nil, "ARTWORK")
        end
        local fs = Craft._mediaProbeFS
        ok = pcall(fs.SetFont, fs, root .. Craft.MEDIA_SENTINEL, 12, "")
    end
    Craft._mediaProbe[root] = ok
    return ok
end

-- "Interface\AddOns\Bis\libs\Craft\media\" → "Bis".
function Craft._mediaHost(root)
    return root and (root:match("AddOns[\\/]([^\\/]+)[\\/]libs[\\/]") or root:match("AddOns[\\/]([^\\/]+)[\\/]")) or "?"
end

local function warnMedia()
    if Craft.mediaState == "ok" or Craft._mediaWarned == Craft.mediaState .. Craft.mediaPath then return end
    Craft._mediaWarned = Craft.mediaState .. Craft.mediaPath
    local msg = ("|cffff6060Craft:|r %s trae Craft sin media (falta %s); "):format(
        Craft._mediaHost(Craft._mediaHome), Craft.MEDIA_SENTINEL)
    if Craft.mediaState == "rebased" then
        msg = msg .. ("usando la de %s."):format(Craft._mediaHost(Craft.mediaPath))
    else
        msg = msg .. "fuentes del juego en su lugar (sin iconos)."
    end
    if print then print(msg) end
end

-- One line, once the choice is final: at PLAYER_LOGIN, or right away if later.
local function scheduleWarn()
    if Craft.mediaState == "ok" then return end
    if IsLoggedIn and IsLoggedIn() then return warnMedia() end
    if not Craft._mediaWarnFrame and CreateFrame then
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_LOGIN")
        f:SetScript("OnEvent", function() warnMedia() end)
        Craft._mediaWarnFrame = f
    end
end

-- Picks the folder every path resolves against; tells Theme when it changed.
function Craft._pickMedia()
    local before = Craft.mediaPath
    if probeMedia(Craft._mediaHome) then
        Craft.mediaPath, Craft.mediaState = Craft._mediaHome, "ok"
    else
        local list = {}
        for root, build in pairs(Craft._mediaRoots) do
            if root ~= Craft._mediaHome then list[#list + 1] = { root = root, build = build } end
        end
        table.sort(list, function(a, b)
            if a.build ~= b.build then return a.build > b.build end
            return a.root < b.root
        end)
        Craft.mediaPath, Craft.mediaState = Craft._mediaHome, "fallback"
        for _, c in ipairs(list) do
            if probeMedia(c.root) then
                Craft.mediaPath, Craft.mediaState = c.root, "rebased"
                break
            end
        end
    end
    scheduleWarn()
    if Craft.mediaPath ~= before and Craft.Theme and Craft.Theme._onMediaChanged then
        Craft.Theme._onMediaChanged()
    end
end

-- Registers a copy's media folder. Only re-picks while no good folder is known,
-- so a healthy winner never probes (nor pays an error for) the others.
function Craft.addMediaRoot(root, build)
    if type(root) ~= "string" or Craft._mediaRoots[root] ~= nil then return end
    Craft._mediaRoots[root] = build or 0
    if Craft.mediaState == "fallback" then Craft._pickMedia() end
end

-- Rewrites a path under a broken folder: to the chosen folder ("rebased"), or,
-- for fonts, to the game's font ("fallback"). Anything else passes through.
function Craft.resolveMedia(path)
    local state = Craft.mediaState
    if state == "ok" or state == nil or type(path) ~= "string" then return path end
    for root, ok in pairs(Craft._mediaProbe) do
        if ok == false and path:sub(1, #root) == root then
            local file = path:sub(#root + 1)
            if state == "rebased" then return Craft.mediaPath .. file end
            if file:lower():match("%.ttf$") then return STANDARD_TEXT_FONT or path end
            return path
        end
    end
    return path
end

-- Test/demo hook: mark folders broken (or, with no args, forget every probe) and
-- re-pick. Craft_Browser's Theme page uses it to show the fallback in-game.
function Craft._setMediaBroken(roots)
    Craft._mediaProbe = {}
    for _, r in ipairs(roots or {}) do Craft._mediaProbe[r] = false end
    Craft._mediaWarned = nil
    Craft._pickMedia()
end

Craft._pickMedia()

-- Submodules are attached by their own files after this one loads in Craft.toc:
--   theme/Presets.lua  → CraftPresets global (read by Theme.lua)
--   theme/Theme.lua    → Craft.Theme
--   icons/Atlas.lua    → Craft.Icons internal atlas tables
--   icons/Icons.lua    → Craft.Icons
--   layout/Flex.lua    → Craft.Flex
--   layout/Grid.lua    → Craft.Grid
--   components/*.lua   → Craft.Button, Craft.Input, etc.
