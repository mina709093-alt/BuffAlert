-- (0.3.0) 아제로스 비서 코어(AzerothCompanion)에 "연결"만 합니다.
--   · 코어가 없으면 아무것도 하지 않습니다. 이 애드온은 지금처럼 혼자 동작합니다.
--   · 코어가 있으면: 모듈 "BuffAlert"(옵션), /비서 상태 줄 한 줄
--   · (0.5.0) 모듈 끔 = 기능도 쉼: 버프 감시·알림 아이콘·알림음·사망음(BuffAlert.lua NS.SetCompanionOff).
--     설정 창·명령·저장 자료는 그대로. 코어가 없으면 끌 방법이 없으니 항상 켜져 있습니다.
--   · 코어는 PLAYER_LOGIN 때 찾습니다(로드 순서에 기대지 않음). 상태 줄은 저장 자료를 읽기만 합니다.
--   · 새 전역·새 저장 칸은 만들지 않습니다. 모든 코어 호출은 pcall.
local ADDON, NS = ...

local function core()
  local ac = rawget(_G, "AzerothCompanion")
  if type(ac) ~= "table" or type(ac.version) ~= "number" or ac.version < 1 then return nil end
  if type(ac.RegisterModule) ~= "function" then return nil end
  return ac
end

local function plain(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) == "function" then
    local ok, s = pcall(f, v)
    if not ok or s then return nil end
  end
  return v
end

local function onoff(v) return v and "켬" or "끔" end

local function version()
  local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or rawget(_G, "GetAddOnMetadata")
  local ok, v = pcall(f, ADDON, "Version")
  v = ok and plain(v)
  return type(v) == "string" and v or "?"
end

-- /비서 상태 줄: 알림음·사망음 켬/끔
local function statusLines()
  local db = rawget(_G, "BuffAlertDB")
  local off = type(NS) == "table" and NS.IsCompanionOff and NS.IsCompanionOff()
  if type(db) ~= "table" then return { "버프 알림 " .. version() .. (off and " (꺼짐: 기능 쉬는 중)" or "") } end
  return { string.format("버프 알림 %s: 알림음 %s · 사망음 %s%s", version(), onoff(db.sound ~= false), onoff(db.deathSound ~= false),
    off and " (꺼짐: 기능 쉬는 중)" or "") }
end

-- (0.4.0) 비서 창(코어 0.2.0): [열기] = 설정 창(미니맵 단추 클릭과 같음)
local function openMain()
  if type(NS) == "table" and NS.KitToggle and NS.KitToggle() then return end -- (0.8.0) 카드 페이지
  local f = rawget(_G, "BuffAlertFrame")
  if type(f) == "table" and f.SetShown then f:SetShown(not f:IsShown()) end
end

-- (0.4.0) 옛 미니맵 단추: 코어가 "숨김"이면 숨기고, 아니면 이 애드온 설정(mmHide)대로 둡니다.
--   설정 값은 바꾸지 않습니다. 옛 코어(OldMinimapHidden 없음)면 아무것도 안 합니다.
local function applyMinimap(ac)
  local b = rawget(_G, "BuffAlertMinimapButton")
  if type(b) ~= "table" or not b.SetShown then return end
  local ok, hide = pcall(ac.OldMinimapHidden)
  if ok and hide == true then b:Hide() return end
  local db = rawget(_G, "BuffAlertDB")
  b:SetShown(not (type(db) == "table" and db.mmHide))
end

local function watchMinimap(ac)
  if type(ac.OldMinimapHidden) ~= "function" then return end
  pcall(applyMinimap, ac)
  if type(ac.Subscribe) == "function" then pcall(ac.Subscribe, "OLD_MINIMAP_CHANGED", function() applyMinimap(ac) end) end
  if C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(applyMinimap, ac) end) end
end

-- (0.5.0) 켬·끔 바꾸기
local function setOff(off)
  if type(NS) == "table" and NS.SetCompanionOff then pcall(NS.SetCompanionOff, off) end
end

local function connect()
  local ac = core()
  if not ac then return end
  pcall(ac.RegisterModule, ADDON, {
    title = "버프 알림",
    kind = "option",
    addon = ADDON,
    onEnable = function() setOff(false) end, -- (0.5.0)
    onDisable = function() setOff(true) end,
    open = openMain, -- (0.4.0) 코어 0.2.0 비서 창 [열기]. 옛 코어는 이 칸을 무시
    slash = "/버프, /ba",
  })
  -- 코어는 접속 때 꺼진 모듈의 onDisable을 부르지 않으므로 여기서 직접 확인
  if type(ac.IsEnabled) == "function" then
    local okE, on = pcall(ac.IsEnabled, ADDON)
    if okE and on == false then setOff(true) end
  end
  if type(ac.AddStatus) == "function" then pcall(ac.AddStatus, ADDON, statusLines, 82) end
  watchMinimap(ac)
  -- (0.6.0) 통합 메인 창 2단계(코어 0.4.1+): 설정 창을 메인 창 설정 › 알림 페이지 안에 띄움.
  --   /버프·미니맵 단추 등 여는 방법은 그대로이고, 창이 열리면 코어가 메인 창의 그 페이지로 옮겨 붙입니다.
  --   경고 아이콘(BuffAlertIcons)은 화면에 따로 그대로. 예전 창 스위치면 예전처럼 따로 뜸.
  -- (0.8.0) 코어 공통 페이지 틀(Kit, 코어 0.5.0+)이 있으면 예전 창을 붙이지 않고 카드 페이지(KitPage.lua)
  if type(NS) == "table" and NS.KitPage and NS.KitPage.KitOf(ac) then
    NS.KitPage.Register(ac)
  elseif type(ac.EmbedWindow) == "function" then
    pcall(ac.EmbedWindow, {
      cat = "settings", id = "alerts", title = "알림", order = 30, module = ADDON,
      frame = "BuffAlertFrame", top = 34, -- 제목 줄(설명 글 -40 위)만큼 올림
      -- (0.7.0) 배율로 줄인 340폭 창 대신 페이지 전체에 넓은 배치(왼쪽 목록, 오른쪽 소리·아이콘, BuffAlert.lua NS.SetWide)
      fit = false,
      onDock = function(_, on) if type(NS) == "table" and NS.SetWide then NS.SetWide(on) end end,
      open = function() local f = rawget(_G, "BuffAlertFrame") if type(f) == "table" then f:Show() end end,
    })
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  pcall(connect)
end)

-- 시험용
if type(NS) == "table" then NS.CompanionStatus = statusLines end
