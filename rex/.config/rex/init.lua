-- Rex — config serwera (stowowany jako ~/.config/rex/init.lua).
--
-- W Rex 1.0 init.lua obsługuje TYLKO bindy (rex.bind/rex.unbind), tryby (rex.mode),
-- własne akcje (rex.action) i reguły Program Resume (rex.set("resume.…")).
-- Wygląd (motyw, font, padding, Option jako Alt) to ustawienia APLIKACJI Rex.app —
-- trzyma je baza `defaults` (com.superlogical.rex), nie ten plik. Zmienia się je
-- w Settings albo z CLI akcjami klienta: `rex do client.setting.<id> value=…`
-- (wymaga Settings → General → Remote Control). Lista: `rex -C <klient> actions`.
--
-- Motyw przełącza skrypt `theme` (day/night/light) przez te same akcje; pliki
-- palet (format Ghostty) leżą obok, w themes/, i `theme` sam je importuje,
-- gdy Rex ich jeszcze nie zna (świeża maszyna).
--
-- Po edycji: `rex config check` (walidacja), `rex config reload` (Rex nie
-- obserwuje pliku). Mapa klawiszy: `rex keymap`.
--
-- Reszta skrótów to defaulty Rexa (cmd+k = session picker).

-- cmd+d: split „best fit” zamiast domyślnego splitu w jedną stronę — Rex
-- dzieli bieżący panel wzdłuż dłuższej osi (szeroki → obok, wysoki → pod spodem).
rex.bind("cmd+d", "pane.split.auto")

-- Zmiana nazwy bieżącej sesji (okienko z nazwą).
rex.bind("cmd+shift+r", "session.rename")

-- Pływające panele (odpowiednik floating panes z Zellija). Rex nie ma
-- „pokaż/ukryj wszystkie pływające” — jest tylko minimalizacja.
rex.bind("cmd+shift+f", "pane.new_floating")          -- nowy pływający panel
rex.bind("cmd+shift+e", "pane.float")                 -- oderwij bieżący panel od siatki
rex.bind("cmd+shift+m", "pane.minimize_all_floating") -- schowaj wszystkie pływające

-- Tryb „nav” — nawigacja w stylu vima (jak prefix tmuxa, ale stały: siedzisz
-- w nim, aż wciśniesz Esc). exclusive = klawisze spoza trybu nie lecą do
-- terminala, więc literówka nic nie wpisze. ctrl+space jest wolne: systemowy
-- skrót „poprzednie źródło wejścia” jest wyłączony (jeden układ — Polski Pro).
rex.mode("nav", { exclusive = true })
rex.bind("ctrl+space", "client.mode.enter", { name = "nav" })
rex.bind("nav/escape", "client.mode.exit")
rex.bind("nav/enter", "client.mode.exit")

-- panele: hjkl = fokus, HJKL = przesuń panel, ctrl+hjkl = przesuń krawędź
-- (resize o 5% splitu; trzymaj w trybie i stukaj). Uwaga: przy włączonym
-- Autobalance ręczny rozmiar trzyma się do następnego otwarcia/zamknięcia panelu.
for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("nav/" .. key, "pane.focus." .. dir)
  rex.bind("nav/shift+" .. key, "pane.move." .. dir)
  rex.bind("nav/ctrl+" .. key, "pane.resize", { direction = dir })
end
rex.bind("nav/z", "pane.zoom")
rex.bind("nav/x", "pane.close")
rex.bind("nav/=", "pane.balance")

-- karty: n/p = następna/poprzednia, N/P = przesuń kartę, 1–9 = skok do karty
rex.bind("nav/n", "client.tab.next")
rex.bind("nav/p", "client.tab.previous")
rex.bind("nav/shift+n", "client.tab.move.forward")
rex.bind("nav/shift+p", "client.tab.move.backward")
for i = 1, 9 do
  rex.bind("nav/" .. i, "client.tab.goto", { index = i })
end

-- r w trybie nav: obróć split bieżącego panelu (obok siebie ⇄ jeden pod drugim),
-- jak rotate w tmuxie. Rex nie ma tego wbudowanego, a pane.move nie przeniesie
-- panelu w dół, gdy pod spodem nic nie ma — stąd własna akcja na API sesji.
-- Działa, gdy sąsiad w splicie to pojedynczy panel (typowo: 2 panele obok siebie).
rex.action{
  name  = "rotate_split",
  title = "Rotate Split",
  description = "Zamienia split bieżącego panelu z poziomego na pionowy i odwrotnie.",
  run = function(ctx)
    local view, err = rex.session.view{}
    if not view then error(err, 0) end

    -- znajdź split, którego bezpośrednim dzieckiem jest bieżący panel
    local function find(node)
      local s = node and node.split
      if not s then return nil end
      for _, side in ipairs({ "before", "after" }) do
        if s[side].block_id == ctx.block_id then return s, side end
        local hit, hside = find(s[side])
        if hit then return hit, hside end
      end
    end

    for _, win in ipairs(view.windows or {}) do
      for _, layer in ipairs(win.layers or {}) do
        local split, side = find(layer.layout)
        if split then
          local other = split[side == "before" and "after" or "before"]
          if not other.block_id then
            error("Sąsiad tego panelu to kilka paneli — obróć najpierw wewnętrzny split", 0)
          end
          local _, merr = rex.session.move_block{
            block_id = ctx.block_id,
            anchor_block_id = other.block_id,
            direction = split.direction == "horizontal" and "vertical" or "horizontal",
            side = side,
            ratio = split.ratio,
          }
          if merr then error(merr, 0) end
          return
        end
      end
    end
    error("Ten panel nie jest w splicie — nie ma czego obracać", 0)
  end,
}
rex.bind("nav/r", "rotate_split")
