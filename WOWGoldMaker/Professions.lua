---------------------------------------------------------------------------
-- WOWGoldMaker / Professions.lua
-- 专业模块: 专业注册表 + 配方查询 + 材料汇总。
--
-- 数据来自 ProfData.lua (由 tools/gen_prof_data.js 从服端静态库生成),
-- 因此不需要打开专业窗口、也不要求已学会 —— 显示的是该专业"全部可生产"内容。
--
-- 加一个新专业只需要两步:
--   1. tools/gen_prof_data.js 的 WANTED 里加上专业 key, 重新生成 ProfData.lua
--   2. 在下面 P.LIST 里加一行
---------------------------------------------------------------------------

local ADDON, ns = ...

local P = {}
ns.Prof = P

--------------------------------------------------------------------------- 图标

-- 本客户端不保证硬编码贴图名存在: Interface\Icons\Trade_FirstAid / Trade_Cooking
-- 这两个名字在客户端所有插件里零引用, 实测贴图为空 (图标位置一片空白)。
-- 所以图标一律从游戏内数据反查, 顺序: 指定法术贴图 → 首条配方法术贴图 →
-- 指定物品图标 → 首条配方产物图标 → 通用问号。
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- 法术贴图: 12.x 是 C_Spell.GetSpellTexture, 老接口 GetSpellTexture 兜底。
-- 返回值可能是文件 ID (number), SetTexture 同样接受。
local function spellTexture(id)
    if not id then return nil end
    if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        local ok, v = pcall(C_Spell.GetSpellTexture, id)
        if ok and v and v ~= 0 then return v end
    end
    if type(GetSpellTexture) == "function" then
        local ok, v = pcall(GetSpellTexture, id)
        if ok and v and v ~= 0 then return v end
    end
    return nil
end

-- 物品图标: 客户端的物品图标随物品数据一起缓存, 名称预热过的 ID 基本都能拿到
local function itemTexture(id)
    if not id then return nil end
    if C_Item and type(C_Item.GetItemIconByID) == "function" then
        local ok, v = pcall(C_Item.GetItemIconByID, id)
        if ok and v and v ~= 0 then return v end
    end
    if type(GetItemIcon) == "function" then
        local ok, v = pcall(GetItemIcon, id)
        if ok and v and v ~= 0 then return v end
    end
    if type(GetItemInfo) == "function" then
        local ok, _, _, _, _, _, _, _, _, _, icon = pcall(GetItemInfo, id)
        if ok and icon and icon ~= 0 then return icon end
    end
    return nil
end

--------------------------------------------------------------------------- 专业页签图标

-- 截图里那两个图标是"专业页签"(SkillLine)图标, 既不是法术图标也不是物品图标。
-- GetProfessionInfo(index) 的返回值:
--   name, icon, rank, maxRank, numSpells, offset, skillLineID
-- 其中 icon 就是角色专业页里显示的那个图标 (EllesmereUIQuickdraw 同样用它)。
-- index 来自 GetProfessions(), 所以只能拿到"角色已学"的专业。
local skillLineIcon = {}   -- skillLineID -> icon
local nameIcon      = {}   -- 本地化专业名 -> icon

local function RefreshProfessionIcons()
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return false
    end
    local ok, list = pcall(GetProfessions)
    if not ok or type(list) ~= "table" then return false end

    local found = false
    for _, idx in pairs(list) do
        local ok2, nm, ic, _, _, _, _, sk = pcall(GetProfessionInfo, idx)
        if ok2 and ic then
            if sk then skillLineIcon[sk] = ic end
            if nm then nameIcon[nm] = ic end
            found = true
        end
    end
    return found
end

--------------------------------------------------------------------------- 专业注册表

