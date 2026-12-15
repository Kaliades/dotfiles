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

-- Lokalne CLI `rex` z poziomu akcji. Rex.app odpala akcje z TEGO pliku na Macu,
-- ale `rex.call` idzie do serwera, który ma bieżącą sesję — na zdalnym hoście
-- (np. vibe) trafia tam. `rex.exec` startuje zawsze na Macu, więc `rex api call`
-- bez -S trafia w lokalny serwer (~25 ms na wywołanie). Serwer wbudowany w Rex.app
-- ma ubogi PATH (bez /opt/homebrew/bin), więc gołe "rex" nie istnieje — próbujemy
-- pełnych ścieżek: binarka z aplikacji, potem brew, potem PATH. Pierwsza działająca
-- zostaje zapamiętana.
local REX_BINS = {
  "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
  "/opt/homebrew/bin/rex",
  "/usr/local/bin/rex",
  "rex",
}
local rex_bin
local function run_rex(tail)
  local r, err
  for _, bin in ipairs(rex_bin and { rex_bin } or REX_BINS) do
    local argv = { bin } -- bez table.unpack (Lua w Rexie go nie ma)
    for _, a in ipairs(tail) do argv[#argv + 1] = a end
    r, err = rex.exec(argv, { timeout = 10 })
    if r then rex_bin = bin; break end -- nil = programu nie ma, próbuj dalej
  end
  return r, err
end
local function local_call(method, args)
  local tail = { "--autostart=false", "api", "call", method }
  if args then tail[#tail + 1] = rex.json.encode(args) end
  local r, err = run_rex(tail)
  if not r then return nil, err end
  if not r.ok then return nil, (r.stderr ~= "" and r.stderr or ("exit " .. r.code)) end
  return rex.json.decode(r.stdout)
end

-- Komendy na zdalnym hoście. Ta wersja Rexa nie ma jeszcze rex.exec.session ani
-- metody API do uruchomienia komendy, więc idziemy zwykłym ssh z Maca: endpoint
-- hosta (`ssh://[user@]host[:port]`) bierzemy z `rex hosts list` po etykiecie albo
-- ID z ctx.server. ssh czyta ~/.ssh/config (klucze, agent), BatchMode = nigdy nie
-- pyta, ClearAllForwardings = nie próbuje drugi raz stawiać LocalForwardów.
local function ssh_base(server)
  local r, err = run_rex({ "hosts", "list", "--json" })
  if not (r and r.ok) then return nil, "rex hosts list: " .. tostring(err or r.stderr) end
  for _, h in ipairs((rex.json.decode(r.stdout) or {}).hosts or {}) do
    local host = h.host or {}
    if host.label == server or host.id == server then
      for _, ep in ipairs(host.endpoints or {}) do
        local target, port = ep:match("^ssh://([^:/]+):?(%d*)")
        if target then
          local argv = { "/usr/bin/ssh", "-o", "BatchMode=yes", "-o", "ClearAllForwardings=yes",
                         "-o", "ConnectTimeout=5" }
          if port ~= "" then argv[#argv + 1] = "-p"; argv[#argv + 1] = port end
          argv[#argv + 1] = target
          return argv
        end
      end
      return nil, "host „" .. server .. "” nie ma adresu ssh://"
    end
  end
  return nil, "nie znam hosta „" .. tostring(server) .. "” (rex hosts list)"
end
local function ssh_exec(base, cmd)
  local argv = {}
  for _, a in ipairs(base) do argv[#argv + 1] = a end
  argv[#argv + 1] = cmd
  return rex.exec(argv, { timeout = 15 })
end

-- o w trybie nav: porty — kto słucha na jakim porcie i gdzie, z opcją ubicia.
-- Dwa źródła: (1) panele Rexa przez metodę terminala `ports` (port → proces →
-- sesja/panel/cwd), (2) `lsof` dla reszty systemu — łapie serwery, które
-- przeżyły zamknięcie sesji. Z lsof odsiewamy aplikacje GUI (.app, /System)
-- i procesy `claude` (ich lokalne porty to nie dev serwery — ubicie = ubicie sesji).
-- Na zdalnym hoście (ctx.server, np. vibe) wszystko dzieje się TAM: panele z serwera
-- hosta, reszta systemu przez `ss` po ssh (Linux, bez lsof), kill też po ssh —
-- inaczej PID z vibe trafiłby w przypadkowy proces na Macu.
-- Z CLI: `rex do ports` zwraca samą listę jako JSON (picker działa tylko z klawisza).
local function collect_ports(ctx)
  local rows, seen = {}, {}
  local function add(row)
    local key = row.pid .. ":" .. row.port
    if not seen[key] then seen[key] = true; rows[#rows + 1] = row end
  end

  local list = rex.call("session.list") or {}
  for _, s in ipairs(list.sessions or {}) do
    -- do cudzej sesji trzeba się podpiąć (inaczej view/ports = conflict); odpinamy po skanie
    local view = rex.call("session.view", { session_id = s.session_id })
    local attached = false
    if not view then
      local a = rex.call("session.attach", { session_id = s.session_id })
      view, attached = a and a.view, a ~= nil
    end
    view = view or {}
    for _, w in ipairs(view.windows or {}) do
      for _, l in ipairs(w.layers or {}) do
        for _, b in ipairs(l.blocks or {}) do
          if b.creator_name == "com.superlogical.terminal" then
            local r = rex.call("block.method",
              { session_id = s.session_id, block_id = b.block_id, method = "ports" })
            local procs = {}
            for _, p in ipairs(r and r.processes or {}) do procs[p.pid] = p end
            for _, p in ipairs(r and r.ports or {}) do
              local pr = procs[p.pid] or {}
              local name = (pr.script or pr.argv0 or pr.name or "?"):match("[^/]+$")
              if name ~= "claude" then
                add{ port = p.port, pid = p.pid, name = name, cwd = pr.cwd,
                     where = (s.label or "?") .. " › " .. (b.label or "panel"),
                     session_id = s.session_id, block_id = b.block_id }
              end
            end
          end
        end
      end
    end
    if attached then rex.call("session.detach", { session_id = s.session_id }) end
  end

  -- reszta systemu na zdalnym hoście: `ss -ltnpH` (Linux). Kolumny: stan, kolejki,
  -- adres:port, peer, users:(("nazwa",pid=N,fd=M)). Cudze procesy nie mają pid → pomijamy.
  if ctx.server then
    local base, err = ssh_base(ctx.server)
    if not base then error(err, 0) end
    local res = ssh_exec(base, "ss -ltnpH")
    if not (res and res.ok) then
      error("ss na " .. ctx.server .. " nie wyszło: " .. ((res and res.stderr) or "?"), 0)
    end
    for line in res.stdout:gmatch("[^\n]+") do
      local addr = line:match("^%S+%s+%S+%s+%S+%s+(%S+)")
      local port = addr and tonumber(addr:match(":(%d+)$"))
      local name, pid = line:match('users:%(%("([^"]+)",pid=(%d+)')
      pid = tonumber(pid)
      if port and pid and name ~= "claude" then
        add{ port = port, pid = pid, name = name, where = "poza Rexem" }
      end
    end
    table.sort(rows, function(a, b) return a.port < b.port end)
    return rows, base
  end

  -- reszta systemu: lsof (p = pid, c = komenda, n = adres:port)
  local ls = rex.exec{ "lsof", "-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn" }
  local found, pids, pid, cmd = {}, {}, nil, nil
  for line in ((ls and ls.stdout) or ""):gmatch("[^\n]+") do
    local t, v = line:sub(1, 1), line:sub(2)
    if t == "p" then pid = tonumber(v)
    elseif t == "c" then cmd = v
    elseif t == "n" then
      local port = tonumber(v:match(":(%d+)$"))
      if port and pid and not seen[pid .. ":" .. port] then
        found[#found + 1] = { port = port, pid = pid, name = cmd }
        pids[#pids + 1] = tostring(pid)
      end
    end
  end
  if #found > 0 then
    -- pid → { ppid, ścieżka }; helpery aplikacji (np. „Raycast Backend”) mają
    -- nazwę zamiast ścieżki, więc patrzymy też na rodzica
    local procs = {}
    local ps = rex.exec{ "ps", "-axo", "pid=,ppid=,comm=" }
    for p, pp, path in ((ps and ps.stdout) or ""):gmatch("%s*(%d+)%s+(%d+)%s+([^\n]+)") do
      procs[tonumber(p)] = { ppid = tonumber(pp), path = path }
    end
    local function is_gui(path)
      return path and (path:find("%.app/") or path:find("^/System/") or path:find("^/usr/"))
    end
    for _, f in ipairs(found) do
      local me = procs[f.pid] or {}
      local parent = procs[me.ppid or 0] or {}
      if not is_gui(me.path) and not is_gui(parent.path) and f.name ~= "claude" then
        f.where = "poza Rexem"
        add(f)
      end
    end
  end

  table.sort(rows, function(a, b) return a.port < b.port end)
  return rows
end

rex.action{
  name  = "ports",
  title = "Ports…",
  description = "Lista portów (panele Rexa + reszta systemu): skocz do panelu albo ubij proces.",
  run = function(ctx)
    local rows, ssh = collect_ports(ctx)
    -- z CLI (`rex do ports`) bez pickera — sama lista jako JSON
    if ctx.origin ~= "key" and ctx.origin ~= "palette" then return { ports = rows } end
    local home = os.getenv("HOME") or ""
    local items = {}
    for i, r in ipairs(rows) do
      local cwd = r.cwd and (" · " .. (r.cwd:sub(1, #home) == home and "~" .. r.cwd:sub(#home + 1) or r.cwd)) or ""
      items[i] = { id = tostring(i), icon = "terminal",
                   title = ":" .. r.port .. "  " .. r.name,
                   subtitle = r.where .. " · pid " .. r.pid .. cwd }
    end

    local id = rex.ui.pick{ title = ctx.server and ("Porty — " .. ctx.server) or "Porty", placeholder = "filtruj po porcie / nazwie / sesji", items = items }
    if id == nil then return end
    local r = rows[tonumber(id)]

    local choices = {
      { id = "term", title = "Ubij :" .. r.port .. " (" .. r.name .. ", pid " .. r.pid .. ")", subtitle = "SIGTERM — grzecznie" },
      { id = "kill", title = "Ubij siłą", subtitle = "SIGKILL — gdy TERM nie pomógł" },
    }
    if r.block_id then
      table.insert(choices, 1, { id = "go", title = "Przejdź do panelu", subtitle = r.where })
    end
    local what = rex.ui.pick{ title = ":" .. r.port .. "  " .. r.name, items = choices }
    if what == "go" then
      rex.client.queue("session.select", { session_id = r.session_id })
      rex.call("session.focus_block", { session_id = r.session_id, block_id = r.block_id })
    elseif what == "term" or what == "kill" then
      local sig = what == "kill" and "-KILL" or "-TERM"
      local res -- PID z hosta → kill TYLKO na hoście (nigdy fallback na Maca)
      if ssh then res = ssh_exec(ssh, "kill " .. sig .. " " .. r.pid)
      else res = rex.exec{ "kill", sig, tostring(r.pid) } end
      if not (res and res.ok) then
        error("kill " .. r.pid .. " nie wyszedł: " .. ((res and res.stderr) or "?"), 0)
      end
    end
  end,
}
rex.bind("nav/o", "ports")

-- t w trybie nav: monitor CPU/RAM (btop) w pływającym panelu — przełącznik:
-- nie ma → otwiera; widoczny → minimalizuje; zminimalizowany → przywraca.
-- btop działa dalej w tle po schowaniu (historia wykresów zostaje).
rex.action{
  name  = "monitor",
  title = "Toggle System Monitor",
  description = "Pokazuje/chowa btop (CPU, RAM, procesy) w pływającym panelu.",
  run = function(ctx)
    local view, err = rex.session.view{}
    if not view then error(err, 0) end

    local here
    for _, win in ipairs(view.windows or {}) do
      for _, layer in ipairs(win.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then here = win end
          if layer.kind == "floating" and b.label == "btop" then
            if layer.state == "minimized" then
              rex.session.set_layer_state{ layer_id = layer.layer_id, state = "normal" }
              rex.session.focus_block{ block_id = b.block_id }
            else
              rex.session.set_layer_state{ layer_id = layer.layer_id, state = "minimized" }
            end
            return
          end
        end
      end
    end

    local _, nerr = rex.session.new_layer{
      window_id = here and here.window_id or view.active_window_id,
      bounds = { 0.08, 0.08, 0.84, 0.84 },
      focus = true,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        label = "btop",
        options = { command = { "btop" } },
      },
    }
    if nerr then error(nerr, 0) end
  end,
}
rex.bind("nav/t", "monitor")

-- s w trybie nav: muzyka (ncspot) — JEDNA instancja w dedykowanej sesji „music”,
-- więc nie zduplikuje się jak pływający panel per sesja. Skrót przełącza:
-- z dowolnej sesji → skok do „music” (tworzy ją z ncspot, jeśli jej nie ma);
-- z „music” → powrót do sesji, z której przyszedłeś. Po `q` w ncspot zostaje
-- martwy terminal — następne wciśnięcie sprząta sesję i odpala ncspot od nowa.
--
-- Muzyka gra ZAWSZE na Macu, także gdy skrót wciśniesz w sesji na zdalnym hoście
-- (np. vibe). Rex.app odpala akcję lokalnie, ale `rex.call` idzie do serwera, który
-- ma bieżącą sesję — na remote utworzyłby „music” tam (bez ncspot i bez dźwięku).
-- Dlatego wszystkie wywołania idą przez lokalne CLI: `rex.exec` startuje komendę
-- zawsze na maszynie z tym plikiem, a `rex api call` bez -S trafia w lokalny serwer
-- (~25 ms na wywołanie, niezauważalne). ID sesji są globalne (UUID), więc klient
-- przełącza się między sesją lokalną a zdalną zwykłym `session.select`.
local music_back -- sesja, do której wracamy (żyje do reloadu configu)
rex.action{
  name  = "music",
  title = "Toggle Music (ncspot)",
  description = "Skacze do sesji „music” z ncspot (tworzy ją w razie potrzeby) i z powrotem.",
  run = function(ctx)
    local music
    for _, s in ipairs((local_call("session.list") or {}).sessions or {}) do
      if s.label == "music" then music = s.session_id end
    end

    if music and music == ctx.session_id then
      if music_back then
        rex.client.queue("session.select", { session_id = music_back })
      else
        rex.client.queue("session.previous")
      end
      return
    end

    -- sesja jest, ale ncspot już nie żyje (wyszedłeś `q`) → sprzątnij i utwórz od nowa
    if music then
      local view = local_call("session.view", { session_id = music })
      if not view then
        local a = local_call("session.attach", { session_id = music })
        view = a and a.view
      end
      local alive = false
      for _, w in ipairs((view or {}).windows or {}) do
        for _, l in ipairs(w.layers or {}) do
          for _, b in ipairs(l.blocks or {}) do
            if b.label == "ncspot" then
              -- zamknięty terminal zostaje w oknie; żywy = brak `last_exit`
              local pr = local_call("block.method",
                { session_id = music, block_id = b.block_id, method = "process" })
              if pr and not pr.last_exit then alive = true end
            end
          end
        end
      end
      if not alive then
        local_call("session.destroy", { session_id = music })
        music = nil
      end
    end

    if not music then
      local r, err = local_call("session.create", {
        label = "music",
        initial_windows = { {
          layout = rex.layout.block{
            flavor = "com.superlogical.terminal.shell",
            label = "ncspot",
            options = { command = { "ncspot" } },
          },
        } },
      })
      if not r then error(err, 0) end
      music = r.session_id
    end

    music_back = ctx.session_id
    rex.client.queue("session.select", { session_id = music })
  end,
}
rex.bind("nav/s", "music")

-- m w trybie nav: tryb „player” — pilot do ncspot BEZ przełączania się do niego.
-- Komendy idą przez gniazdo IPC ncspota (/tmp/ncspot-<uid>/ncspot.sock, tekst
-- linia = komenda, jak w `:` w ncspot). rex.exec startuje na Macu, więc pilot
-- działa także z sesji na zdalnym hoście. ncspot nie działa → komunikat w Rexie.
-- Tryb stały (jak nav): klikasz ile chcesz, Esc/Enter wychodzi.
-- Gniazdo IPC: komenda = linia tekstu; po połączeniu ncspot sam wysyła linię JSON
-- ze stanem (mode Playing/Paused/…, playable = utwór). exit 3 = ncspot nie działa.
-- Nowsze ncspoty nazywają gniazdo ncspot.<PID>.sock (starsze: ncspot.sock) —
-- bierzemy gniazdo żywego procesu, żeby nie trafić w martwe po crashu.
local NCSPOT_SH = 'd="/tmp/ncspot-$(id -u)"; sock=""; '
  .. 'for p in $(/usr/bin/pgrep -x ncspot); do [ -S "$d/ncspot.$p.sock" ] && { sock="$d/ncspot.$p.sock"; break; }; done; '
  .. '[ -n "$sock" ] || sock="$d/ncspot.sock"; [ -S "$sock" ] || exit 3; '
local function ncspot_send(cmd)
  local r, err = rex.exec({ "/bin/sh", "-c",
    NCSPOT_SH .. 'printf "%s\\n" "$1" | /usr/bin/nc -U -w 1 "$sock" >/dev/null',
    "sh", cmd }, { timeout = 3 })
  if not r then error(err, 0) end
  if r.code == 3 then error("ncspot nie działa (⌃Space → s go odpali)", 0) end
end
local function ncspot_status() -- nil, gdy ncspot nie działa
  local r = rex.exec({ "/bin/sh", "-c",
    NCSPOT_SH .. '(sleep 0.3) | /usr/bin/nc -U -w 1 "$sock" | head -n 1' }, { timeout = 3 })
  if not (r and r.ok) or r.stdout == "" then return nil end
  local ok, st = pcall(rex.json.decode, r.stdout)
  return ok and st or nil
end

rex.action{
  name  = "player_cmd",
  title = "ncspot: komenda",
  description = "Wysyła komendę (np. playpause, next) do działającego ncspota.",
  run = function(ctx, args)
    local cmd = args and args.cmd
    if not cmd then error("brak argumentu cmd", 0) end
    ncspot_send(cmd)
  end,
}

-- M w trybie nav: okienko z tym, co gra + pauza/wznów, następny, poprzedni.
-- Po wyborze zamyka się razem z trybem nav (od razu wracasz do pracy). Resztę
-- (głośność, przewijanie, shuffle/repeat) ma tryb „player” pod m.
rex.action{
  name  = "player_menu",
  title = "Music…",
  description = "Pokazuje, co gra w ncspot, i pozwala nim sterować z listy.",
  run = function(ctx)
    local st = ncspot_status()
    if not st then error("ncspot nie działa (⌃Space → s go odpali)", 0) end
    local mode = type(st.mode) == "table" and next(st.mode) or st.mode
    local t = st.playable or {}
    local playing = mode == "Playing"
    local now = t.title and ((playing and "▶ " or "⏸ ") .. t.title
      .. (t.artists and (" — " .. table.concat(t.artists, ", ")) or "")) or "Nic nie gra"

    local items = {
      { id = "playpause", title = playing and "⏸  Pauza" or "▶  Wznów", subtitle = t.album },
      { id = "next",      title = "⏭  Następny utwór" },
      { id = "previous",  title = "⏮  Poprzedni utwór" },
    }
    -- wyjście z trybu nav — kolejka klienta rusza po zakończeniu akcji, więc po
    -- wyborze (albo Esc w okienku) od razu wracasz do pracy, bez dodatkowego Esc
    rex.client.queue("client.mode.exit")

    local id = rex.ui.pick{ title = now, placeholder = "pauza, następny, poprzedni", items = items }
    if id ~= nil then ncspot_send(id) end
  end,
}
rex.bind("nav/shift+m", "player_menu")

rex.mode("player", { exclusive = true })
rex.bind("nav/m", "client.mode.enter", { name = "player" })
rex.bind("player/escape", "client.mode.exit")
rex.bind("player/enter", "client.mode.exit")
for key, cmd in pairs({
  space = "playpause",
  l = "next", h = "previous",          -- następny / poprzedni utwór
  k = "volup 5", j = "voldown 5",      -- głośność ±5%
  f = "seek +10s", b = "seek -10s", -- przewiń ±10 s
  s = "shuffle", r = "repeat",         -- przełączniki
}) do
  rex.bind("player/" .. key, "player_cmd", { cmd = cmd })
end
