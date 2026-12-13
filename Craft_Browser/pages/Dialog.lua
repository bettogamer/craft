CraftBrowserPages = CraftBrowserPages or {}

CraftBrowserPages["Dialog"] = {
    title = "Dialog",
    desc  = "Modal window with header, content, and footer",
    render = function(parent)
        local t = Craft.Theme.get()
        local comps = {}
        local y = 16

        local function addLabel(text, yOff)
            local lbl = Craft.Label:Create(parent, {
                text  = text,
                color = { r=t.mutedForeground.r, g=t.mutedForeground.g, b=t.mutedForeground.b, a=1 },
            })
            lbl:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -yOff)
            lbl:GetFrame():SetPoint("RIGHT",   parent, "RIGHT",   -16,  0)
            lbl:GetFrame():SetHeight(14)
            table.insert(comps, lbl)
            return yOff + 20
        end

        y = addLabel("Click to open the dialog", y)

        -- Create the dialog (starts hidden)
        local dlg = Craft.Dialog:Create(parent, {
            title       = "Demo Dialog",
            description = "This is a sample dialog",
        })
        dlg:ShowFooter(52)

        local footer = dlg:GetFooter()
        if footer then
            -- Confirm anchored to the footer's right; Cancel to Confirm's left.
            -- Vertically centered (y=0) so they stay inside the footer.
            local btnConfirm = Craft.Button:Create(footer, { text="Confirm", variant="default" })
            btnConfirm:GetFrame():SetPoint("RIGHT", footer, "RIGHT", -16, 0)
            btnConfirm:GetFrame():SetScript("OnClick", function()
                print("Dialog confirmed")
                dlg:Hide()
            end)
            table.insert(comps, btnConfirm)

            local btnCancel = Craft.Button:Create(footer, { text="Cancel", variant="outline" })
            btnCancel:GetFrame():SetPoint("RIGHT", btnConfirm:GetFrame(), "LEFT", -8, 0)
            btnCancel:GetFrame():SetScript("OnClick", function() dlg:Hide() end)
            table.insert(comps, btnCancel)
        end
        table.insert(comps, dlg)

        -- Button that opens the dialog
        local openBtn = Craft.Button:Create(parent, { text="Open Dialog", variant="default" })
        openBtn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -y)
        openBtn:GetFrame():SetScript("OnClick", function() dlg:Show() end)
        table.insert(comps, openBtn)
        y = y + 48

        -- ── Text measurement inside a closed dialog (FR-073) ─────────────────
        -- The regression: the frame sat parked at motionZoomFrom (0.95) the whole
        -- time it was closed, and GetStringWidth scales with the effective scale —
        -- so text written BEFORE Show() measured ~5% short and every Label with
        -- maxWidth elided. The labels below are filled while the dialog is closed
        -- (exactly the `refresh(); dialog:Show()` order a consumer uses) and their
        -- maxWidth is comfortably wider than the text.
        --
        -- PASS = no "…" anywhere. FAIL = trailing ellipsis, worse on longer lines.
        y = addLabel("Text measure (FR-073) — labels written while CLOSED must not elide", y)

        local measureDlg = Craft.Dialog:Create(UIParent, {
            title       = "Elegir objeto",
            description = "Ningun label de aqui deberia salir con puntos suspensivos",
            size        = "xl",
        })
        table.insert(comps, measureDlg)

        local mContent = measureDlg:GetContent()
        local SAMPLES = {
            "Ribbon of Coiled Malice",
            "Chestguard of the Unhinged Chronicler",
            "Bracers of Everlasting Contemplation and Woe",
        }
        local mLabels = {}
        for i, text in ipairs(SAMPLES) do
            -- maxWidth 400 over names that measure ~165-330px: only a mis-measure
            -- can truncate these.
            local l = Craft.Label:Create(mContent, {
                text = "", maxWidth = 400,
                color = { r=t.foreground.r, g=t.foreground.g, b=t.foreground.b, a=1 },
            })
            l:GetFrame():SetPoint("TOPLEFT", mContent, "TOPLEFT", 0, -((i - 1) * 22))
            -- SetText with the dialog still hidden — this is the failing moment.
            l:SetText(text)
            table.insert(comps, l)
            mLabels[i] = l
        end
        mContent:SetHeight(#SAMPLES * 22 + 8)

        local measureBtn = Craft.Button:Create(parent, { text="Open measure test", variant="outline" })
        measureBtn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -y)
        measureBtn:GetFrame():SetScript("OnClick", function()
            -- Re-write the text right before showing, the real consumer order.
            for i, l in ipairs(mLabels) do l:SetText(SAMPLES[i]) end
            measureDlg:Show()
        end)
        table.insert(comps, measureBtn)
        y = y + 48

        -- ── Header rule (FR-088) ─────────────────────────────────────────────
        -- OPT-IN, because Lyra's `.cn-dialog-header` has no border-b. The case that
        -- wants it is this one: content that starts with controls glued to the
        -- header, where the title, its description and the first row read as a
        -- single band. Open both and compare with the plain "Demo Dialog" above.
        y = addLabel("Header rule (FR-088) — headerBorder = true; comparar con el Demo Dialog de arriba", y)

        local ruledDlg = Craft.Dialog:Create(UIParent, {
            title        = "Elegir objeto",
            description  = "El separador marca donde acaba el encabezado",
            headerBorder = true,
        })
        table.insert(comps, ruledDlg)

        -- Controls glued to the header — without the rule the two bands merge.
        local rContent = ruledDlg:GetContent()
        local rSearch  = Craft.Input:Create(rContent, { placeholder = "Buscar objeto..." })
        rSearch:GetFrame():SetPoint("TOPLEFT",  rContent, "TOPLEFT",  0, 0)
        rSearch:GetFrame():SetPoint("TOPRIGHT", rContent, "TOPRIGHT", 0, 0)
        table.insert(comps, rSearch)
        rContent:SetHeight(40)

        ruledDlg:ShowFooter(52)
        local rFooter = ruledDlg:GetFooter()
        if rFooter then
            local rClose = Craft.Button:Create(rFooter, { text="Cerrar", variant="outline" })
            rClose:GetFrame():SetPoint("RIGHT", rFooter, "RIGHT", -16, 0)
            rClose:GetFrame():SetScript("OnClick", function() ruledDlg:Hide() end)
            table.insert(comps, rClose)
        end

        local ruledBtn = Craft.Button:Create(parent, { text="Open ruled header", variant="outline" })
        ruledBtn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -y)
        ruledBtn:GetFrame():SetScript("OnClick", function() ruledDlg:Show() end)
        table.insert(comps, ruledBtn)
        y = y + 48

        -- ── FR-102: fontFlags on title + description ─────────────────────────
        y = addLabel("FR-102 fontFlags = \"\" — activa 'Font outline' en Theme y compara con el Demo Dialog", y)
        local flagsDlg = Craft.Dialog:Create(UIParent, {
            title       = "Elegir plan",
            description = "fontFlags = \"\": título y descripción sin contorno",
            fontFlags   = "",
        })
        table.insert(comps, flagsDlg)
        local flagsBtn = Craft.Button:Create(parent, { text="Open without outline", variant="outline" })
        flagsBtn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -y)
        flagsBtn:GetFrame():SetScript("OnClick", function() flagsDlg:Show() end)
        table.insert(comps, flagsBtn)
        y = y + 48

        -- ── FR-119: modal scope + nudge ──────────────────────────────────────
        -- Three dialogs, one per scope. Click OUTSIDE each one while it is open:
        -- "screen" and "window" shake (and print to chat); "none" lets the click through.
        y = addLabel("FR-119 modal — clic fuera del diálogo: screen/window se sacuden, none deja pasar el clic", y)
        local function scopeDialog(modal, desc)
            local dlg = Craft.Dialog:Create(parent, {
                title       = "modal = " .. tostring(modal),
                description = desc,
                modal       = modal,
            })
            dlg:ShowFooter(52)
            local footer = dlg:GetFooter()
            local close = Craft.Button:Create(footer, { text = "Cerrar", variant = "outline" })
            close:GetFrame():SetPoint("RIGHT", footer, "RIGHT", -16, 0)
            close:GetFrame():SetScript("OnClick", function() dlg:Hide() end)
            table.insert(comps, close)
            if dlg._overlay then
                dlg._overlay:HookScript("OnMouseDown", function()
                    print("|cff88ccff[Craft FR-119]|r clic bloqueado por modal = " .. tostring(modal) .. " → Nudge()")
                end)
            end
            table.insert(comps, dlg)
            return dlg
        end
        local scopes = {
            { "screen", "Bloquea toda la pantalla (default)" },
            { "window", "Bloquea solo la ventana del Browser; el resto de la UI sigue usable" },
            { false,    "No bloquea nada: puedes seguir usando el Browser con el diálogo abierto" },
        }
        local x = 16
        for _, s in ipairs(scopes) do
            local dlg = scopeDialog(s[1], s[2])
            local btn = Craft.Button:Create(parent, { text = "modal = " .. tostring(s[1]), variant = "outline" })
            btn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
            btn:GetFrame():SetScript("OnClick", function() dlg:Show() end)
            table.insert(comps, btn)
            x = x + btn:GetFrame():GetWidth() + 8
        end
        y = y + 48

        -- ── FR-155: Esc closes only the top layer ─────────────────────────────
        -- Repro of QDT's case: a modal="window" dialog over the Browser window
        -- (a Craft.Window, on UISpecialFrames). Esc must close ONLY the dialog; with
        -- the inner one open, only the inner one. In combat Esc closes everything
        -- (documented degradation) — try both.
        y = addLabel("FR-155 Esc — abre y pulsa Esc: solo se cierra el diálogo de arriba, el Browser sigue abierto", y)
        local outerDlg, innerDlg
        innerDlg = Craft.Dialog:Create(parent, {
            title       = "Diálogo interior",
            description = "Esc cierra este; el de debajo sigue abierto.",
            modal       = "window",
            size        = "sm",
            onClose     = function() print("|cff88ccff[Craft FR-155]|r onClose: interior (Esc o X)") end,
        })
        table.insert(comps, innerDlg)
        outerDlg = Craft.Dialog:Create(parent, {
            title       = "Detalle de la run",
            description = "Esc cierra solo este diálogo, no la ventana del Browser.",
            modal       = "window",
            onClose     = function() print("|cff88ccff[Craft FR-155]|r onClose: exterior (Esc o X)") end,
        })
        outerDlg:ShowFooter(52)
        local of = outerDlg:GetFooter()
        local openInner = Craft.Button:Create(of, { text = "Abrir otro encima", variant = "outline",
            onClick = function() innerDlg:Show() end })
        openInner:GetFrame():SetPoint("RIGHT", of, "RIGHT", -16, 0)
        table.insert(comps, openInner)
        table.insert(comps, outerDlg)
        local escBtn = Craft.Button:Create(parent, { text = "FR-155: abrir diálogo (modal = window)", variant = "outline",
            onClick = function() outerDlg:Show() end })
        escBtn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -y)
        table.insert(comps, escBtn)
        y = y + 48

        -- ── FR-156: backdrop intensity ────────────────────────────────────────
        y = addLabel("FR-156 overlayAlpha — intensidad del fondo (default 0.10 = bg-black/10)", y)
        x = 16
        for _, a in ipairs({ 0.10, 0.25, 0.50 }) do
            local dlg = Craft.Dialog:Create(parent, {
                title        = ("overlayAlpha = %.2f"):format(a),
                description  = "El fondo oscurece solo la ventana bloqueada.",
                modal        = "window",
                overlayAlpha = a,
            })
            table.insert(comps, dlg)
            local btn = Craft.Button:Create(parent, { text = ("%.2f"):format(a), variant = "outline",
                onClick = function() dlg:Show() end })
            btn:GetFrame():SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
            table.insert(comps, btn)
            x = x + btn:GetFrame():GetWidth() + 8
        end
        y = y + 48

        return {
            height  = y + 24,
            cleanup = function()
                for _, c in ipairs(comps) do if c.Destroy then c:Destroy() end end
            end,
        }
    end,
}
