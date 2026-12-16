local dir = assert(app.current().entry:match("^(.*)/[^/]+$"))
local function use_english()
    local raw = file.getcontents("/sd/apps/settings.json")
    local codec = json or sjson
    if not raw or not codec then return false end
    local ok, settings = pcall(codec.decode, raw)
    if not ok or type(settings) ~= "table" then return false end
    local lang = settings.language or settings.locale or settings.lang or "zh"
    return lang ~= "" and lang:lower():sub(1, 2) ~= "zh"
end
local english = use_english()
local names = english and dofile(dir .. "/names_en.lua")
local birds, by_id, total_weight = {}, {}, 0
for id, name, weight in assert(file.getcontents(dir .. "/birds.csv")):gmatch("(%d+),([^,\r\n]+),(%d+)") do
    local bird = {id = id, name = names and names[id] or name, count = 0}
    total_weight = total_weight + tonumber(weight)
    bird.limit = total_weight
    birds[#birds + 1] = bird
    by_id[id] = bird
end
assert(#birds > 0, "Empty bird catalog")

local history_path = dir .. "/sightings.log"
local total, discovered = 0, 0
local function count_sighting(bird)
    if bird.count == 0 then discovered = discovered + 1 end
    bird.count = bird.count + 1
    total = total + 1
end

local history = file.open(history_path, "r")
if history then
    while true do
        local line = history:readline()
        if not line then break end
        local bird = by_id[line:match("^(%d+)%s*$")]
        if bird then count_sighting(bird) end
    end
    history:close()
end

local root = lv_scr_act()
lv_obj_clean(root)
local style = LV_PART_MAIN | LV_STATE_DEFAULT
lv_obj_set_style_bg_color(root, 0x000000, style)
lv_obj_set_style_bg_opa(root, 255, style)
local font = assert(lv_font_load(dir .. "/birds-font.bin"))
local player = dofile(dir .. "/player.lua").new(root, dir)
local function label(parent, x, y, color)
    local obj = lv_label_create(parent)
    lv_label_set_text(obj, "")
    lv_obj_set_pos(obj, x, y)
    lv_obj_set_style_text_font(obj, font, style)
    lv_obj_set_style_text_color(obj, color, style)
    return obj
end
local caption = label(root, 8, 6, 0xffffff)
local panel = lv_obj_create(root)
lv_obj_set_size(panel, 320, 240)
lv_obj_set_pos(panel, 0, 0)
lv_obj_set_style_bg_color(panel, 0x111b17, style)
lv_obj_set_style_bg_opa(panel, 255, style)
lv_obj_set_style_pad_all(panel, 0, style)
lv_obj_set_style_radius(panel, 0, style)
lv_obj_set_style_border_width(panel, 0, style)
local heading = label(panel, 16, 8, 0xc7e9bc)
local entries = label(panel, 16, 43, 0xffffff)
lv_obj_set_style_text_line_space(entries, 8, style)
local footer = label(panel, 16, 207, 0xa2aea4)
lv_obj_add_flag(panel, LV_OBJ_FLAG_HIDDEN)

local current, caption_time, last_switch
local in_stats, page = false, 1
local page_size = 5
local pages = math.ceil(#birds / page_size)
local function show_stats()
    local lines = {}
    for i = (page-1)*page_size+1, math.min(#birds, page*page_size) do
        local b = birds[i]
        local prefix = english and "" or b.id .. "    "
        lines[#lines+1] = prefix .. (b.count == 0 and "???" or b.name .. "  ×" .. b.count)
    end
    lv_label_set_text(heading, string.format(english and "Birds %d/%d   Sightings %d" or "观鸟图鉴   %d/%d 种   %d 次", discovered, #birds, total))
    lv_label_set_text(entries, table.concat(lines, "\n"))
    lv_label_set_text(footer, string.format(english and "%d/%d  L/R: Page  Tilt back: Close" or "%d/%d    左右翻页    后倾返回", page, pages))
end

local function display(bird, caption_text)
    current = bird
    player:open(bird.id)
    lv_label_set_text(caption, caption_text)
    caption_time = millis()
end

local function encounter()
    local pick = math.random(total_weight)
    for _, bird in ipairs(birds) do
        if pick <= bird.limit then
            local fd = file.open(history_path, "a+")
            local saved = fd and fd:write(bird.id .. "\n")
            if fd then fd:close() end
            if saved then count_sighting(bird) end
            local detail
            if not saved then
                detail = english and "Save failed" or "记录保存失败"
            elseif bird.count == 1 then
                detail = english and "First sighting" or "首次遇见"
            else
                detail = english and "Sightings: " .. bird.count or "第" .. bird.count .. "次遇见"
            end
            display(bird, bird.name .. (english and "\n" or "  ") .. detail)
            return
        end
    end
end

local function gesture(direction, now)
    if direction == "forward" and not in_stats then
        in_stats, page = true, 1
        player:close()
        show_stats()
        lv_obj_clear_flag(panel, LV_OBJ_FLAG_HIDDEN)
    elseif direction == "back" and in_stats then
        in_stats = false
        lv_obj_add_flag(panel, LV_OBJ_FLAG_HIDDEN)
        display(current, current.name)
    elseif direction == "left" or direction == "right" then
        if in_stats then
            page = math.max(1, math.min(pages, page + (direction == "left" and -1 or 1)))
            show_stats()
        elseif not last_switch or ((now-last_switch) & 0x7fffffff) >= 10000 then
            last_switch = now
            encounter()
        end
    end
end

math.randomseed(millis())
local seen = {}
for _, bird in ipairs(birds) do
    if bird.count > 0 then seen[#seen+1] = bird end
end
if #seen == 0 then encounter() else
    local bird = seen[math.random(#seen)]
    display(bird, bird.name)
end

local pending, started, fired
app.on("imu", function(_, roll, pitch, _, _, _, now)
    local direction
    if math.max(math.abs(roll), math.abs(pitch)) >= 20 then
        if math.abs(roll) > math.abs(pitch) then
            direction = roll > 0 and "forward" or "back"
        else
            direction = pitch > 0 and "left" or "right"
        end
    end
    if direction ~= pending then
        pending, started, fired = direction, now, false
    elseif direction and not fired and ((now-started) & 0x7fffffff) >= 1000 then
        fired = true
        gesture(direction, now)
    end
end)
local timer = tmr.create()
local stopped = false
local PAD_SOURCE = "ble-main"
local PAD_SELECT, PAD_HOME = 4096, 32768
local function stop()
    if stopped then return end
    stopped = true
    timer:unregister()
    app.on("imu", nil)
    key.off(key.HOME)
    if controller and controller.on then controller.on(PAD_SOURCE, nil) end
    player:close()
    lv_obj_clean(root)
    lv_font_free(font)
end

local function leave()
    if stopped then return end
    stop()
    app.exit()
end

key.on(key.HOME, function(event)
    if event == key.SHORT then leave() end
end)
if controller and controller.on then
    controller.on(PAD_SOURCE, function(_, event)
        if (event.pressed & (PAD_SELECT | PAD_HOME)) ~= 0 then leave() end
    end)
end

timer:alarm(67, tmr.ALARM_AUTO, function()
    if stopped then return end
    if app.exiting() then stop(); return end
    player:step()
    if caption_time and ((millis()-caption_time) & 0x7fffffff) >= 5000 then
        lv_label_set_text(caption, "")
        caption_time = nil
    end
end)

