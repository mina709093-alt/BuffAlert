-- (0.10.0~0.10.1) 스킬 사용 알림: 내가 스킬을 쓰면 아이콘·이름·쿨타임이 캐릭터 옆에 한 줄로 떠오릅니다.
--   새 줄은 맨 아래에서 떠오르고, 먼저 뜬 줄은 한 칸씩 위로 밀리며, 머무는 시간(기본 5초)이 지나면 1.2초에 걸쳐 서서히 흐려집니다.
--   같은 스킬을 다시 쓰면(아직 보이는 줄이 있으면) 새 줄 대신 그 줄을 ×N으로 세고 맨 아래(최신)로 내립니다.
--   연구·설계: research/skill_notification/ (시안 A, 2026-12-13 사용자 선택)
--   · 감지: UNIT_SPELLCAST_SUCCEEDED(player만, RegisterUnitEvent) = 시전 성공. 실패·취소는 뜨지 않습니다.
--     자동 공격(6603)·자동 사격(75)은 뺍니다(RotaKey와 같은 규칙). 값이 비밀값이면 조용히 건너뜁니다.
--     (0.10.0) 기본은 "내 스킬만": 주문책에 있는(또는 그것을 바꿔 쓰는) 주문만 보여 줍니다. 스킬에 딸려 몰래 시전되는
--     숨은 주문이 줄을 밀어내지 않게 합니다. 설정에서 "모두"로 바꿀 수 있습니다. /버프 스킬 기록 = 최근 시전 목록.
--   · (0.10.0) 시간: 애니메이션 지연에 맡기지 않고 줄마다 직접 잽니다(0.9.x는 새 줄이 1초도 안 돼 사라짐, 사용자 확인).
--     움직임은 OnUpdate 하나(보이는 줄이 있을 때만 돎). 줄은 처음 필요한 만큼만 만들고 다시 씁니다.
--   · (0.10.1) 움직임(사용자가 DaylightUI 아이템 획득 알림을 참고로 제시. 코드는 가져오지 않고 동작만 참고해 새로 씀):
--     왼쪽 36px에서 0.25초에 빠르게 들어와 부드럽게 멈춤(1-(1-p)^3), 들어올 때·×N이 늘 때 빛줄기가 한 번 지나감,
--     ×N 숫자는 22→14 글꼴로 0.2초에 돌아옴, 사라질 때는 1.2초 흐려지며 오른쪽으로 16px 흘러감. 배경은 조금 더 옅게.
--   · (0.10.2) 모양(사용자: 작게 해도 크고 따로 논다. B안 유지로 결정, 모서리는 둥글게 요청): 줄 26·아이콘 20, MaruBuri 이름 12·×N 11,
--     B안 카드처럼 짧은 둥근 상자(lineStrong 1px + bg2, 모서리 5, 게임 원형 텍스처), 청록 막대, 폭은 내용에 맞춤.
--     빛줄기는 줄 안으로 잘리는 흐린 흰빛(0.10.1은 흰 네모로 찍힘).
--   · (0.10.0) 쿨타임: 아이콘 위 쿨타임 프레임(돌아가는 그늘 + 남은 초). 12.x는 전투 중 쿨타임 값이 비밀값이라
--     C_Spell.GetSpellCooldownDuration → Cooldown:SetCooldownFromDurationObject로 값을 읽지 않고 넘깁니다(없으면 숨김).
--   · 저장: BuffAlertDB.skillFeed(없으면 기본값을 채움, 새 SavedVariables 없음). 처음에는 꺼져 있습니다.
--   · 보안 프레임이 아니라 전투 중에도 보이기·숨기기·옮기기가 됩니다. 마우스는 통과(옮기기 모드의 손잡이만 받음).
--   · (0.9.1) 자기 켬·끔(설정 › 알림 [스킬 알림], /버프 스킬)만 따릅니다. 비서에서 버프 알림 모듈을 꺼도 따로 움직입니다.
local ADDON, NS = ...
if type(NS) ~= "table" then return end

local SF = {}
NS.SkillFeed = SF

