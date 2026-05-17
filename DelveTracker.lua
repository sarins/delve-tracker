-- ============================================================================
-- 1. 数据库与数据逻辑初始化
-- ============================================================================
DelveTrackerDB = DelveTrackerDB or {}

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("WEEKLY_REWARDS_UPDATE")

-- 安全获取当前角色唯一识别名
local function GetPlayerKey()
  local name = UnitName("player") or "Unknown"
  local realm = GetRealmName() or ""
  return name .. "-" .. realm
end

-- 安全获取职业代号 (大写)
local function GetPlayerClassInfo()
  local _, classFile = UnitClass("player")
  return classFile or "WARRIOR"
end

-- 核心：安全更新当前角色的低保数据
local function UpdateDelveData()
  local playerKey = GetPlayerKey()
  local classFile = GetPlayerClassInfo()

  -- 初始化当前角色的数据结构
  DelveTrackerDB[playerKey] = {
    name = UnitName("player") or "Unknown",
    realm = GetRealmName() or "",
    class = classFile,
    lastUpdate = time(),
    slots = {}
  }

  -- 12.0 对应的地下堡与世界活动低保类型为 6
  if C_WeeklyRewards and C_WeeklyRewards.GetActivities then
    local delveType = 6
    local ok, activities = pcall(C_WeeklyRewards.GetActivities, delveType)

    if ok and activities then
      for _, activityInfo in ipairs(activities) do
        if activityInfo and activityInfo.index then
          table.insert(DelveTrackerDB[playerKey].slots, {
            index = activityInfo.index,
            progress = activityInfo.progress or 0,
            threshold = activityInfo.threshold or 0,
            level = activityInfo.level or 0,
          })
        end
      end
    end
  end
end

-- ============================================================================
-- 2. 现代化扁平主 UI 界面创建
-- ============================================================================
local mainFrame = CreateFrame("Frame", "DelveTrackerFrame", UIParent)
mainFrame:SetSize(400, 320)
mainFrame:SetPoint("CENTER", 0, 0)
mainFrame:SetFrameStrata("HIGH")
mainFrame:SetMovable(true)
mainFrame:EnableMouse(true)
mainFrame:RegisterForDrag("LeftButton")
-- 修正拖拽 API 拼写错误：StopMovingOrSaves -> StopMovingOrSizing
mainFrame:SetScript("OnDragStart", function(self) self:StartMoving() end)
mainFrame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
mainFrame:Hide()

-- 让主窗口可以通过 ESC 键关闭
tinsert(UISpecialFrames, "DelveTrackerFrame")

-- 100% 安全的无 XML 扁平深色背景
local bg = mainFrame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0.08, 0.08, 0.08, 0.95)

-- 标题
local title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 15, -15)
title:SetText("战团地下堡周进度")

-- 关闭按钮
local closeBtn = CreateFrame("Button", nil, mainFrame, "UIPanelCloseButton")
closeBtn:SetPoint("TOPRIGHT", -5, -5)
closeBtn:SetScript("OnClick", function() mainFrame:Hide() end)

