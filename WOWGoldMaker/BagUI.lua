---------------------------------------------------------------------------
-- WOWGoldMaker / BagUI.lua
-- 背包列表: 把背包里所有物品列出来 (图标/名字/品质色/数量/位置),
-- 点一行直接在拍卖行搜索该物品。数据来自 C_Container / GetContainerItemInfo。
---------------------------------------------------------------------------

local ADDON, ns = ...

local T = ns.T
local C = T.C
local format = string.format

ns.BagUI = ns.BagUI or {}
local M = ns.BagUI

local BASE_W, BASE_H = 460, 500
local ROW_H = 22
local PAD = 14

local frame, scroll, content, statusText
local rows = {}

local QCOLOR = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 1.00, 1.00, 1.00 }, [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1.00, 0.50, 0.00 },
    [6] = { 0.90, 0.80, 0.50 }, [7] = { 0.90, 0.80, 0.50 },
}

--------------------------------------------------------------------------- 小工具

local function Font(parent, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(T.FontFile(), size, "")
    if color then fs:SetTextColor(T.rgb(color)) end
    fs:SetShadowColor(0, 0, 0, 0.6)
    fs:SetShadowOffset(1, -1)
    return fs
end

local function MakeMiniButton(parent, w, h, label)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints(true)
    b.bg:SetColorTexture(1, 1, 1, 0.10)
    b.text = T.Text(b, 9, C.muted)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnEnter", function()
        b.bg:SetColorTexture(1, 1, 1, 0.18)
        b.text:SetTextColor(T.rgb(C.text))
    end)
    b:SetScript("OnLeave", function()
        b.bg:SetColorTexture(1, 1, 1, 0.10)
        b.text:SetTextColor(T.rgb(C.muted))
    end)
    return b
end

local function ItemInfo(id, link)
    local name, quality, icon
    if type(link) == "string" then
        name = link:match("%[(.-)%]")
    end
    if type(GetItemInfo) == "function" then
        local n, _, q = GetItemInfo(id)
        if (not name or name == "") and n and n ~= "" then name = n end
        quality = q
        local ic = select(10, GetItemInfo(id))
        if ic then icon = ic end
    end
    if not icon and type(GetItemIcon) == "function" then
        local ok, ic = pcall(GetItemIcon, link or id)
        if ok and ic then icon = ic end
    end
    if not icon and _G.C_Item and type(_G.C_Item.GetItemIconByID) == "function" then
        local ok, ic = pcall(_G.C_Item.GetItemIconByID, id)
        if ok and ic then icon = ic end
    end
    return name or ("物品 #" .. tostring(id)), tonumber(quality) or 1,
        icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function BagItems()
    local out = {}
    local function slots(bag)
        if _G.C_Container and type(_G.C_Container.GetContainerNumSlots) == "function" then
            return _G.C_Container.GetContainerNumSlots(bag)
        elseif type(GetContainerNumSlots) == "function" then
            return GetContainerNumSlots(bag)
        end
        return 0
    end
    local function info(bag, slot)
        if _G.C_Container and type(_G.C_Container.GetContainerItemInfo) == "function" then
            return _G.C_Container.GetContainerItemInfo(bag, slot)
        elseif type(GetContainerItemInfo) == "function" then
            local texture, count, _, _, _, _, link = GetContainerItemInfo(bag, slot)
            if not count then return nil end
            return { iconFileID = texture, stackCount = count, hyperlink = link }
        end
    end

    for bag = 0, 4 do
        local n = slots(bag) or 0
        for slot = 1, n do
            local it = info(bag, slot)
            if it and (it.stackCount or 0) > 0 then
                local id = it.itemID
                if not id and it.hyperlink then
                    id = tonumber(it.hyperlink:match("item:(%d+)"))
                end
                if id then
                    out[#out + 1] = {
                        bag = bag, slot = slot, id = id,
                        count = it.stackCount or 1, link = it.hyperlink,
                    }
                end
            end
        end
    end
    return out
end

--------------------------------------------------------------------------- 行