-- (0.10.4) 기본 위치·크기 = 사용자가 게임에서 맞춘 값(2026-12-13). 이미 저장된 값은 그대로 둠
-- (0.10.5) 처음부터 켜짐(사용자 결정 2026-12-13)
local DEF = { on = true, scale = 0.85, max = 6, hold = 5, combat = false, merge = true, x = 201, y = 63, known = true, cd = true }
-- (0.10.2) 사용자 화면에서 행동 단추(약 31px)만큼 커 보여 줄였음: 배율 1에서 줄 26, 아이콘 20
local ROW_H, ROW_GAP, ICON, ROW_W, PAD, RAD = 26, 4, 20, 160, 4, 5
local IN_T, OUT_T, FAST_T, POP_T = 0.25, 1.2, 0.7, 0.16
local SLIDE_X, SLIDE_Y, DRIFT_X = -24, -8, 12   -- 왼쪽에서 들어와 오른쪽으로 흘러가며 빠짐(0.10.1)
local SHINE_T, SHINE_W, SHINE_A = 0.5, 40, 0.22  -- 들어올 때·×N이 늘 때 줄을 가로지르는 은은한 빛(양쪽이 흐린 흰빛, 줄 안으로 잘림)
local CNT_T, CNT_BIG, CNT_SIZE = 0.2, 16, 11     -- ×N 숫자가 커졌다 돌아옴(글꼴 크기로, 크기 변환은 글자가 뭉개짐)
local LOG_MAX = 30
local SKIP = { [6603] = true, [75] = true }
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local FONT_R = "Interface\\AddOns\\BuffAlert\\fonts\\MaruBuri-Regular.ttf"
local FONT_B = "Interface\\AddOns\\BuffAlert\\fonts\\MaruBuri-Bold.ttf"
-- 코어가 없을 때 쓰는 B안 색(AzerothCompanion/Skin.lua S.T와 같은 값)
local FALLBACK = {
  bg2 = { 0.102, 0.114, 0.125 }, lineStrong = { 0.227, 0.247, 0.275 }, text = { 0.902, 0.910, 0.918 },
  text2 = { 0.655, 0.678, 0.706 }, accent = { 0.247, 0.647, 0.557 }, accentText = { 0.561, 0.827, 0.757 },
  accentTint = { 0.118, 0.227, 0.204 }, accentSel = { 0.141, 0.267, 0.239 }, bg0 = { 0.071, 0.078, 0.086 },
}

local d                 -- BuffAlertDB.skillFeed
local feed, mover, driver
local rows, live, free = {}, {}, {}   -- 만든 줄 전부 / 보이는 줄(1 = 맨 아래 최신) / 쉬는 줄
local cache = {}        -- 주문 번호 -> { 이름, 아이콘 }
local log = {}          -- 최근 시전 { t, id, name, shown, why }
local lastGUID
local moving = false

local function Print(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99버프 알림|r " .. msg) end
end

local function secret(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) ~= "function" then return false end
  local ok, s = pcall(f, v)
  return (not ok) or (s and true or false)
end

local function Tok()
  local ac = rawget(_G, "AzerothCompanion")
  if type(ac) == "table" and type(ac.Get) == "function" then
    local ok, s = pcall(ac.Get, "Skin")
    if ok and type(s) == "table" and type(s.T) == "table" and s.T.bg2 then return s.T end
  end
  return FALLBACK
end

local function Paint(tex, c, a)
  if tex.SetColorTexture then tex:SetColorTexture(c[1], c[2], c[3], a or 1)
  else tex:SetTexture(c[1], c[2], c[3], a or 1) end
end

local function SetF(fs, size, bold)
  local ok = pcall(fs.SetFont, fs, bold and FONT_B or FONT_R, size, "")
  if not ok then pcall(fs.SetFont, fs, rawget(_G, "STANDARD_TEXT_FONT") or "Fonts\\FRIZQT__.TTF", size, "") end
  pcall(fs.SetShadowOffset, fs, 1, -1)
  pcall(fs.SetShadowColor, fs, 0, 0, 0, 0.9)
end

-- (0.10.2) 둥근 모서리 상자: 새 그림 없이 게임에 있는 원형 알파 텍스처(둥근 초상화용)의 4분의 1을 모서리에 쓰고
--   가운데는 단색 세 조각. inset = 바깥에서 들어간 픽셀(테두리 위 안쪽 바탕용). 원형 텍스처를 못 읽으면 네모로 채움
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function RoundRect(parent, sub, inset, rad, c, a)
  local parts = {}
  local function tex()
    local t = parent:CreateTexture(nil, "BACKGROUND", nil, sub)
    parts[#parts + 1] = t
    return t
  end
  local function solid(t)
    Paint(t, c, a)
  end
  local okCircle = true
  local corners = {
    { "TOPLEFT", inset, -inset, 0, 0.5, 0, 0.5 },
    { "TOPRIGHT", -inset, -inset, 0.5, 1, 0, 0.5 },
    { "BOTTOMLEFT", inset, inset, 0, 0.5, 0.5, 1 },
    { "BOTTOMRIGHT", -inset, inset, 0.5, 1, 0.5, 1 },
  }
  for _, k in ipairs(corners) do
    local t = tex()
    t:SetSize(rad, rad)
    t:SetPoint(k[1], parent, k[1], k[2], k[3])
    local ok = pcall(t.SetTexture, t, CIRCLE)
    if ok then
      pcall(t.SetTexCoord, t, k[4], k[5], k[6], k[7])
      pcall(t.SetVertexColor, t, c[1], c[2], c[3], a)
    else
      okCircle = false
      solid(t)
    end
  end
  -- 위·아래 띠(모서리 사이)와 가운데
  local top = tex()
  top:SetPoint("TOPLEFT", parent, "TOPLEFT", inset + rad, -inset)
  top:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -inset - rad, -inset - rad)
  solid(top)
  local bot = tex()
  bot:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", inset + rad, inset + rad)
  bot:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset - rad, inset)
  solid(bot)
  local mid = tex()
  mid:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset - rad)
  mid:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset + rad)
  solid(mid)
  return parts, okCircle