-- ============================================================================
-- 3. 自适应滚动区域 (ScrollFrame)
-- ============================================================================
local scrollFrame = CreateFrame("ScrollFrame", "DelveTrackerScrollFrame", mainFrame, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", 15, -45)
scrollFrame:SetPoint("BOTTOMRIGHT", -30, 15)

local scrollChild = CreateFrame("Frame", "DelveTrackerScrollChild", scrollFrame)
scrollChild:SetSize(340, 1)
scrollFrame:SetScrollChild(scrollChild)

local rows = {}

-- 刷新并渲染 UI 列表
local function RefreshUI()
  -- 隐藏所有现有行以便重新计算
  for _, row in ipairs(rows) do
    row:Hide()
  end

  local yOffset = 0
  local index = 1

  -- 将战团下的角色按名称排序
  local sortedKeys = {}
  for k in pairs(DelveTrackerDB) do
    if k ~= "buttonPos" and type(DelveTrackerDB[k]) == "table" then
      table.insert(sortedKeys, k)
    end
  end
  table.sort(sortedKeys)

  -- 渲染角色行
  for _, key in ipairs(sortedKeys) do
    local data = DelveTrackerDB[key]
    if data and data.name then
      local row = rows[index]
      if not row then
        row = CreateFrame("Frame", nil, scrollChild)
        row:SetSize(340, 42)

        -- 行背景
        local rowBg = row:CreateTexture(nil, "BACKGROUND")
        rowBg:SetAllPoints()
        row.bg = rowBg

        -- 角色名称标签
        local nameLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        nameLabel:SetPoint("LEFT", 10, 0)
        row.nameLabel = nameLabel

        -- 创建 3 个表示低保格子的色块
        row.slots = {}
        for i = 1, 3 do
          local slotFrame = CreateFrame("Frame", nil, row)
          slotFrame:SetSize(60, 24)
          slotFrame:SetPoint("RIGHT", -10 - (3 - i) * 65, 0)

          local sBg = slotFrame:CreateTexture(nil, "BACKGROUND")
          sBg:SetAllPoints()
          slotFrame.bg = sBg

          local sText = slotFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
          sText:SetPoint("CENTER", 0, 0)
          slotFrame.text = sText

          table.insert(row.slots, slotFrame)
        end

        table.insert(rows, row)
      end

      row:SetPoint("TOPLEFT", 0, -yOffset)
      row:Show()

      -- 交替行背景颜色
      if index % 2 == 0 then
        row.bg:SetColorTexture(0.15, 0.15, 0.15, 0.4)
      else
        row.bg:SetColorTexture(0.2, 0.2, 0.2, 0.2)
      end

      -- 处理职业彩色名字
      local nameColorStr = "ffffffff"
      if data.class then
        local colorObj = RAID_CLASS_COLORS[data.class]
        if colorObj and colorObj.colorStr then
          nameColorStr = colorObj.colorStr
        end
      end

      -- 支持跨服名字标示
      local displayName = data.name
      local curRealm = GetRealmName() or ""
      if data.realm and data.realm ~= "" and data.realm ~= curRealm then
        displayName = displayName .. "*"
      end
      row.nameLabel:SetText(string.format("|c%s%s|r", nameColorStr, displayName))

      -- 按照槽位 index 排序并装填宝箱状态
      local sortedSlots = {}
      if data.slots then
        for _, s in ipairs(data.slots) do
          table.insert(sortedSlots, s)
        end
        table.sort(sortedSlots, function(a, b) return (a.index or 0) < (b.index or 0) end)
      end

      for i = 1, 3 do
        local sFrame = row.slots[i]
        local sData = sortedSlots[i]
        if sData then
          if sData.progress >= sData.threshold then
            -- 已解锁: 扁平深绿色
            sFrame.bg:SetColorTexture(0.1, 0.45, 0.1, 0.85)
            sFrame.text:SetText(string.format("%d层", sData.level or 0))
          else
            -- 正在努力解锁: 扁平暖橙色
            sFrame.bg:SetColorTexture(0.5, 0.35, 0.05, 0.85)
            sFrame.text:SetText(string.format("%d/%d", sData.progress or 0, sData.threshold or 0))
          end
        else
          -- 未激活/未开始: 质感灰色
          sFrame.bg:SetColorTexture(0.25, 0.25, 0.25, 0.5)
          sFrame.text:SetText("未开始")
        end
      end

      yOffset = yOffset + 44
      index = index + 1
    end
  end

  -- 动态更新滚动子区域的高度
  scrollChild:SetHeight(math.max(1, yOffset))
end

-- 主面板显示时自动拉取并刷新
mainFrame:SetScript("OnShow", function()
  if C_WeeklyRewards and C_WeeklyRewards.RequestActivityInfo then
    pcall(C_WeeklyRewards.RequestActivityInfo)
  end
  UpdateDelveData()
  RefreshUI()
end)

-- ============================================================================
-- 4. 独立悬浮触发按钮设计 (可拖动放置到屏幕任意位置)
-- ============================================================================
local mBtn = CreateFrame("Button", "DelveTrackerFloatingButton", UIParent)
mBtn:SetSize(36, 36)
mBtn:SetFrameStrata("HIGH")
mBtn:SetMovable(true)
mBtn:EnableMouse(true)
mBtn:RegisterForDrag("LeftButton")

-- 按钮深色半透明背景
local mBtnBg = mBtn:CreateTexture(nil, "BACKGROUND")
mBtnBg:SetAllPoints()
mBtnBg:SetColorTexture(0.1, 0.1, 0.1, 0)

-- 按钮扁平高亮边框
local mBtnBorder = mBtn:CreateTexture(nil, "OVERLAY")
mBtnBorder:SetSize(24, 24)
mBtnBorder:SetPoint("CENTER", 0, 0)
mBtnBorder:SetColorTexture(0.4, 0.4, 0.4, 0)

-- 选用地下堡金色藏宝箱作为按钮内部图标 (1044491 是暴雪固定的 FileID 贴图)
local mBtnIcon = mBtn:CreateTexture(nil, "ARTWORK")
mBtnIcon:SetSize(24, 24)
mBtnIcon:SetPoint("CENTER", 0, 0)
-- /dump GetItemInfo("珍宝猎手的奖赏") = 1064187
mBtnIcon:SetTexture(1064187)

-- 安全地保存与读取独立按钮坐标位置
local function SaveButtonPosition()
  local point, _, relativePoint, xOfs, yOfs = mBtn:GetPoint()
  DelveTrackerDB.buttonPos = {
    point = point,
    relativePoint = relativePoint,
    xOfs = xOfs,
    yOfs = yOfs
  }
end

local function LoadButtonPosition()
  if DelveTrackerDB and DelveTrackerDB.buttonPos then
    local pos = DelveTrackerDB.buttonPos
    mBtn:ClearAllPoints()
    mBtn:SetPoint(pos.point, UIParent, pos.relativePoint, pos.xOfs, pos.yOfs)
  else
    -- 首次运行无数据时，默认放在屏幕正中间
    mBtn:ClearAllPoints()
    mBtn:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- 注册拖拽事件
mBtn:SetScript("OnDragStart", function(self)
  self:StartMoving()
end)

-- 修正拖拽 API 拼写错误：StopMovingOrSaves -> StopMovingOrSizing
mBtn:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  SaveButtonPosition() -- 释放鼠标时保存当前世界坐标
end)