-- 专业页签图标 fileID。这一组数字是从游戏里实测得到的
-- (GetProfessionInfo(index) 的第 2 个返回值), 比贴图名可靠得多:
-- 贴图名在这个客户端可能不存在, 而 fileID 是客户端数据包内的真实编号。
-- 有它就优先用它 —— 显示效果与游戏内专业页完全一致, 且不再依赖角色是否学过该专业。
P.ICON_ID = {
    ["first-aid"] = 135966,   -- 急救 (红色血滴)
    ["cooking"]   = 133971,   -- 烹饪 (烤鸡)
    ["skinning"]  = 134366,   -- 剥皮 (暂无配方数据, 先存档)
}

-- 少数专业有可靠的贴图名, 没实测到 fileID 时可以直接用名字。
-- 注意 Trade_FirstAid / Trade_Cooking 这两个名字在客户端里**根本不存在** (急救用的是
-- Spell_Holy_SealOfSacrifice, 烹饪用 INV_Misc_Food_15), 所以那两个只能靠上面的 fileID。
-- Trade_Alchemy 是真实存在的经典贴图 (HandyNotes_NPCs 的 forever 分支就在用它), 可以直接写名字。
P.ICON_TEX = {
    ["alchemy"] = "Interface\\Icons\\trade_alchemy",
    ["tailoring"] = "Interface\\Icons\\Trade_Tailoring",
    ["leatherworking"] = "Interface\\Icons\\Trade_Leatherworking",
    ["engineering"] = "Interface\\Icons\\Trade_Engineering",
    ["blacksmithing"] = "Interface\\Icons\\Trade_BlackSmithing",
}

-- iconSpell / iconItem 只用于"这个专业的代表图标", 不参与配方数据。
-- skillLine 是专业页签的 SkillLine ID (急救 129 / 烹饪 185 / 炼金术 171)。
P.LIST = {
    {
        key         = "first-aid",
        name        = "急救",
        skillLine   = 129,
        iconTexture = P.ICON_ID["first-aid"],
        iconSpell   = 3275,      -- 亚麻绷带 → 绷带图标 (兜底)
        iconItem    = 1251,      -- 亚麻绷带 (物品)
        note        = "绷带 · 药膏 · 解毒",
    },
    {
        key         = "cooking",
        name        = "烹饪",
        skillLine   = 185,
        iconTexture = P.ICON_ID["cooking"],
        iconSpell   = 2538,      -- 焦狼肉 → 熟食图标 (兜底)
        iconItem    = 6290,
        note        = "食物 · 饮料 · 增益",
    },
    {
        key         = "alchemy",
        name        = "炼金术",   -- 与客户端 GetProfessionInfo 返回的本地化名一致 (页签图标兜底靠它匹配)
        skillLine   = 171,
        iconTexture = P.ICON_TEX["alchemy"],
        iconSpell   = 2330,      -- 初级治疗药水 → 药水图标 (兜底)
        iconItem    = 118,       -- 初级治疗药水 (物品)
        note        = "药水 · 药剂 · 合剂 · 转化",
    },
    {
        key         = "tailoring",
        name        = "裁缝",
        skillLine   = 197,
        iconTexture = P.ICON_TEX["tailoring"],
        iconSpell   = 2963,      -- 裁缝技能 (兜底)
        iconItem    = 2996,      -- 亚麻布卷 (物品)
        note        = "布卷 · 布甲 · 背包",
    },
    {
        key         = "leatherworking",
        name        = "制皮",
        skillLine   = 165,
        iconTexture = P.ICON_TEX["leatherworking"],
        iconItem    = 2318,      -- 轻皮 (物品)
        note        = "皮甲 · 皮料 · 背包",
    },
    {
        key         = "engineering",
        name        = "工程学",
        skillLine   = 202,
        iconTexture = P.ICON_TEX["engineering"],
        iconItem    = 4359,      -- 铜质调节器 (物品)
        note        = "炸弹 · 枪械 · 零件",
    },
    {
        key         = "blacksmithing",
        name        = "锻造",
        skillLine   = 164,
        iconTexture = P.ICON_TEX["blacksmithing"],
        iconItem    = 2840,      -- 铜锭 (物品)
        note        = "武器 · 板甲 · 磨刀石",
    },
}