end

local function InCombat()
  local f = rawget(_G, "UnitAffectingCombat")
  if type(f) == "function" then
    local ok, v = pcall(f, "player")
    if ok and not secret(v) and v then return true end
  end
  return InCombatLockdown and InCombatLockdown() and true or false
end

-- 내 스킬인가: 주문책에 있거나 그것을 바꿔 쓰는 주문. 물어볼 함수가 하나도 없으면 nil(= 거르지 않음)
local function Known(sid)
  local asked = false
  local function try(f, ...)
    if type(f) ~= "function" then return false end
    local ok, v = pcall(f, ...)
    if not ok then return false end
    asked = true
    return v == true and not secret(v)
  end
  local sb = rawget(_G, "C_SpellBook")
  if type(sb) == "table" then
    if try(sb.IsSpellKnownOrInSpellBook, sid) then return true end
    if try(sb.IsSpellInSpellBook, sid, nil, true) then return true end
    if try(sb.IsSpellKnown, sid) then return true end
  end
  if try(rawget(_G, "IsSpellKnownOrOverridesKnown"), sid) then return true end
  if try(rawget(_G, "IsPlayerSpell"), sid) then return true end
  if try(rawget(_G, "IsSpellKnown"), sid) then return true end
  if not asked then return nil end
  return false
end

-- 저장: 없으면 기본값 채우기(기존 키는 그대로)
local function DB()
  local root = rawget(_G, "BuffAlertDB")
  if type(root) ~= "table" then
    BuffAlertDB = {}
    root = BuffAlertDB
  end
  if type(root.skillFeed) ~= "table" then root.skillFeed = {} end
  local t = root.skillFeed
  -- (0.10.5) 한 번만: 0.10.4까지는 기본값 "끔"이 저장돼 있어 새 기본(켬)으로 바꿈.
  --   onUser = 사용자가 켬·끔을 직접 골랐는지(SF.Set). 값이 있으면 on은 건드리지 않음.
  if t.onUser == nil then t.on, t.onUser = true, false end
  for k, v in pairs(DEF) do if t[k] == nil then t[k] = v end end
  return t
end

-- 위치 ------------------------------------------------------------------------------
-- 저장 값 x, y = 화면 가운데에서 떨어진 거리(UIParent 단위). 해상도·UI 배율이 바뀌어도 비슷한 자리에 남습니다.

local function PlaceFeed()
  if not feed or not d then return end
  pcall(feed.SetScale, feed, tonumber(d.scale) or DEF.scale)
  local ue = UIParent:GetEffectiveScale() or 1
  local fe = feed:GetEffectiveScale() or 1
  if fe <= 0 then fe = 1 end
  feed:ClearAllPoints()
  feed:SetPoint("CENTER", UIParent, "CENTER", (tonumber(d.x) or DEF.x) * ue / fe, (tonumber(d.y) or DEF.y) * ue / fe)
end

local function SaveFeed()
  if not feed or not d then return end
  local cx, cy = feed:GetCenter()
  local ux, uy = UIParent:GetCenter()
  if not (cx and cy and ux and uy) then return end
  local ue = UIParent:GetEffectiveScale() or 1
  local fe = feed:GetEffectiveScale() or 1
  if ue <= 0 then ue = 1 end
  d.x = math.floor((cx * fe - ux * ue) / ue + 0.5)
  d.y = math.floor((cy * fe - uy * ue) / ue + 0.5)
  PlaceFeed()
end

-- 줄 ---------------------------------------------------------------------------------

-- 처음 빠르고 끝이 느린 곡선(들어오기·튀기)
local function EaseOut(x)
  if x <= 0 then return 0 elseif x >= 1 then return 1 end
  local q = 1 - x
  return 1 - q * q * q