local function NewRow()
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints(true)
    r.bg:SetColorTexture(1, 1, 1, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.title = Font(r, 9, C.text)
    r.title:SetPoint("LEFT", r, "LEFT", 24, 0)
    r.title:SetWidth(260)
    r.title:SetWordWrap(false)
    r.cnt = Font(r, 8, C.muted)
    r.cnt:SetWidth(60)
    r.cnt:SetJustifyH("RIGHT")
    r.cnt:SetPoint("RIGHT", r, "RIGHT", -80, 0)
    r.pos = Font(r, 8, C.faint)
    r.pos:SetWidth(70)
    r.pos:SetJustifyH("RIGHT")
    r.pos:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(s, button)
        if not s.itemID then return end
        if button == "RightButton" then
            if ns.Merchant and ns.Merchant.ToggleFav then ns.Merchant.ToggleFav(s.itemID) end
            return
        end
        if ns.UI and ns.UI.SearchInAH then
            ns.UI.SearchInAH(s.itemID, s.itemName)
        end
    end)
    r:SetScript("OnEnter", function(s)
        s.bg:SetColorTexture(1, 1, 1, 0.08)
        if GameTooltip and s.itemID then
            GameTooltip:SetOwner(s, "ANCHOR_CURSOR")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(s.itemName or "?", 1, 0.82, 0.35)
            GameTooltip:AddLine("|cff8a929e点击到拍卖行搜索|r", 0.55, 0.58, 0.62)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function(s)
        s.bg:SetColorTexture(1, 1, 1, 0)
        if GameTooltip then GameTooltip:Hide() end
    end)
    return r
end

--------------------------------------------------------------------------- 渲染