P.byKey = {}
for _, p in ipairs(P.LIST) do
    P.byKey[p.key] = p
end

local iconCache = {}

-- 专业图标。只在解析成功时缓存 —— 失败(数据还没回包)下次会重试。
function P.Icon(key)
    local hit = iconCache[key]
    if hit then return hit end

    local p = P.byKey[key]
    if not p then return QUESTION end

    -- 索引为空说明还没扫过 (角色进世界/切换专精时刷新), 先补一次
    if not next(skillLineIcon) and not next(nameIcon) then
        pcall(RefreshProfessionIcons)
    end

    -- 1) 实测 fileID: 与游戏内专业页完全一致, 且不依赖角色是否学过该专业
    if p.iconTexture then iconCache[key] = p.iconTexture; return p.iconTexture end

    -- 2) 运行时页签图标 (角色学过该专业时可用)
    local tabIcon = (p.skillLine and skillLineIcon[p.skillLine]) or nameIcon[p.name]
    if tabIcon then iconCache[key] = tabIcon; return tabIcon end

    -- 3) 法术贴图 → 4) 首条配方法术 → 5) 物品图标 → 6) 首条配方产物
    local data  = ns.ProfData and ns.ProfData[key]
    local first = data and data[1]

    local spells = { p.iconSpell, first and first.spell }
    for i = 1, #spells do
        local tex = spellTexture(spells[i])
        if tex then iconCache[key] = tex; return tex end
    end

    local items = { p.iconItem, first and first.item }
    for i = 1, #items do
        local tex = itemTexture(items[i])
        if tex then iconCache[key] = tex; return tex end
    end

    return QUESTION
end

-- 专业变化 (学新专业/遗忘/洗点) 后重新取图标
P.RefreshIcons = function()
    pcall(RefreshProfessionIcons)
    for k in pairs(iconCache) do iconCache[k] = nil end
    if ns.UI and ns.UI.RefreshProfIcons then pcall(ns.UI.RefreshProfIcons) end
end

-- 配方行的物品图标 (拿不到返回 nil, 调用方自行决定隐藏)
local itemIconCache = {}
function P.ItemIcon(id)
    if not id then return nil end
    local hit = itemIconCache[id]
    if hit then return hit end
    local tex = itemTexture(id)
    if tex then itemIconCache[id] = tex end
    return tex
end

-- 图标诊断: /wgm icons
function P.DebugIcons()
    ns.Print("角色已学专业 (GetProfessionInfo, 第2个返回值就是专业页图标):")
    local list = (type(GetProfessions) == "function") and GetProfessions() or nil
    if type(list) == "table" and next(list) then
        for _, idx in pairs(list) do
            local nm, ic, rk, mx, _, _, sk = GetProfessionInfo(idx)
            print(format("    idx=%s  %s  图标=%s  技能=%s/%s  skillLine=%s",
                tostring(idx), tostring(nm), tostring(ic),
                tostring(rk), tostring(mx), tostring(sk)))
        end
    else
        print("    (没取到 —— 角色可能还没学专业)")
    end

    ns.Print("各专业解析链 (页签 → 法术 → 配方法术 → 物品 → 最终):")
    for _, p in ipairs(P.LIST) do
        local data  = ns.ProfData and ns.ProfData[p.key]
        local first = data and data[1]
        print(format("  |cffe8c25a%s|r (skillLine=%s)", p.name, tostring(p.skillLine)))
        print(format("    实测 fileID → %s", tostring(p.iconTexture)))
        print(format("    页签图标 → %s", tostring(skillLineIcon[p.skillLine] or nameIcon[p.name])))
        print(format("    法术 %s → %s", tostring(p.iconSpell), tostring(spellTexture(p.iconSpell))))
        print(format("    配方法术 %s → %s", tostring(first and first.spell), tostring(first and spellTexture(first.spell))))
        print(format("    物品 %s → %s", tostring(p.iconItem), tostring(itemTexture(p.iconItem))))
        print(format("    最终 → %s", tostring(P.Icon(p.key))))
    end