end

local function Smooth(x)
  if x <= 0 then return 0 elseif x >= 1 then return 1 end
  return x * x * (3 - 2 * x)
end

local Tick

local function Wake()
  if driver and not driver:GetScript("OnUpdate") then driver:SetScript("OnUpdate", Tick) end
end

local function Restack()
  for i = 1, #live do live[i].ty = (i - 1) * (ROW_H + ROW_GAP) end
  Wake()
end

local function Release(r)
  for i = #live, 1, -1 do
    if live[i] == r then table.remove(live, i) break end
  end
  if r.cd then pcall(r.cd.Clear, r.cd) pcall(r.cd.Hide, r.cd) end
  r:Hide()
  r.key, r.leaving = nil, nil
  free[#free + 1] = r
  Restack()
end

local function Fit(r)
  local w = 2 + PAD + ICON + 6 + math.ceil(r.name:GetStringWidth() or 60) + PAD + 2
  if r.n and r.n > 1 then
    r.cnt:SetFormattedText("×%d", r.n)
    r.cnt:Show()
    w = w + math.ceil(r.cnt:GetStringWidth() or 14) + 4
  else
    r.cnt:Hide()
  end
  r:SetWidth(math.max(60, w))
end

-- 사라지기 시작(때 = 걸리는 초). 이미 사라지는 중이면 더 빠른 쪽만 받음
local function Leave(r, dur, now)
  now = now or GetTime()
  if r.leaving then
    local left = r.leaveDur - (now - r.leaveAt)
    if dur >= left then return end
    -- 지금 투명도에서 이어서 더 빨리
    local p = 1 - Smooth((now - r.leaveAt) / r.leaveDur)
    r.leaveAt, r.leaveDur, r.leaveFrom = now, dur, p * (r.leaveFrom or 1)
    return
  end
  r.leaving, r.leaveAt, r.leaveDur, r.leaveFrom = true, now, dur, 1
  Wake()
end

Tick = function(_, el)
  local now = GetTime()
  local k = math.min(1, (tonumber(el) or 0) * 12)
  local hold = tonumber(d and d.hold) or DEF.hold
  for i = #live, 1, -1 do
    local r = live[i]
    if not r.leaving and now - r.t >= hold then Leave(r, OUT_T, now) end
    -- 쌓기(세로)와 들어오기(가로)
    local gap = r.ty - r.cy
    if gap > 0.5 or gap < -0.5 then r.cy = r.cy + gap * k else r.cy = r.ty end
    local born = EaseOut((now - r.born) / IN_T)
    local x = SLIDE_X * (1 - born)
    if r.leaving then x = x + DRIFT_X * Smooth((now - r.leaveAt) / r.leaveDur) end
    r:SetPoint("BOTTOMLEFT", feed, "BOTTOMLEFT", x, r.cy)
    -- 아이콘 톡
    local pop = (now - (r.popAt or -9)) / POP_T
    local sz = pop < 1 and ICON * (1 + 0.22 * (1 - Smooth(pop))) or ICON
    r.icon:SetSize(sz, sz)
    -- 빛줄기
    local sp = (now - (r.shineAt or -9)) / SHINE_T
    if sp < 1 and r.shine then
      local w = r:GetWidth() or ROW_W
      r.shine:ClearAllPoints()
      r.shine:SetPoint("LEFT", r, "LEFT", -SHINE_W + (w + SHINE_W) * EaseOut(sp), 0)
      r.shine:SetAlpha(SHINE_A * math.sin(math.pi * sp))
      r.shine:Show()
    elseif r.shine and r.shine:IsShown() then
      r.shine:Hide()
    end
    -- ×N 숫자 톡(크기가 바뀌는 동안만 글꼴을 다시 고름)
    local cp = (now - (r.cntAt or -9)) / CNT_T
    if cp < 1 then
      SetF(r.cnt, math.floor(CNT_BIG - (CNT_BIG - CNT_SIZE) * EaseOut(cp) + 0.5), true)
      r.cntBig = true
    elseif r.cntBig then
      SetF(r.cnt, CNT_SIZE, true)
      r.cntBig = nil
    end
    -- 투명도: 들어오기 × 사라지기 × 순서(최신이 가장 진함)
    local a = born
    if r.leaving then
      local p = (now - r.leaveAt) / r.leaveDur
      if p >= 1 then
        Release(r)
        a = nil
      else
        a = a * (r.leaveFrom or 1) * (1 - Smooth(p))
      end
    end
    if a then
      local dim = i == 1 and 1 or math.max(0.72, 1 - 0.07 * (i - 1))
      r.dim = (r.dim or 1) + (dim - (r.dim or 1)) * k
      r:SetAlpha(a * r.dim)
    end
  end
  if #live == 0 then driver:SetScript("OnUpdate", nil) end
end

local function NewRow()
  -- (0.10.2) B안 카드처럼 짧은 둥근 상자(lineStrong 1px 테두리 + bg2 바탕, 모서리 5), 왼쪽 청록 점 막대. 폭은 내용에 맞춤
  local T = Tok()
  local r = CreateFrame("Frame", nil, feed)
  r:SetSize(ROW_W, ROW_H)
  r:SetPoint("BOTTOMLEFT", feed, "BOTTOMLEFT", 0, 0)
  r.edge = RoundRect(r, 0, 0, RAD, T.lineStrong, 0.9)
  r.bg = RoundRect(r, 1, 1, RAD - 1, T.bg2, 0.92)
  r.bar = r:CreateTexture(nil, "BORDER")
  r.bar:SetPoint("LEFT", r, "LEFT", 3, 0)
  r.bar:SetSize(2, ROW_H - 10)
  Paint(r.bar, T.accent, 1)
  -- 아이콘 + 1px 검은 테두리
  r.iconBox = CreateFrame("Frame", nil, r)
  r.iconBox:SetSize(ICON, ICON)
  r.iconBox:SetPoint("LEFT", r, "LEFT", 3 + PAD, 0)
  r.iconEdge = r.iconBox:CreateTexture(nil, "BORDER")
  r.iconEdge:SetPoint("TOPLEFT", r.iconBox, "TOPLEFT", -1, 1)
  r.iconEdge:SetPoint("BOTTOMRIGHT", r.iconBox, "BOTTOMRIGHT", 1, -1)
  Paint(r.iconEdge, { 0, 0, 0 }, 1)
  r.icon = r.iconBox:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(ICON, ICON)
  r.icon:SetPoint("CENTER", r.iconBox, "CENTER", 0, 0)
  pcall(r.icon.SetTexCoord, r.icon, 0.08, 0.92, 0.08, 0.92)
  -- 쿨타임(돌아가는 그늘 + 남은 초)
  local ok, cd = pcall(CreateFrame, "Cooldown", nil, r.iconBox, "CooldownFrameTemplate")
  if ok and cd then
    cd:SetAllPoints(r.iconBox)
    pcall(cd.SetDrawEdge, cd, false)
    pcall(cd.SetDrawBling, cd, false)
    pcall(cd.SetSwipeColor, cd, 0, 0, 0, 0.65)
    pcall(cd.SetHideCountdownNumbers, cd, false)
    pcall(cd.SetReverse, cd, false)
    local okf, fs = pcall(cd.GetCountdownFontString, cd)
    if okf and fs then pcall(fs.SetFont, fs, FONT_B, 10, "OUTLINE") end
    cd:Hide()
    r.cd = cd
  end
  r.name = r:CreateFontString(nil, "OVERLAY")
  SetF(r.name, 12, true)
  r.name:SetTextColor(T.text[1], T.text[2], T.text[3])
  r.name:SetPoint("LEFT", r.iconBox, "RIGHT", 6, 0)
  pcall(r.name.SetWordWrap, r.name, false)
  -- 빛줄기: 줄 안으로 잘리는 틀 안에서, 양쪽이 흐린 흰빛 두 조각. 투명도는 틀(프레임)에 걸어 확실히 먹게 함
  r.clip = CreateFrame("Frame", nil, r)
  r.clip:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
  r.clip:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 1)
  pcall(r.clip.SetClipsChildren, r.clip, true)
  r.shine = CreateFrame("Frame", nil, r.clip)
  r.shine:SetSize(SHINE_W, ROW_H)
  local mk = rawget(_G, "CreateColor")
  for i = 1, 2 do
    local t = r.shine:CreateTexture(nil, "ARTWORK")
    t:SetSize(SHINE_W / 2, ROW_H)
    t:SetPoint(i == 1 and "LEFT" or "RIGHT", r.shine, i == 1 and "LEFT" or "RIGHT", 0, 0)
    Paint(t, { 1, 1, 1 }, 1)
    local okg = type(mk) == "function" and pcall(t.SetGradient, t, "HORIZONTAL",
      mk(1, 1, 1, i == 1 and 0 or 1), mk(1, 1, 1, i == 1 and 1 or 0))
    if not okg then Paint(t, { 1, 1, 1 }, 0.5) end
  end
  r.shine:Hide()
  r.cnt = r:CreateFontString(nil, "OVERLAY")
  SetF(r.cnt, CNT_SIZE, true)
  r.cnt:SetTextColor(T.accentText[1], T.accentText[2], T.accentText[3])
  r.cnt:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
  r:Hide()
  rows[#rows + 1] = r
  return r
end

-- 쿨타임 걸기: 시전 성공 순간에는 값이 아직 안 바뀌어서 조금 뒤에. 값은 읽지 않고 프레임에 넘김(비밀값 안전)
local function ShowCD(r, sid)
  if not (r.cd and d and d.cd) then return end
  local stamp = r.stamp
  local function go()
    if r.stamp ~= stamp or not r.key then return end
    local cs = rawget(_G, "C_Spell")
    if type(cs) ~= "table" then return end
    if type(cs.GetSpellCooldownDuration) == "function" and r.cd.SetCooldownFromDurationObject then
      local ok, dur = pcall(cs.GetSpellCooldownDuration, sid, true)
      if ok and dur ~= nil and pcall(r.cd.SetCooldownFromDurationObject, r.cd, dur, true) then
        r.cd:Show()
        return
      end
    end
    -- 옛 방식: 비밀값이 아닐 때만, 전역 쿨타임(1.5초 이하)은 빼고
    if type(cs.GetSpellCooldown) == "function" then
      local ok, info = pcall(cs.GetSpellCooldown, sid)
      if ok and type(info) == "table" then
        local s, du = info.startTime, info.duration
        if not secret(s) and not secret(du) and type(du) == "number" and du > 1.5 and type(s) == "number" then
          pcall(r.cd.SetCooldown, r.cd, s, du)
          r.cd:Show()
        end
      end
    end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.1, go) else go() end
