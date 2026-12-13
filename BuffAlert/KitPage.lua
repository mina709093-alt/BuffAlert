-- (0.8.0) 설정 › 알림 = 아제로스 비서 코어 공통 페이지 틀(AzerothCompanion.Get("Kit"), 코어 0.5.0+) 카드 페이지
--   AGENTS.md 0-0절 / research/main_ui/14_PAGE_KIT.md: 위 도구줄 [현재 버프로 설정], 숫자 칸(관리 중·지금 빠진 버프·소리),
--   왼쪽 관리 중인 버프 목록 카드(있음·없음 알약, [현재 버프 추가] [고른 버프 빼기] [목록 비우기]),
--   오른쪽 소리 · 아이콘 설정 줄 카드(알림음·반복·사망음·아이콘 위치, 듣기 = 같은 줄 셋째 단추, 0.10.0).
--   Companion.lua가 코어에 Kit가 있으면 예전 창을 붙이지(EmbedWindow) 않고 NS.KitRegister(ac)를 부릅니다.
--   /버프·미니맵 단추는 메인 창을 쓰는 중이면 이 페이지를 열고 닫습니다(BuffAlert.lua ToggleFrame → NS.KitToggle).
--   메인 창을 안 쓰면(예전 창 스위치) 예전 설정 창이 그대로 뜹니다. 투명도는 예전 창 바탕용이라 예전 창에만 있습니다.
--   경고 아이콘(BuffAlertIcons, 보안 단추)은 화면에 따로 그대로입니다. 새 전역·저장 칸 없음.
local _, NS = ...
if type(NS) ~= "table" then return end

local KP = {}
NS.KitPage = KP

local function kitOf(ac)
  if type(ac) ~= "table" or type(ac.Get) ~= "function" or type(ac.RegisterPage) ~= "function" then return nil end
  local ok, k = pcall(ac.Get, "Kit")
  return ok and type(k) == "table" and k or nil
end
KP.KitOf = kitOf

-- (0.10.3) 위치 옮기기: [이동]을 누르면 메인 창이 화면을 가리지 않게 닫고, 화면 위 가운데에 작은 [위치 고정] 단추를 띄움.
--   [위치 고정] = 이동 끝(stop) + 메인 창 설정 › 알림 다시 열기. 다른 길로 끝나면(명령, 페이지의 [고정]) 단추만 숨기고 다시 열지 않음.
--   kind = "icon"(경고 아이콘) | "skill"(스킬 알림). 예전 창을 쓰는 중이면 아무것도 하지 않음(KP.Native)
local bar
local function moveBar()
  if bar then return bar end
  local ok, S = pcall(KP.ac.Get, "Skin")
  if not ok or type(S) ~= "table" or type(S.NewButton) ~= "function" then return nil end
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(316, 40)
  f:SetPoint("TOP", UIParent, "TOP", 0, -56)
  f:SetFrameStrata("DIALOG")
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints(f)
  S.Solid(f.bg, S.T.bg2, 0.95)
  f.edge = S.Edge(f, S.T.lineStrong, 1)
  f.hint = S.Text(f, false, S.TYPE.body, S.T.text)
  f.hint:SetPoint("LEFT", f, "LEFT", 14, 0)
  f.hint:SetText("끌어서 옮긴 뒤 누르세요")
  f.btn = S.NewButton(f, "위치 고정", "primary", 100, 30)
  f.btn:SetPoint("RIGHT", f, "RIGHT", -5, 0)
  f.btn:SetScript("OnClick", function() KP.FinishMove() end)
  f:Hide()
  bar = f
  return f
end

function KP.BeginMove(kind, stop)
  if not KP.Native() then return false end
  -- 다른 것을 옮기던 중이면 그것부터 고정
  local old = KP.move
  KP.move = nil
  if old and old.kind ~= kind then pcall(old.stop) end
  local f = moveBar()
  if not f then return false end
  KP.move = { kind = kind, stop = stop }
  f:Show()
  pcall(KP.ac.CloseMain)
  return true
end

-- 이동이 다른 길로 끝남: 단추만 숨김
function KP.EndMove(kind)
  if not (KP.move and KP.move.kind == kind) then return end
  KP.move = nil
  if bar then bar:Hide() end
end

-- [위치 고정]
function KP.FinishMove()
  local m = KP.move
  KP.move = nil
  if bar then bar:Hide() end
  if not m then return end
  pcall(m.stop)
  if type(KP.ac.MarkPageDirty) == "function" then pcall(KP.ac.MarkPageDirty, "settings", "alerts") end
  pcall(KP.ac.OpenMain, "settings", "alerts")
end
function KP.MoveBar() return bar end -- 시험용

function KP.Native()
  local ac = KP.ac
  if not (ac and kitOf(ac)) or type(ac.UsesMainWindow) ~= "function" then return false end
  local ok, on = pcall(ac.UsesMainWindow)
  return ok and on == true
end