end

-- 分类中文名 (各专业共用, 未收录的直接显示原 key)
-- 注意有几个 key 是「同名不同义」的: 急救的 Potions 是治疗药水, 炼金的 Potions 是普通药水
-- (炼金另有 Elixirs/Flasks 单独成组); Camp 在烹饪是营地, 在炼金是营地物件。
-- 所以专业私有的名字放 GROUP_BY_PROF, 先查它再查通用表。
local GROUP_NAME = {
    -- 急救
    Bandages = "绷带", Potions = "治疗药水", Remedies = "药膏与解毒剂", Camping = "营地用品",
    -- 烹饪
    Camp = "营地", Strength = "力量", Agility = "敏捷", Caster = "法系",
    Stamina = "耐力", Spirit = "精神", Plain = "仅生命与法力", ["Other buffs"] = "其他增益",
    -- 炼金 (通用兜底, 与客户端分类名一致)
    Elixirs = "药剂", Flasks = "合剂", Transmutes = "转化", Oils = "油与其他",
}

local GROUP_BY_PROF = {
    ["alchemy"] = {
        Potions = "药水",          -- 急救里同名的那组是治疗药水
        Camp    = "营地物件",      -- 烹饪里同名的那组是营地食物
    },
}

function P.GroupName(key, prof)
    local per = prof and GROUP_BY_PROF[prof]
    if per and per[key] then return per[key] end
    return GROUP_NAME[key] or tostring(key or "")
end

--------------------------------------------------------------------------- 物品名

-- 客户端物品名是懒加载的, 缓存成功解析过的结果, 失败的每次重试
local nameCache = {}
local missing = {}

local function itemName(id)
    if not id then return "?" end
    local hit = nameCache[id]
    if hit then return hit end

    local name
    if C_Item and C_Item.GetItemNameByID then
        local ok, v = pcall(C_Item.GetItemNameByID, id)
        if ok then name = v end
    end
    if not name and GetItemInfo then
        local ok, v = pcall(GetItemInfo, id)
        if ok then name = v end
    end

    -- Forever 数据库对照表: 名字和客户端同源, 还没回包时先用它顶上
    if not name and ns.ItemNamesForever then
        local v = ns.ItemNamesForever[id]
        if type(v) == "string" and v ~= "" then name = v end
    end

    -- 客户端还没回包: 用商人/收藏那边已经存下来的中文名兜底
    if not name and ns.Merchant and ns.Merchant.NameOf then
        local ok, v = pcall(ns.Merchant.NameOf, id)
        if ok and v then name = v end
    end

    if name then
        nameCache[id] = name
        missing[id] = nil
        return name
    end

    -- 没缓存: 发一次请求, 本次先显示占位
    missing[id] = true
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id)
    elseif GetItemInfo then
        pcall(GetItemInfo, id)
    end
    return "物品#" .. id
end

function P.AnyNameMissing()
    return next(missing) ~= nil
end

--------------------------------------------------------------------------- 查询

-- 返回该专业的配方列表 (带名称, 按最低技能升序)
-- 每次都重新解析名称, 因为首次调用后客户端才陆续回包
function P.Get(key)
    local data = ns.ProfData and ns.ProfData[key]
    if not data then return nil end

    local list = {}
    for i = 1, #data do
        local row = data[i]
        local mats = {}
        for j = 1, #row.mats do
            local m = row.mats[j]
            mats[j] = { name = itemName(m[1]), count = m[2], id = m[1] }
        end
        list[i] = {
            name  = itemName(row.item),
            item  = row.item,
            made  = row.made or 1,
            req   = row.req or 0,
            group = row.group,
            mats  = mats,
        }
    end

    table.sort(list, function(a, b)
        if a.req ~= b.req then return a.req < b.req end
        if a.name ~= b.name then return a.name < b.name end
        return false
    end)
    return list
