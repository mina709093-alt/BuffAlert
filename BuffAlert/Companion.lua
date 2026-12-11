-- (0.3.0) 아제로스 비서 코어(AzerothCompanion)에 "연결"만 합니다.
--   · 코어가 없으면 아무것도 하지 않습니다. 이 애드온은 지금처럼 혼자 동작합니다.
--   · 코어가 있으면: 모듈 "BuffAlert"(옵션, 끌 수 없음 toggle = false), /비서 상태 줄 한 줄
--   · 끄기는 아직 지원하지 않습니다(기존 애드온 끄기는 나중에 한꺼번에, 2026-12-05 사용자 결정). 코어 설정 창에 [항상]으로 보입니다.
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
  if type(db) ~= "table" then return { "버프 알림 " .. version() } end
  return { string.format("버프 알림 %s: 알림음 %s · 사망음 %s", version(), onoff(db.sound ~= false), onoff(db.deathSound ~= false)) }
end

-- (0.4.0) 비서 창(코어 0.2.0): [열기] = 설정 창(미니맵 단추 클릭과 같음)
local function openMain()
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

local function connect()
  local ac = core()
  if not ac then return end
  pcall(ac.RegisterModule, ADDON, {
    title = "버프 알림",
    kind = "option",
    addon = ADDON,
    toggle = false, -- 끄기 미지원: 설정 창에 [항상] (코어 0.1.4)
    open = openMain, -- (0.4.0) 코어 0.2.0 비서 창 [열기]. 옛 코어는 이 칸을 무시
    slash = "/버프, /ba",
  })
  if type(ac.AddStatus) == "function" then pcall(ac.AddStatus, ADDON, statusLines, 82) end
  watchMinimap(ac)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  pcall(connect)
end)

-- 시험용
if type(NS) == "table" then NS.CompanionStatus = statusLines end