local function settingDefs(pg)
  local A = NS.API
  -- (0.10.0) 줄이 카드 밖으로 넘치지 않게: 설명은 한 줄, 듣기는 같은 줄의 셋째 단추(값이 함수면 실행만)
  local function onoff(key, label, desc, get, set, play)
    local choices = { { "켜짐", true }, { "꺼짐", false } }
    if play then choices[3] = { "듣기", play, w = 56 } end
    return { key = key, label = label, desc = desc, choices = choices,
      get = get, set = function(v)
        if type(v) == "function" then v() return end
        set(v) KP.Draw(pg, true)
      end }
  end
  return {
    { title = "소리", defs = {
      onoff("sound", "알림음", "버프가 사라지면 한 번 울립니다.", function() return A.DB().sound ~= false end, A.SetSound, A.PlayAlert),
      onoff("repeat", "알림음 반복", "다시 걸 때까지 되풀이합니다.", function() return A.DB().repeatSound and true or false end, A.SetRepeat),
      onoff("death", "사망음", "죽으면 한 번 재생합니다.", function() return A.DB().deathSound ~= false end, A.SetDeath, A.PlayDeath),
    } },
    { title = "아이콘", defs = {
      { key = "move", label = "알림 아이콘 위치", desc = "[이동] 뒤 끌어 옮기고 [위치 고정]",
        choices = { { "이동", true }, { "고정", false } },
        get = function() return A.DB().unlocked and true or false end, set = function(v)
          A.SetMove(v)
          KP.Draw(pg, true)
          if v then KP.BeginMove("icon", function() A.SetMove(false) end) else KP.EndMove("icon") end
        end },
    } },
    -- (0.9.0) 스킬 사용 알림(SkillFeed.lua) 켬·끔과 모양
    NS.SkillFeed and { title = "스킬 알림", defs = NS.SkillFeed.SettingDefs(function() KP.Draw(pg, true) end) } or nil,
  }
end

local function build(parent, pg)
  local K = kitOf(KP.ac)
  local A = NS.API
  local P = K.ListDetail(parent, { toolbar = true, stats = 3, listTitle = "관리 중인 버프", detailTitle = "소리 · 아이콘", ratio = 0.52,
    list = { rightW = 1, empty = "",
      onSelect = function(it) pg.sel = it.key KP.Draw(pg, true) end,
      onRight = function(it) if it.e and A.Remove(it.e) then pg.sel = nil KP.Draw(pg, true) end end } })
  pg.P = P
  P.detail:Hide()
  pg.S = K.Settings(P.detailCard.body, { groups = settingDefs(pg) })
  pg.setBtn = P.toolbar:SetPrimary("현재 버프로 설정", function() A.SetFromCurrent(false) pg.sel = nil KP.Draw(pg) end, 150)
  pg.clearBtn = P.listCard:AddHeadButton("목록 비우기", "secondary", 84, function() A.ClearAll() pg.sel = nil KP.Draw(pg) end)
  pg.delBtn = P.listCard:AddHeadButton("고른 버프 빼기", "secondary", 100, function()
    for _, e in ipairs(A.List()) do
      if e.name == pg.sel then if A.Remove(e) then pg.sel = nil end break end
    end
    KP.Draw(pg, true)
  end)
  pg.addBtn = P.listCard:AddHeadButton("현재 버프 추가", "secondary", 100, function() A.SetFromCurrent(true) KP.Draw(pg, true) end)
end

function KP.Draw(pg, keepOff)
  local A = NS.API
  local s = KP.ac.Get("Skin")
  local T = s and s.T or {}
  local db = A.DB() or {}
  local list = A.List()
  local miss = {}
  for _, e in ipairs(list) do if A.State(e.name) == false then miss[#miss + 1] = e.name end end
  local st = pg.P.stats
  st:Set(1, "관리 중인 버프", tostring(#list), #list > 0 and "사라지면 아이콘과 알림음" or "버프를 건 뒤 [현재 버프로 설정]", #list > 0 and T.text or T.muted)
  st:Set(2, "지금 빠진 버프", tostring(#miss), #miss > 0 and table.concat(miss, ", ") or "모두 걸려 있음", #miss > 0 and T.danger or T.success)
  st:Set(3, "소리", (db.sound ~= false) and "알림음 켬" or "알림음 끔", "사망음 " .. ((db.deathSound ~= false) and "켬" or "끔")
    .. (db.repeatSound and " · 반복 켬" or ""), (db.sound ~= false) and T.accent or T.muted)
  pg.P.toolbar:SetPills({}, nil, nil)
  local items, has = {}, false
  for _, e in ipairs(list) do
    local v = A.State(e.name)
    local pill = v == true and { "있음", T.success } or v == false and { "없음", T.danger } or { "확인 중", T.muted }
    items[#items + 1] = { key = e.name, e = e, title = e.name, icon = e.icon or "Interface\\Icons\\INV_Misc_QuestionMark", pill = pill }
    if e.name == pg.sel then has = true end
  end
  if not has then pg.sel = nil end
  pg.P.list.sel = pg.sel
  pg.P.list:SetEmpty("아직 등록된 버프가 없습니다. 관리할 버프를 모두 건 뒤 [현재 버프로 설정]을 누르세요. 줄을 오른쪽 클릭하면 목록에서 뺍니다.")
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  pg.delBtn:SetShown(pg.sel ~= nil)
  pg.clearBtn:SetShown(#items > 0)
  pg.S.Refresh()
end

-- 메인 창 설정 › 알림 페이지 등록 (/버프·미니맵 단추는 NS.KitToggle로 이 페이지를 엶)
function KP.Register(ac)
  KP.ac = ac
  pcall(ac.RegisterPage, "settings", "alerts", { title = "알림", order = 30, module = "BuffAlert",
    build = function(parent, pg) KP.pg = pg build(parent, pg) end,
    refresh = function(pg) if pg.P then KP.Draw(pg, true) end end })
  NS.KitToggle = function()
    if not KP.Native() then return false end
    local ok, shown, cat, id = pcall(ac.MainState)
    if ok and shown and cat == "settings" and id == "alerts" then pcall(ac.CloseMain)
    else
      if type(ac.MarkPageDirty) == "function" then pcall(ac.MarkPageDirty, "settings", "alerts") end
      pcall(ac.OpenMain, "settings", "alerts")
    end
    return true
  end
end