end

local function BuildFeed()
  if feed then return end
  feed = CreateFrame("Frame", nil, UIParent)
  feed:SetSize(ROW_W, ROW_H)
  feed:SetFrameStrata("MEDIUM")
  feed:SetMovable(true)
  feed:SetClampedToScreen(true)
  feed:EnableMouse(false)
  driver = CreateFrame("Frame")
  -- 옮기기 손잡이(옮기기 모드에서만 보임)
  local T = Tok()
  mover = CreateFrame("Frame", nil, feed)
  mover:SetSize(ROW_W, 24)
  mover:SetPoint("TOPLEFT", feed, "BOTTOMLEFT", 0, -6)
  mover.bg = mover:CreateTexture(nil, "BACKGROUND")
  mover.bg:SetAllPoints(mover)
  Paint(mover.bg, T.accentSel, 0.95)
  mover.t = mover:CreateFontString(nil, "OVERLAY")
  SetF(mover.t, 11, true)
  mover.t:SetTextColor(T.text[1], T.text[2], T.text[3])
  mover.t:SetPoint("CENTER", mover, "CENTER", 0, 0)
  mover.t:SetText("끌어서 이동 · 스킬 알림")
  mover:EnableMouse(true)
  mover:RegisterForDrag("LeftButton")
  mover:SetScript("OnDragStart", function() feed:StartMoving() end)
  mover:SetScript("OnDragStop", function() feed:StopMovingOrSizing() SaveFeed() end)
  mover:Hide()
  PlaceFeed()