-- 点击交互
mBtn:SetScript("OnClick", function(self, button)
  if button == "LeftButton" then
    if mainFrame:IsShown() then
      mainFrame:Hide()
    else
      mainFrame:Show()
    end
  end
end)

mBtn:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetText("地下堡周进度", 1, 1, 1)
  GameTooltip:AddLine("左键点击: 打开/关闭进度面板", 0.8, 0.8, 0.8)
  GameTooltip:AddLine("按住左键拖动: 移动此悬浮按钮", 0.8, 0.8, 0.8)
  GameTooltip:Show()
end)

mBtn:SetScript("OnLeave", function(self)
  GameTooltip:Hide()
end)

-- ============================================================================
-- 5. 事件拦截器与同步指令
-- ============================================================================
f:SetScript("OnEvent", function(self, event, ...)
  if event == "PLAYER_ENTERING_WORLD" then
    -- 登录时请求最新的宏伟宝库服务器数据
    if C_WeeklyRewards and C_WeeklyRewards.RequestActivityInfo then
      pcall(C_WeeklyRewards.RequestActivityInfo)
    end
    UpdateDelveData()
    LoadButtonPosition()                      -- 初始化并加载悬浮按钮位置
    self:UnregisterEvent("PLAYER_ENTERING_WORLD") -- 只初始化一次
  elseif event == "WEEKLY_REWARDS_UPDATE" then
    UpdateDelveData()
    if mainFrame:IsShown() then
      RefreshUI()
    end
  end
end)

-- 命令行支持 (/dt)
SLASH_DELVETRACKER1 = "/dt"
SLASH_DELVETRACKER2 = "/delvetracker"
SlashCmdList["DELVETRACKER"] = function()
  if mainFrame:IsShown() then
    mainFrame:Hide()
  else
    mainFrame:Show()
  end
end
