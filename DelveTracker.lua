-- ============================================================================
-- 1. 数据库与数据逻辑安全初始化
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

-- 核心：安全更新当前角色的数据
local function UpdateDelveData()
  local playerKey = GetPlayerKey()
  local classFile = GetPlayerClassInfo()

  -- 初始化当前角色表
  DelveTrackerDB[playerKey] = {
    name = UnitName("player") or "Unknown",
    realm = GetRealmName() or "",
    class = classFile,
    lastUpdate = time(),
    slots = {}
  }

  -- 安全调用 C_WeeklyRewards 获取数据，防止因 API 缺失报错
  if C_WeeklyRewards and C_WeeklyRewards.GetActivities then
    local delveType = 6 -- 12.0/11.0 对应的地下堡与世界活动低保类型为 6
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
          print(activityInfo.raidString)
        end
      end
    end
  end
end

-- ============================================================================
-- 2. 事件监听与数据同步
-- ============================================================================
f:SetScript("OnEvent", function(self, event, ...)
  if event == "PLAYER_ENTERING_WORLD" then
    if C_WeeklyRewards and C_WeeklyRewards.RequestActivityInfo then
      pcall(C_WeeklyRewards.RequestActivityInfo)
    end
  elseif event == "WEEKLY_REWARDS_UPDATE" then
    UpdateDelveData()
  end
end)

-- ============================================================================
-- 3. 控制台指令控制 (安全打印)
-- ============================================================================
SLASH_DELVETRACKER1 = "/dt"
SLASH_DELVETRACKER2 = "/delvetracker"

SlashCmdList["DELVETRACKER"] = function(msg)
  -- 主动尝试刷新一次
  if C_WeeklyRewards and C_WeeklyRewards.RequestActivityInfo then
    pcall(C_WeeklyRewards.RequestActivityInfo)
  end
  UpdateDelveData()

  print("|cff00ff00[DelveTracker] 战团全角色地下堡周进度：|r")

  for key, data in pairs(DelveTrackerDB) do
    -- 确保 data 必须是表格
    if type(data) == "table" then
      -- 职业颜色安全处理
      local nameColorStr = "ffffffff"   -- 默认纯白色
      if data.class and type(data.class) == "string" then
        local colorObj = RAID_CLASS_COLORS[data.class]
        if colorObj and colorObj.colorStr then
          nameColorStr = colorObj.colorStr
        end
      end

      -- 跨服名字显示
      local displayName = data.name or "未知角色"
      local curRealm = GetRealmName() or ""
      if data.realm and data.realm ~= "" and data.realm ~= curRealm then
        displayName = displayName .. "-" .. data.realm
      end

      -- 拼接低保槽位状态
      local slotText = ""
      if data.slots and type(data.slots) == "table" and #data.slots > 0 then
        -- 拷贝并过滤，防止排序时因 index 为空崩溃
        local sortedSlots = {}
        for _, s in ipairs(data.slots) do
          if type(s) == "table" and s.index then
            table.insert(sortedSlots, s)
          end
        end

        table.sort(sortedSlots, function(a, b)
          return (a.index or 0) < (b.index or 0)
        end)

        for _, slot in ipairs(sortedSlots) do
          if (slot.progress or 0) >= (slot.threshold or 0) then
            -- 绿色高亮：已解锁，并显示完成的最高层数
            slotText = slotText .. string.format(" |cff00ff00[宝箱%d: %d层]|r", slot.index, slot.level or 0)
          else
            -- 黄色高亮：未解锁，并显示目前进度
            slotText = slotText ..
            string.format(" |cffffff00[宝箱%d: %d/%d]|r", slot.index, slot.progress or 0, slot.threshold or 0)
          end
        end
      end

      -- 如果没有任何格子数据
      if slotText == "" then
        slotText = " |cff808080本周暂无地下堡数据|r"
      end

      -- 安全输出
      print(string.format("|c%s%s|r:%s", nameColorStr, displayName, slotText))
    end
  end
end