end

-- 최대 개수를 넘은 오래된 줄은 부드럽게 빠짐(이미 사라지는 줄은 세지 않음)
local function Trim()
  local max, kept = tonumber(d and d.max) or DEF.max, 0
  for i = 1, #live do
    local x = live[i]
    if not x.leaving then
      kept = kept + 1
      if kept > max then Leave(x, FAST_T) end
    end
  end
end

-- 줄 하나 보이기. key = 같은 스킬 판정용(주문 번호), sid = 쿨타임용(시험이면 nil)
local function Push(key, name, icon, sid)
  if not d then return end
  BuildFeed()
  local now = GetTime()
  if d.merge then
    for i = 1, #live do
      local x = live[i]
      if x.key == key and not x.leaving then
        x.n, x.t, x.popAt, x.shineAt, x.cntAt = x.n + 1, now, now, now, now
        x.stamp = (x.stamp or 0) + 1
        Fit(x)
        if i ~= 1 then
          table.remove(live, i)
          table.insert(live, 1, x)
        end
        if sid then ShowCD(x, sid) end
        Restack()
        return x
      end
    end
  end
  local r = table.remove(free) or NewRow()
  r.key, r.n, r.t, r.born, r.popAt, r.shineAt, r.cntAt, r.leaving, r.dim = key, 1, now, now, now, now + 0.05, nil, nil, 1
  r.stamp = (r.stamp or 0) + 1
  r.icon:SetTexture(icon or QUESTION)
  r.name:SetText(name or "")
  if r.cd then pcall(r.cd.Clear, r.cd) r.cd:Hide() end
  Fit(r)
  r.cy = SLIDE_Y
  r:SetPoint("BOTTOMLEFT", feed, "BOTTOMLEFT", SLIDE_X, r.cy)
  r:SetAlpha(0)
  r:Show()
  table.insert(live, 1, r)
  if sid then ShowCD(r, sid) end
  Trim()
  Restack()
  return r