end

-- 材料汇总: 把整个专业的材料按总用量降序聚合
function P.Summarize(recipes)
    if not recipes then return {} end
    local agg, order = {}, {}
    for i = 1, #recipes do
        local mats = recipes[i].mats
        for j = 1, #mats do
            local m = mats[j]
            local key = m.id and ("i" .. m.id) or ("n" .. m.name)
            if not agg[key] then
                agg[key] = { name = m.name, count = 0, id = m.id }
                order[#order + 1] = key
            end
            agg[key].count = agg[key].count + m.count
        end
    end

    local list = {}
    for _, k in ipairs(order) do list[#list + 1] = agg[k] end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return list
end

-- 单个配方的材料拼成一行文本 (带色码, 供列表行显示)
function P.MatsLine(mats)
    if not mats or #mats == 0 then return "|cff6f7783无材料|r" end
    local parts = {}
    for i = 1, #mats do
        local m = mats[i]
        parts[i] = format("%s|cffffffff×%d|r", m.name, m.count)
    end
    return table.concat(parts, "  ")
end

--------------------------------------------------------------------------- 聊天输出

-- /wgm fa 之类的兼容入口
function P.Report(key, mode)
    local prof = P.byKey[key]
    if not prof then
        ns.Print("|cffff5555未知专业:|r " .. tostring(key))
        return
    end

    local recipes = P.Get(key)
    if not recipes or #recipes == 0 then
        ns.Print("|cffff5555" .. prof.name .. " 没有数据|r (检查 ProfData.lua)")
        return
    end

    if mode ~= "mats" then
        ns.Print(format("|cffe8c25a[%s]|r %d 条可生产配方", prof.name, #recipes))
        local lastGroup
        for i = 1, #recipes do
            local r = recipes[i]
            if r.group ~= lastGroup then
                lastGroup = r.group
                print("  |cffe8c25a" .. P.GroupName(r.group, key) .. "|r")
            end
            local made = r.made > 1 and format(" ×%d", r.made) or ""
            print(format("   %2d. %s%s |cff9d9d9d[%d]|r  |cff6f7783←|r %s",
                i, r.name, made, r.req, P.MatsLine(r.mats)))
        end
    end

    local mats = P.Summarize(recipes)
    ns.Print(format("|cffe8c25a[材料汇总]|r %d 种", #mats))
    for i = 1, #mats do
        print(format("   %s ×|cffffffff%d|r", mats[i].name, mats[i].count))
    end

    if P.AnyNameMissing() then
        ns.Print("|cffff9955部分物品名客户端还没缓存|r, 等 2 秒再执行一次即可显示真实名称。")
    end
end

--------------------------------------------------------------------------- 名称预热

-- 登录后把所有专业配方涉及的物品都请求一遍, 避免首次打开列表满屏 "物品#ID"
function P.Prewarm()
    local ids, n = {}, 0
    local data = ns.ProfData
    if not data then return 0 end
    for _, rows in pairs(data) do
        for i = 1, #rows do
            local row = rows[i]
            ids[row.item] = true
            for j = 1, #row.mats do ids[row.mats[j][1]] = true end
        end
    end
    for id in pairs(ids) do
        n = n + 1
        if C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
        if GetItemInfo then pcall(GetItemInfo, id) end
    end
    return n
end

-- 登录后预热两次: 第一次发请求, 第二次捞已回包的数据
do
    local boot = CreateFrame("Frame")
    boot:RegisterEvent("PLAYER_ENTERING_WORLD")
    boot:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        C_Timer.After(1, function() pcall(P.Prewarm) end)
        C_Timer.After(6, function() pcall(P.Prewarm) end)
    end)
end

-- 页签图标索引: 登录/进世界/专业变动时重建
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("SKILL_LINES_CHANGED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" then
            pcall(RefreshProfessionIcons)
        else
            pcall(P.RefreshIcons)
        end
    end)
end