local function Render()
    if not (frame and content) then return end
    local items = BagItems()
    local w = content:GetWidth() or (BASE_W - PAD * 2)
    local y = 0
    for i, it in ipairs(items) do
        local r = rows[i]
        if not r then
            r = NewRow()
            rows[i] = r
        end
        r:Show()
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        r:SetWidth(w)
        local name, q, icon = ItemInfo(it.id, it.link)
        local col = QCOLOR[q] or QCOLOR[1]
        r.icon:SetTexture(icon)
        r.title:SetText(name)
        r.title:SetTextColor(col[1], col[2], col[3])
        r.cnt:SetText("×" .. tostring(it.count))
        r.pos:SetText(format("%d-%d", (it.bag or 0) + 1, it.slot or 0))
        r.itemID = it.id
        r.itemName = name
        y = y + ROW_H
    end
    for i = #items + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, y))
    if statusText then
        statusText:SetText(format("背包 %d 件 · 点击一行到拍卖行搜索", #items))
    end
end

--------------------------------------------------------------------------- 窗口

local function Build()
    if frame then return frame end

    local f = T.Glass(UIParent, BASE_W, BASE_H, "panel")
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(210)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
    frame = f

    local title = T.Text(f, 12, C.gold)
    title:SetPoint("TOPLEFT", PAD, -12)
    title:SetText("背包")

    local close = T.CloseButton(f, function() M.Hide() end)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)

    statusText = T.Text(f, 8, C.muted)
    statusText:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    statusText:SetWordWrap(false)

    scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", PAD, -46)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, 36)
    scroll:EnableMouseWheel(true)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(BASE_W - PAD * 2, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnMouseWheel", function(_, d)
        local max = math.max(0, (content:GetHeight() or 1) - (scroll:GetHeight() or 1))
        local v = (scroll:GetVerticalScroll() or 0) - (d or 0) * 40
        if v < 0 then v = 0 elseif v > max then v = max end
        scroll:SetVerticalScroll(v)
    end)

    local refresh = MakeMiniButton(f, 50, 20, "刷新")
    refresh:SetPoint("BOTTOMLEFT", PAD, 10)
    refresh:SetScript("OnClick", function() Render() end)

    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:SetScript("OnEvent", function(s)
        if s:IsShown() then Render() end
    end)

    f:SetScript("OnShow", function()
        Render()
        pcall(function() f:Raise() end)
    end)
    f:Hide()
    return f
end

--------------------------------------------------------------------------- 对外

-- 背包里某件物品的总数量 (收藏页显示用)
function M.CountOf(id)
    if not id then return 0 end
    local n = 0
    for _, it in ipairs(BagItems()) do
        if it.id == id then n = n + (it.count or 1) end
    end
    return n
end

local function FindItem(id)
    for _, it in ipairs(BagItems()) do
        if it.id == id then return it end
    end
    return nil
end

-- 返回值是 needsConfirmation, 不是成功/失败。
-- 注意: 不能在这里调 AuctionHouseFrame:*CachePendingPost —— 那是受保护的暴雪
-- UI 函数, 插件代码里调用会让整块拍卖行界面变 tainted (提示「插件导致界面行为失效」)。
-- 只调一次上架接口, 需要确认时交给客户端原生流程。
local function PostWithConfirm(api, name, loc, args)
    local fn = api[name]
    local ok, res = pcall(fn, false, loc, unpack(args))
    if not ok then
        ok, res = pcall(fn, loc, unpack(args))   -- 退回正式服签名
    end
    if not ok then return false, res end
    return true, res
end

local function PostCommodity(bag, slot, qty, price)
    local api = _G.C_AuctionHouse
    if not (api and type(api.PostCommodity) == "function") then
        return false, "客户端没有上架接口"
    end
    if not (_G.ItemLocation and type(_G.ItemLocation.CreateFromBagAndSlot) == "function") then
        return false, "客户端没有 ItemLocation"
    end
    local ok, loc = pcall(_G.ItemLocation.CreateFromBagAndSlot, bag, slot)
    if not (ok and loc) then return false, "取不到背包位置" end
    local okPost, res = PostWithConfirm(api, "PostCommodity", loc, { 2, qty, price })
    if not okPost then return false, tostring(res) end
    return true
end

-- 单件拍卖 (装备/背包这类不可堆叠物品)
local function PostItem(bag, slot, qty, price)
    local api = _G.C_AuctionHouse
    if not (api and type(api.PostItem) == "function") then
        return false, "客户端没有单件上架接口"
    end
    if not (_G.ItemLocation and type(_G.ItemLocation.CreateFromBagAndSlot) == "function") then
        return false, "客户端没有 ItemLocation"
    end
    local ok, loc = pcall(_G.ItemLocation.CreateFromBagAndSlot, bag, slot)
    if not (ok and loc) then return false, "取不到背包位置" end
    -- 单件挂拍: 起拍 = 单价, 买断 = 单价 × 数量
    local okPost, res = PostWithConfirm(api, "PostItem", loc, { 2, qty, price, price * qty })
    if not okPost then return false, tostring(res) end
    return true
end

-- 可堆叠材料走 PostCommodity (单价), 装备/单件走 PostItem
local function PostAny(it, qty, price)
    local maxStack = 1
    if type(GetItemInfo) == "function" then
        local _, _, _, _, _, _, _, ms = GetItemInfo(it.id)
        maxStack = tonumber(ms) or 1
    end
    if maxStack > 1 then
        return PostCommodity(it.bag, it.slot, qty, price)
    end
    return PostItem(it.bag, it.slot, qty, price)
end

--------------------------------------------------------------------------- 上架弹窗

local sellFrame, sellQty, sellPrice, sellHint, sellRec

local function BuildSell()
    if sellFrame then return sellFrame end

    local f = T.Glass(UIParent, 320, 120, "panel")
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(230)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)

    local title = T.Text(f, 11, C.gold)
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("上架")

    local close = T.CloseButton(f, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)

    local q = T.Text(f, 9, C.faint)
    q:SetPoint("TOPLEFT", 12, -40)
    q:SetText("数量")

    sellQty = CreateFrame("EditBox", nil, f)
    sellQty:SetSize(60, 16)
    sellQty:SetPoint("LEFT", q, "RIGHT", 8, 0)
    sellQty:SetFont(T.FontFile(), 10, "")
    sellQty:SetTextColor(T.rgb(C.text))
    sellQty:SetAutoFocus(false)
    sellQty:SetNumeric(true)
    sellQty:SetMaxLetters(6)
    sellQty:SetTextInsets(1, 1, 0, 0)

    local p = T.Text(f, 9, C.faint)
    p:SetPoint("LEFT", sellQty, "RIGHT", 12, 0)
    p:SetText("单价")

    sellPrice = CreateFrame("EditBox", nil, f)
    sellPrice:SetSize(90, 16)
    sellPrice:SetPoint("LEFT", p, "RIGHT", 8, 0)
    sellPrice:SetFont(T.FontFile(), 10, "")
    sellPrice:SetTextColor(T.rgb(C.gold))
    sellPrice:SetAutoFocus(false)
    sellPrice:SetNumeric(true)
    sellPrice:SetMaxLetters(9)
    sellPrice:SetTextInsets(1, 1, 0, 0)

    local unit = T.Text(f, 8, C.faint)
    unit:SetPoint("LEFT", sellPrice, "RIGHT", 4, 0)
    unit:SetText("铜/个")

    sellHint = T.Text(f, 8, C.faint)
    sellHint:SetPoint("TOPLEFT", q, "BOTTOMLEFT", 0, -10)
    sellHint:SetWidth(290)
    sellHint:SetWordWrap(false)
    sellHint:SetText("价格默认拍卖行最低价")

    local post = MakeMiniButton(f, 60, 20, "上架")
    post:SetPoint("BOTTOMRIGHT", -12, 10)
    post:SetScript("OnClick", function()
        local it = sellRec
        if not it then return end
        if not (_G.AuctionHouseFrame and _G.AuctionHouseFrame:IsShown()) then
            sellHint:SetText("|cffff9955请先打开拍卖行|r")
            return
        end
        local qty = tonumber(sellQty:GetText() or "")
        local price = tonumber(sellPrice:GetText() or "")
        if not qty or qty < 1 or not price or price < 1 then
            sellHint:SetText("|cffff9955数量和单价要大于 0|r")
            return
        end
        local before = (FindItem(it.id) and FindItem(it.id).count) or 0
        local ok, why = PostAny(it, qty, price)
        if not ok then
            sellHint:SetText("|cffff9955上架失败: " .. tostring(why) .. "|r")
            return
        end
        local name = (type(GetItemInfo) == "function" and GetItemInfo(it.id))
            or ("#" .. tostring(it.id))
        local money = (ns.Auction and ns.Auction.MoneyEx and ns.Auction.MoneyEx(price))
            or tostring(price)
        ns.Print(format("|cffe8c25a[上架]|r 已提交 %s ×%d · 单价 %s, 正在核对…", name, qty, money))
        f:Hide()
        -- 接口调用成功不代表客户端真的接了单: 1.5 秒后看背包有没有减少
        C_Timer.After(1.5, function()
            local after = (FindItem(it.id) and FindItem(it.id).count) or 0
            if after >= before then
                ns.Print("|cffff9955[上架]|r 拍卖行没有实际接下这单 (客户端可能拒绝插件直接上架)")
                ns.Print("|cffe8c25a请在拍卖行里手动上架, 已帮你搜索该物品|r")
                if ns.UI and ns.UI.SearchInAH then ns.UI.SearchInAH(it.id, name) end
            else
                ns.Print(format("|cff4dc87a[上架]|r 成功, 背包减少 %d 个", before - after))
            end
        end)
    end)

    local cancel = MakeMiniButton(f, 50, 18, "取消")
    cancel:SetPoint("RIGHT", post, "LEFT", -6, 1)
    cancel:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    sellFrame = f
    return f