end

local function Info(sid)
  local c = cache[sid]
  if c then return c end
  local name, icon
  pcall(function()
    name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid)) or (GetSpellInfo and GetSpellInfo(sid))
    icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid)) or nil
  end)
  if name == nil or secret(name) or type(name) ~= "string" or name == "" then return nil end
  if icon ~= nil and secret(icon) then icon = nil end
  c = { name, icon }
  cache[sid] = c
  return c
end

local function Log(sid, name, shown, why)
  table.insert(log, 1, { t = GetTime(), id = sid, name = name, shown = shown, why = why })
  if #log > LOG_MAX then log[#log] = nil end
end

local function OnCast(unit, guid, sid)
  if not d or not d.on then return end
  if unit ~= nil and (secret(unit) or unit ~= "player") then return end
  if sid == nil or secret(sid) or type(sid) ~= "number" or SKIP[sid] then return end
  if guid ~= nil and not secret(guid) then
    if guid == lastGUID then return end
    lastGUID = guid
  end
  local c = Info(sid)
  if not c then Log(sid, nil, false, "이름 없음") return end
  if d.combat and not InCombat() then Log(sid, c[1], false, "전투 밖") return end
  if d.known and Known(sid) == false then Log(sid, c[1], false, "내 스킬 아님") return end
  Log(sid, c[1], true)
  Push(sid, c[1], c[2], sid)
end

local function ClearAll()
  for i = #live, 1, -1 do Release(live[i]) end
end

local ev = CreateFrame("Frame")

-- 켜짐에 따라 시전 이벤트를 받거나 끊음(꺼져 있으면 비용 0)
local function Apply()
  if not d then return end
  if d.on then
    pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
  else
    pcall(ev.UnregisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
    ClearAll()
  end
  if feed then PlaceFeed() end
end

ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    pcall(OnCast, a1, a2, a3)
  elseif event == "PLAYER_LOGIN" then
    d = DB()
    Apply()
  elseif event == "PLAYER_ENTERING_WORLD" then
    lastGUID = nil
    pcall(ClearAll)
    if feed then pcall(PlaceFeed) end
  end
end)

-- 설정·명령 ----------------------------------------------------------------------------

function SF.DB() return d end
function SF.IsOn() return d and d.on and true or false end

function SF.Set(key, v)
  if not d then return end
  d[key] = v
  if key == "on" then d.onUser = true end
  if key == "on" or key == "scale" then Apply() end
  if key == "max" then Trim() end
  if key == "cd" and not v then
    for i = 1, #live do if live[i].cd then pcall(live[i].cd.Clear, live[i].cd) live[i].cd:Hide() end end
  end
end

-- 시험 알림: 꺼져 있어도 보여 줌(설정을 바꾸며 바로 확인)
function SF.Test()
  if not d then return end
  local list = {
    { "시험: 복수", "Interface\\Icons\\Ability_Warrior_Revenge" },
    { "시험: 방패 막기", "Interface\\Icons\\Ability_Defend" },
    { "시험: 영웅의 일격", "Interface\\Icons\\Ability_Rogue_Ambush" },
  }
  for i, e in ipairs(list) do
    local function go()
      local r = Push("test" .. i, e[1], e[2])
      -- 시험 쿨타임(가짜 6·9·12초)
      if r and r.cd and d.cd then
        if pcall(r.cd.SetCooldown, r.cd, GetTime(), 3 + i * 3) then r.cd:Show() end
      end
    end
    if i == 1 or not (C_Timer and C_Timer.After) then go() else C_Timer.After((i - 1) * 0.4, go) end
  end
end

function SF.SetMove(on)
  moving = on and true or false
  BuildFeed()
  mover:SetShown(moving)
  if moving and #live == 0 then SF.Test() end
  -- (0.10.3) 이동이 끝나면 화면 위 [위치 고정] 단추도 숨김(KitPage.lua)
  if not moving and NS.KitPage and NS.KitPage.EndMove then NS.KitPage.EndMove("skill") end
end
function SF.IsMoving() return moving end

function SF.ResetPos()
  if not d then return end
  d.x, d.y = DEF.x, DEF.y
  BuildFeed()
  PlaceFeed()
end

