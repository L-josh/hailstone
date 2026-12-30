-- tests/lib/blizzard_ui.lua: the pieces of the game's own UI that Hailstone's window stands on and the small game lacks.
-- Call once: require("lib.blizzard_ui")(H). Then a client made with H.WITH_UI = true can open the window.
return function(H)
	if H.blizzardUI then return H.blizzardUI end -- (set up once, however many test files ask)
	local T
	for i = 1, 60 do
		local name, v = debug.getupvalue(H.createFrame, i)
		if name == "TEMPLATES" then T = v break end
	end
	assert(T, "TEMPLATES")
	local make, makeText = H.createFrame, H.classes.Frame.CreateFontString
	local function tex(f, layer) return f:CreateTexture(nil, layer or "BACKGROUND") end
	T.PortraitFrameTemplate = function(f, s, client)
		f.PortraitContainer = make(client, "Frame", nil, f)
		f.PortraitContainer.portrait = tex(f.PortraitContainer, "ARTWORK")
		f.TitleContainer = make(client, "Frame", nil, f)
		f.TitleContainer.TitleText = f.TitleContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		f.TitleContainer.TitleText:SetPoint("TOP", f, "TOP", 0, -5)
		f.CloseButton = make(client, "Button", nil, f, "UIPanelCloseButton")
		f.CloseButton:SetSize(24, 24)
		f.CloseButton:SetPoint("TOPRIGHT", 1, 0)
		f.Bg = tex(f)
		f.SetTitle = function(self, t) self.TitleContainer.TitleText:SetText(t) end
		f.SetPortraitToAsset = function(self, t) self.PortraitContainer.portrait:SetTexture(t) end
	end
	T.InsetFrameTemplate = function(f) f.Bg = tex(f) f.NineSlice = make(H.state[f].client, "Frame", nil, f) end
	T.TooltipBackdropTemplate = function(f) f.NineSlice = make(H.state[f].client, "Frame", nil, f) end
	T.PanelTabButtonTemplate = function(f, s, client)
		s.normalFont = { path = "Fonts\\FRIZQT__.TTF", size = 10, flags = "" }
		f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		f.Text:SetPoint("CENTER")
		s.fontString = f.Text
		f:SetSize(80, 32)
	end
	T.SearchBoxTemplate = function(f, s, client)
		T.InputBoxTemplate(f, s, client)
		f.Instructions = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		f.Instructions:SetPoint("LEFT", 16, 0)
		f.Instructions:SetWordWrap(false)
		f.clearButton = make(client, "Button", nil, f)
		f.searchIcon = tex(f, "OVERLAY")
	end
	T.LoadingSpinnerTemplate = function(f) end
	T.DialogBorderTemplate = function(f) f:SetAllPoints() f.Bg = tex(f) end
	T.DialogBorderNoCenterTemplate = function(f) f:SetAllPoints() end

	do -- a font string starts in its font's own colour (the small game keeps only path and size)
		local all = require("lib.game_fonts")
		local function ink(fs, name)
			if type(name) ~= "string" then return end
			H.state[fs].fontInk = all[name] and all[name].ink or { 1, 0.82, 0 }
			H.state[fs].fontShadow = all[name] and all[name].shadow or nil
		end
		-- in the game a font string's width of 0 means as wide as its words
		local lookup = H.classes.FontString
		local wide = lookup.SetWidth
		while not wide do lookup = lookup.__parent wide = lookup.SetWidth end
		H.classes.FontString.SetWidth = function(self, n) if n == 0 then H.state[self].w = nil else return wide(self, n) end end
		local mk, set = H.classes.Frame.CreateFontString, H.classes.FontString.SetFontObject
		H.classes.Frame.CreateFontString = function(self, n, l, font) local fs = mk(self, n, l, font) ink(fs, font) return fs end
		H.classes.FontString.SetFontObject = function(self, font) ink(self, font) return set(self, font) end
	end

	H.classes.EditBox.SetTextInsets = function(self, l, r) H.state[self].insets = { l, r } end
	H.classes.EditBox.SetJustifyH = function(self, j) H.state[self].justifyH = j end
	do -- a picture replaces what the texture showed before; stretch margins are kept for tools/draw.py
		local X = H.classes.Texture
		local file, colour, atlas = X.SetTexture, X.SetColorTexture, X.SetAtlas
		local function wipe(self) local s = H.state[self] s.atlas, s.slice = nil, nil end
		X.SetTexture = function(self, ...) wipe(self) return file(self, ...) end
		X.SetColorTexture = function(self, ...) wipe(self) return colour(self, ...) end
		X.SetAtlas = function(self, ...)
			local s = H.state[self]
			s.texture, s.color, s.slice, s.texCoord, s.coords, s.texcoord = nil, nil, nil, nil, nil, nil
			return atlas(self, ...)
		end
		X.SetTextureSliceMargins = function(self, l, t, r, b) H.state[self].slice = { l, t, r, b } end
	end

	local fonts
	H.blizzardUI = function(client)
		local env = client.api or client.env
		if not fonts then
			for i = 1, 60 do
				local name, v = debug.getupvalue(makeText, i)
				if name == "FONT_OBJECTS" then fonts = v break end
			end
			for name, f in pairs(require("lib.game_fonts")) do fonts[name] = { path = f.path, size = f.size, flags = f.flags } end
			local mask = H.classes.Texture.AddMaskTexture
			H.classes.Texture.AddMaskTexture = function(self, m) H.state[self].masked = true return mask(self, m) end
		end
		env.PanelTemplates_TabResize = function(t) t:SetWidth(math.max(60, (t.Text:GetStringWidth() or 0) + 40)) end
		env.PanelTemplates_SelectTab = function(t) t.selected = true end
		env.PanelTemplates_DeselectTab = function(t) t.selected = false end
		env.SetPortraitTexture = env.SetPortraitTexture or function(t, unit) t:SetTexture("portrait:" .. tostring(unit)) end
		-- the two continents on the world map (the small game has no rectangles for them)
		local real = env.C_Map.GetMapRectOnMap
		local RECT = { [1414] = { -0.1859, 0.6341, 0.0677, 0.8877 }, [1415] = { 0.3715, 1.1592, 0.0815, 0.8691 } }
		env.C_Map.GetMapRectOnMap = function(id, top)
			if top == 947 and RECT[id] then return unpack(RECT[id]) end
			return real(id, top)
		end
		local sizes = os.getenv("HAIL_ART") and loadfile(os.getenv("HAIL_ART") .. "/atlas.lua")
		sizes = sizes and sizes()
		if sizes then -- (pictures only) which art this client has, and its size
			env.C_Texture = env.C_Texture or {}
			-- (a "-c60" picture stands in for the plain name, as this client does it)
			env.C_Texture.GetAtlasInfo = function(n)
				n = n:lower()
				for _, k in ipairs({ n .. "-c60", n }) do
					local s, hi = sizes[k], sizes[k .. "-2x"]
					if s or hi then
						return { width = s and s[1] or hi[1] / 2, height = s and s[2] or hi[2] / 2, file = "atlas:" .. k, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
					end
				end
			end
		end
		client.menus = {}
		env.MenuUtil = { CreateContextMenu = function(owner, fn)
			local m = { items = {} }
			local root = {}
			function root:CreateTitle(t) m.title = t end
			function root:CreateButton(t, f) m.items[#m.items + 1] = { t, f } end
			function root:CreateDivider() end
			fn(owner, root)
			client.menus[#client.menus + 1] = m
			return m
		end }
		if type(env.Settings) == "table" then
			local S = env.Settings
			S.RegisterVerticalLayoutCategory = function(name) return { name = name, ID = name, GetID = function(c) return c.ID end, set = {} } end
			S.RegisterProxySetting = function(cat, var, kind, name, def, get, set)
				assert(type(def) == kind and type(get()) == kind, "setting " .. var)
				local s = { var = var, name = name, get = get, set = set }
				cat.set[#cat.set + 1] = s
				return s
			end
			S.CreateCheckbox = function(cat, s) s.box = true end
		end
	end
	return H.blizzardUI
end