end

-- 收藏页「上架」: 输入数量, 按拍卖行最低价直接挂出
-- 收藏页「上架」: 直接打开拍卖行出售页, 把物品放进出售框 (不再弹数量框)
-- 直接触发 Auctionator 的「右键选中背包物品」流程 (切出售页 + 搜价 + 右侧列表 + 价格填充)。
-- Auctionator 的 SelectOwnItem 就是走这条链路: AuctionatorTabs_Selling:Click() → BagCacheFrame
-- → ToPostingItem → EventBus:Fire(BagItemClicked)。
local AUCTIONATOR_SOURCE = function() end

local function TriggerAuctionator(loc)
    local A = _G.Auctionator
    local cache = _G.AuctionatorBagCacheFrame
    if not (A and A.EventBus and A.Selling and A.Selling.Events and cache) then
        return false
    end

    -- 和 Auctionator SelectOwnItem 一致: 先确认这个物品能上架
    local api = _G.C_AuctionHouse
    if not (api and api.IsSellItemValid and api.IsSellItemValid(loc)) then
        return false
    end

    local C_Item = _G.C_Item
    local itemLink = C_Item and C_Item.GetItemLink and C_Item.GetItemLink(loc)
    if not itemLink then return false end

    -- 先清空两个出售框 (Auctionator 的做法, 否则它的面板会带着旧物品)
    local AHF = _G.AuctionHouseFrame
    if AHF then
        if AHF.ItemSellFrame and AHF.ItemSellFrame.SetItem then
            pcall(AHF.ItemSellFrame.SetItem, AHF.ItemSellFrame, nil, nil, false)
        end
        if AHF.CommoditiesSellFrame and AHF.CommoditiesSellFrame.SetItem then
            pcall(AHF.CommoditiesSellFrame.SetItem, AHF.CommoditiesSellFrame, nil, nil, false)
        end
    end

    local atab = _G.AuctionatorTabs_Selling
    if atab and type(atab.Click) == "function" then
        pcall(atab.Click, atab)
    end

    -- EventBus:Fire 要求 source 先注册, 否则直接 error
    if A.EventBus.RegisterSource then
        pcall(A.EventBus.RegisterSource, A.EventBus, AUCTIONATOR_SOURCE, "WGM")
    end

    local ok = pcall(function()
        cache:CacheLinkInfo(itemLink, function()
            local bagCache = _G.AuctionatorBagCacheFrame
            local base = bagCache and bagCache.GetByLinkInstant and bagCache:GetByLinkInstant(itemLink, true)
            local utils = A.Groups and A.Groups.Utilities
            local info = utils and utils.ToPostingItem and utils.ToPostingItem(base)
            if not info then return end
            info.itemLink = itemLink
            info.location = loc
            info.count = (_G.C_AuctionHouse and _G.C_AuctionHouse.GetAvailablePostCount
                and _G.C_AuctionHouse.GetAvailablePostCount(loc)) or 1
            if A.EventBus.Fire then
                local okFire, err = pcall(A.EventBus.Fire, A.EventBus, AUCTIONATOR_SOURCE,
                    A.Selling.Events.BagItemClicked, info)
                if not okFire then
                    ns.Print("|cffff9955[上架] Auctionator 事件发送失败:|r " .. tostring(err))
                end
            end
        end)
    end)
    return ok