-- 최근 시전 기록(왜 안 떴는지 확인용): /버프 스킬 기록
function SF.Log() return log end
function SF.PrintLog()
  if #log == 0 then Print("스킬 알림 기록이 비어 있습니다. 스킬 알림을 켜고 스킬을 써 보세요.") return end
  Print("최근 시전 (새 것부터, 최대 15개)")
  local now = GetTime()
  for i = 1, math.min(15, #log) do
    local e = log[i]
    Print(string.format("%.1f초 전  %s (%d)  %s", now - e.t, e.name or "?", e.id or 0, e.shown and "보임" or ("안 보임: " .. (e.why or ""))))
  end
end

-- /버프 스킬 [켜기|끄기|이동|시험|처음|기록]
function SF.Slash(rest)
  if not d then return end
  rest = rest or ""
  if rest == "이동" or rest == "move" then
    SF.SetMove(not moving)
    Print(moving and "스킬 알림 자리를 끌어서 옮기세요. 다 옮기면 /버프 스킬 이동 을 한 번 더 입력합니다." or "스킬 알림 자리를 고정했습니다.")
  elseif rest == "시험" or rest == "test" then
    SF.Test()
  elseif rest == "기록" or rest == "log" then
    SF.PrintLog()
  elseif rest == "처음" or rest == "reset" then
    SF.ResetPos()
    Print("스킬 알림을 처음 자리로 옮겼습니다.")
  else
    local on
    if rest == "켜기" or rest == "on" then on = true
    elseif rest == "끄기" or rest == "off" then on = false
    else on = not d.on end
    SF.Set("on", on)
    Print(on and "스킬 알림을 켰습니다. 스킬을 쓰면 캐릭터 옆에 아이콘과 이름이 뜹니다. (옮기기: /버프 스킬 이동)" or "스킬 알림을 껐습니다.")
  end
end

-- 설정 › 알림 페이지(KitPage.lua)에 넣을 "스킬 알림" 설정 줄. redraw = 바꾼 뒤 페이지 다시 그리기
function SF.SettingDefs(redraw)
  local function pick(key, label, desc, choices)
    return { key = "sf_" .. key, label = label, desc = desc, choices = choices,
      get = function() return d and d[key] end,
      set = function(v) SF.Set(key, v) if redraw then redraw() end end }
  end
  -- 줄 수를 줄이려고 시험·처음 자리는 같은 줄의 셋째 단추로(값이 함수면 누를 때 실행만 하고 고른 표시는 안 함)
  local function act(key, label, desc, choices, get, set)
    return { key = "sf_" .. key, label = label, desc = desc, choices = choices, get = get,
      set = function(v)
        if type(v) == "function" then v() else set(v) end
        if redraw then redraw() end
      end }
  end
  return {
    act("on", "스킬 알림", "스킬을 쓰면 아이콘·이름·쿨타임이 뜹니다.",
      { { "켜짐", true }, { "꺼짐", false }, { "시험", function() SF.Test() end, w = 56 } },
      function() return d and d.on end, function(v) SF.Set("on", v) end),
    act("move", "알림 위치", "[이동] 뒤 끌어 옮기고 [위치 고정]",
      { { "이동", true }, { "고정", false }, { "처음", function() SF.ResetPos() end, w = 56 } },
      function() return moving end, function(v)
        SF.SetMove(v)
        -- (0.10.3) 메인 창을 숨기고 [위치 고정] 단추를 띄움
        if v and NS.KitPage and NS.KitPage.BeginMove then NS.KitPage.BeginMove("skill", function() SF.SetMove(false) end) end
      end),
    pick("scale", "크기", "아이콘·글자 크기", { { "작게", 0.85 }, { "보통", 1 }, { "크게", 1.2 } }),
    pick("hold", "머무는 시간", "이만큼 있다가 서서히 흐려집니다.", { { "3초", 3 }, { "5초", 5 }, { "8초", 8 } }),
    pick("max", "최대 줄 수", "넘치면 오래된 줄부터 흐려집니다.", { { "4", 4 }, { "6", 6 }, { "8", 8 } }),
    pick("cd", "쿨타임", "아이콘 위에 남은 쿨타임", { { "보임", true }, { "숨김", false } }),
    pick("known", "보일 주문", "숨은 주문(마을 효과 등) 빼기", { { "내 스킬", true }, { "모두", false } }),
    pick("combat", "보일 때", "전투 중에만 보이게 할 수 있습니다.", { { "늘", false }, { "전투 중", true } }),
    pick("merge", "같은 스킬", "다시 쓰면 한 줄에 ×횟수", { { "합치기", true }, { "새 줄", false } }),
  }
end