end

function M.OpenSell(id)
    local it = FindItem(id)
    if not it then
        ns.Print("|cffff9955背包里没有这个物品|r")
        return
    end

    local AHF = _G.AuctionHouseFrame
    if not AHF then
        ns.Print("|cffff9955拍卖行界面不可用|r")
        return
    end
    if not AHF:IsShown() then
        pcall(function() AHF:Show() end)
    end

    -- 先切到出售页 (Auctionator 的出售页优先, 没有再回退原生「出售」页签)
    local atab = _G.AuctionatorTabs_Selling
    if atab and type(atab.Click) == "function" then
        pcall(atab.Click, atab)
    else
        local sellTab = _G.AuctionHouseFrameSellTab
        if sellTab and type(sellTab.Click) == "function" then
            pcall(sellTab.Click, sellTab)
        end
    end

    local loc = _G.ItemLocation and _G.ItemLocation:CreateFromBagAndSlot(it.bag, it.slot)
    if not loc then
        ns.Print("|cffff9955取不到背包位置|r")
        return
    end

    -- 完全按 Auctionator 的 SelectOwnItem 流程: 清空出售框 → 切页 → BagItemClicked。
    -- 它的出售面板会自己设置物品/数量, 并搜索价格、填右侧列表。
    if TriggerAuctionator(loc) then
        ns.Print("|cffe8c25a[上架]|r 已触发 Auctionator 出售流程, 正在设置物品并搜索价格…")
        C_Timer.After(0.5, function()
            if ns.Merchant and ns.Merchant.Refresh then ns.Merchant.Refresh() end
        end)
        return
    end

    -- 回退: 直接放进出售框
    local maxStack = 1
    if type(GetItemInfo) == "function" then
        local _, _, _, _, _, _, _, ms = GetItemInfo(it.id)
        maxStack = tonumber(ms) or 1
    end
    local sellFrame = (maxStack > 1) and AHF.CommoditiesSellFrame or AHF.ItemSellFrame
    if not (sellFrame and type(sellFrame.SetItem) == "function") then
        ns.Print("|cffff9955客户端没有出售框接口|r")
        return
    end
    local okSet = pcall(sellFrame.SetItem, sellFrame, loc)
    if okSet then
        ns.Print("|cffe8c25a[上架]|r 已把物品放进出售框, 请填写价格后点「创建拍卖」")
        C_Timer.After(0.5, function()
            if ns.Merchant and ns.Merchant.Refresh then ns.Merchant.Refresh() end
        end)
    else
        ns.Print("|cffff9955放入出售框失败|r")
    end
end

function M.Show()
    local ok, f = pcall(Build)
    if not ok then
        ns.Print("|cffff5555背包窗口打不开:|r " .. tostring(f))
        return
    end
    f:Show()
    pcall(function() f:Raise() end)
end

function M.Hide()
    if frame then frame:Hide() end
end

function M.Toggle()
    if frame and frame:IsShown() then M.Hide() else M.Show() end
end

function M.Refresh()
    if frame and frame:IsShown() then Render() end
end
