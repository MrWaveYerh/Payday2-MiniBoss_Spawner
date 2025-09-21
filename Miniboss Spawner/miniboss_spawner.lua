if not _G.MinibossSpawner then
    _G.MinibossSpawner = {}
end

MinibossSpawner._mod_path = ModPath
MinibossSpawner.settings = {
    spawn_delay = 60, -- 第一次生成时间
    respawn_delay = 60,--后续生成间隔
    damage_resistance = 0.5
}

MinibossSpawner.Miniboss_info = {
    kill_counter = 0,
    appearances = 0,
    is_alive = false,
    spawn_locations = {},
    current_assault_number = 0,
    spawn_timer = 0,
    timer_active = false,
    boss_units = {}, -- 存储原版miniboss单位
    grenade_boss_units = {}, -- 存储新增的投掷手雷BOSS单位
    respawn_timer = 0,
    respawn_active = false
}

-- 发送调试消息
function MinibossSpawner:debug_message(message)
    managers.chat:send_message(ChatManager.GAME, "System", "[Miniboss]: " .. message)
end

-- 获取存活玩家
function MinibossSpawner:get_random_player()
    local alive_player_positions = {}
    
    for i = 1, 4 do
        local peer = managers.network and managers.network:session() and managers.network:session():peer(i)
        local unit = peer and peer:unit() or nil
        if unit and alive(unit) then
            table.insert(alive_player_positions, {
                id = i,
                pos = unit:position(),
                peer = peer
            })
        end
    end
    
    if #alive_player_positions == 0 then
        local safe_pos = Vector3(0, 0, 0)
        if managers.player:player_unit() then
            safe_pos = managers.player:player_unit():position()
        end
        return safe_pos, "Host", nil
    end
    
    local selected_index = math.random(#alive_player_positions)
    local selected_player = alive_player_positions[selected_index]
    return selected_player.pos, selected_player.peer:name(), selected_player.peer
end

-- 尝试生成miniboss
function MinibossSpawner:try_spawn_miniboss()
    if not Network:is_server() then
        return
    end
    
    local timer_manager = TimerManager:game()
    if not timer_manager then
        return
    end
    
    local current_time = timer_manager:time()
    
    -- 检查是否到达生成时间
    if not self.Miniboss_info.timer_active then
        return
    end
    
    if current_time < self.Miniboss_info.spawn_timer then
        return
    end
    
    -- 重置计时器
    self.Miniboss_info.timer_active = false
    
    -- 检查是否在突击阶段
    local GAIS = managers.groupai:state()
    if not GAIS or not GAIS._task_data or not GAIS._task_data.assault then
        return
    end
    
    local assault_phase = GAIS._task_data.assault.phase
    
    -- 允许在准备、build、sustain、fade阶段生成，但不包括anticipation和end阶段
    if assault_phase == "anticipation" or assault_phase == "end" then
        --self:debug_message("Not in allowed phase: " .. tostring(assault_phase))
        return
    end
    
    --self:debug_message("In allowed phase: " .. tostring(assault_phase) .. ", proceeding with spawn")
    
    -- 获取玩家位置
    local target_pos, player_name, player_peer = self:get_random_player()
    --self:debug_message("Selected player: " .. player_name)
    
    -- 生成miniboss
    local success = self:spawn_miniboss(target_pos, player_peer and player_peer:id() or 1)
    
    if success then
        local display_name = player_peer and player_peer:name() or player_name
        local message = string.format("Miniboss has appeared near %s! All enemies now have 50%% damage resistance.", display_name)
        managers.chat:send_message(ChatManager.GAME, managers.network.account:username() or "System", message)
        --self:debug_message("Miniboss spawned successfully")
    else
        --self:debug_message("Failed to spawn miniboss")
    end
end

-- 尝试复活miniboss
function MinibossSpawner:try_respawn_miniboss()
    if not Network:is_server() then
        return
    end
    
    local timer_manager = TimerManager:game()
    if not timer_manager then
        return
    end
    
    local current_time = timer_manager:time()
    
    -- 检查是否到达复活时间
    if not self.Miniboss_info.respawn_active then
        return
    end
    
    if current_time < self.Miniboss_info.respawn_timer then
        return
    end
    
    -- 重置复活计时器
    self.Miniboss_info.respawn_active = false
    
    -- 检查是否在突击阶段
    local GAIS = managers.groupai:state()
    if not GAIS or not GAIS._task_data or not GAIS._task_data.assault then
        return
    end
    
    local assault_phase = GAIS._task_data.assault.phase
    
    -- 允许在准备、build、sustain、fade阶段生成，但不包括anticipation和end阶段
    if assault_phase == "anticipation" or assault_phase == "end" then
        --self:debug_message("Not in allowed phase for respawn: " .. tostring(assault_phase))
        return
    end
    
    --self:debug_message("In allowed phase for respawn: " .. tostring(assault_phase) .. ", proceeding with respawn")
    
    -- 获取玩家位置
    local target_pos, player_name, player_peer = self:get_random_player()
    --self:debug_message("Selected player for respawn: " .. player_name)
    
    -- 生成miniboss
    local success = self:spawn_miniboss(target_pos, player_peer and player_peer:id() or 1)
    
    if success then
        local display_name = player_peer and player_peer:name() or player_name
        local message = string.format("Miniboss has returned near %s! All enemies now have 50%% damage resistance.", display_name)
        managers.chat:send_message(ChatManager.GAME, managers.network.account:username() or "System", message)
        --self:debug_message("Miniboss respawned successfully")
    else
        --self:debug_message("Failed to respawn miniboss")
    end
end

-- 修改生成miniboss的具体逻辑
function MinibossSpawner:spawn_miniboss(target_pos, target_id)
    if not Network:is_server() then
        return false
    end
    
    if self.Miniboss_info.is_alive then
        --self:debug_message("Miniboss already alive")
        return false
    end
    
    -- 清空之前的miniboss单位
    self.Miniboss_info.boss_units = {}
    self.Miniboss_info.grenade_boss_units = {}
    
    -- 获取合适的生成点
    local boss_spawn_point = self:find_best_spawn_point(target_pos)
    if not boss_spawn_point then
        --self:debug_message("No valid spawn point found")
        return false
    end
    
    -- 生成miniboss单位
    local unit_str_original = Idstring("units/pd2_dlc_help/characters/ene_zeal_bulldozer_halloween/ene_zeal_bulldozer_halloween")
    local unit_str_boom = Idstring("units/pd2_dlc_gitgud/characters/ene_zeal_bulldozer_3/ene_zeal_bulldozer_3")
    local unit_str_molotov = Idstring("units/payday2/characters/ene_bulldozer_3/ene_bulldozer_3")
    
    local team = managers.groupai:state()._teams[tweak_data.levels:get_default_team_ID("combatant")]
    local highlight_str = "generic_interactable_selected"
    
    -- 生成偏移量
    local offset_distance = 200 -- 2米偏移
    local offsets = {
        Vector3(offset_distance, 0, 0),
        Vector3(-offset_distance, 0, 0),
        Vector3(0, offset_distance, 0),
        Vector3(0, -offset_distance, 0)
    }
    
    -- 生成第一个原版miniboss
    local spawned_boss_1 = self:safe_spawn_unit(unit_str_original, boss_spawn_point + offsets[1], Rotation(180 - (360 / 10) * 1, 0, 0))
    if not spawned_boss_1 or not alive(spawned_boss_1) then
        --self:debug_message("Failed to spawn first miniboss")
        return false
    end
    
    -- 设置队伍和AI
    pcall(function()
        spawned_boss_1:movement():set_team(team)
        spawned_boss_1:brain():set_logic("attack")
        spawned_boss_1:contour():add(highlight_str, true)
        
        -- 添加miniboss标签
        if spawned_boss_1:base() and spawned_boss_1:base():char_tweak() then
            spawned_boss_1:base():char_tweak().tags = spawned_boss_1:base():char_tweak().tags or {}
            table.insert(spawned_boss_1:base():char_tweak().tags, "DS_BW_tag_miniboss")
        end
    end)
    
    -- 生成第二个原版miniboss
    local spawned_boss_2 = self:safe_spawn_unit(unit_str_original, boss_spawn_point + offsets[2], Rotation(180 - (360 / 10) * 1, 0, 0))
    if spawned_boss_2 and alive(spawned_boss_2) then
        pcall(function()
            spawned_boss_2:movement():set_team(team)
            spawned_boss_2:brain():set_logic("attack")
            spawned_boss_2:contour():add(highlight_str, true)
            
            -- 添加miniboss标签
            if spawned_boss_2:base() and spawned_boss_2:base():char_tweak() then
                spawned_boss_2:base():char_tweak().tags = spawned_boss_2:base():char_tweak().tags or {}
                table.insert(spawned_boss_2:base():char_tweak().tags, "DS_BW_tag_miniboss")
            end
        end)
    end
    
    -- 生成Boom_Grenader
    local spawned_boss_3 = self:safe_spawn_unit(unit_str_boom, boss_spawn_point + offsets[3], Rotation(180 - (360 / 10) * 1, 0, 0))
    if spawned_boss_3 and alive(spawned_boss_3) then
        pcall(function()
            spawned_boss_3:movement():set_team(team)
            spawned_boss_3:brain():set_logic("attack")
            spawned_boss_3:contour():add(highlight_str, true)
            
            -- 添加grenader boss标签
            if spawned_boss_3:base() and spawned_boss_3:base():char_tweak() then
                spawned_boss_3:base():char_tweak().tags = spawned_boss_3:base():char_tweak().tags or {}
                table.insert(spawned_boss_3:base():char_tweak().tags, "DS_BW_tag_grenader")
                table.insert(spawned_boss_3:base():char_tweak().tags, "DS_BW_tag_grenader_boom")
            end
            
            -- 设置BOSS名称
            spawned_boss_3:base()._custom_name = "Boom_Grenader"
        end)
    end
    
    -- 生成Molotovs_Grenader
    local spawned_boss_4 = self:safe_spawn_unit(unit_str_molotov, boss_spawn_point + offsets[4], Rotation(180 - (360 / 10) * 1, 0, 0))
    if spawned_boss_4 and alive(spawned_boss_4) then
        pcall(function()
            spawned_boss_4:movement():set_team(team)
            spawned_boss_4:brain():set_logic("attack")
            spawned_boss_4:contour():add(highlight_str, true)
            
            -- 添加grenader boss标签
            if spawned_boss_4:base() and spawned_boss_4:base():char_tweak() then
                spawned_boss_4:base():char_tweak().tags = spawned_boss_4:base():char_tweak().tags or {}
                table.insert(spawned_boss_4:base():char_tweak().tags, "DS_BW_tag_grenader")
                table.insert(spawned_boss_4:base():char_tweak().tags, "DS_BW_tag_grenader_molotov")
            end
            
            -- 设置BOSS名称
            spawned_boss_4:base()._custom_name = "Molotovs_Grenader"
        end)
    end
    
    -- 存储miniboss单位
    table.insert(self.Miniboss_info.boss_units, spawned_boss_1)
    if spawned_boss_2 then table.insert(self.Miniboss_info.boss_units, spawned_boss_2) end
    if spawned_boss_3 then table.insert(self.Miniboss_info.grenade_boss_units, spawned_boss_3) end
    if spawned_boss_4 then table.insert(self.Miniboss_info.grenade_boss_units, spawned_boss_4) end
    
    -- 设置AI目标
    self:set_boss_objective(spawned_boss_1, target_pos)
    if spawned_boss_2 then self:set_boss_objective(spawned_boss_2, target_pos) end
    if spawned_boss_3 then self:set_boss_objective(spawned_boss_3, target_pos) end
    if spawned_boss_4 then self:set_boss_objective(spawned_boss_4, target_pos) end
    
    -- 更新状态
    self.Miniboss_info.is_alive = true
    self.Miniboss_info.kill_counter = 0
    self.Miniboss_info.appearances = self.Miniboss_info.appearances + 1
    
    -- 启动AI更新循环
    self:start_boss_ai_update(target_id)
    
    -- 启动手雷投掷循环
    self:start_grenade_boss_behavior()
    
    --self:debug_message("Four minibosses spawned successfully")
    return true
end

-- 新增函数：启动手雷BOSS行为
function MinibossSpawner:start_grenade_boss_behavior()
    if not self.Miniboss_info.grenade_boss_units or #self.Miniboss_info.grenade_boss_units == 0 then
        return
    end
    
    -- 0.5-2秒后开始投掷手雷
    local delay = math.random(5, 20) / 10 -- 0.5-2秒
    DelayedCalls:Add("MinibossSpawner_StartGrenadeBehavior", delay, function()
        self:grenade_boss_throw_loop()
    end)
end
-- 设置miniboss的AI目标
function MinibossSpawner:set_boss_objective(boss_unit, target_pos)
    if not alive(boss_unit) then
        return
    end
    
    local tracker = managers.navigation:create_nav_tracker(target_pos)
    if not tracker then
        return
    end
    
    local fin_attack_pos = mvector3.copy(tracker:lost() and tracker:field_position() or tracker:position())
    managers.navigation:destroy_nav_tracker(tracker)
    
    local objective = {
        type = "free",
        haste = "run",
        pose = "stand",
        nav_seg = managers.navigation:get_nav_seg_from_pos(fin_attack_pos, true),
        pos = mvector3.copy(fin_attack_pos),
        forced = true,
        important = true
    }
    
    pcall(function()
        boss_unit:brain():set_objective(objective)
    end)
end

-- 启动AI更新循环
function MinibossSpawner:start_boss_ai_update(target_id)
    if not self.Miniboss_info.is_alive then
        return
    end
    
    -- 更新所有miniboss的AI目标
    for _, boss_unit in ipairs(self.Miniboss_info.boss_units) do
        if alive(boss_unit) then
            local target_pos = self:get_target_position(target_id)
            if target_pos then
                self:set_boss_objective(boss_unit, target_pos)
            end
        end
    end
    
    -- 10秒后再次更新
    DelayedCalls:Add("MinibossSpawner_UpdateBossAI", 10, function()
        self:start_boss_ai_update(target_id)
    end)
end

-- 获取目标位置
function MinibossSpawner:get_target_position(target_id)
    if target_id == 1 and managers.player and managers.player:player_unit() and alive(managers.player:player_unit()) then
        return managers.player:player_unit():position()
    else
        local peer = managers.network and managers.network:session() and managers.network:session():peer(target_id)
        local unit = peer and peer:unit() or nil
        if unit and alive(unit) then
            return unit:position()
        end
    end
    
    -- 备用方案：获取第一个存活玩家的位置
    for i = 1, 4 do
        local peer = managers.network and managers.network:session() and managers.network:session():peer(i)
        local unit = peer and peer:unit() or nil
        if unit and alive(unit) then
            return unit:position()
        end
    end
    
    return nil
end

-- 安全生成单位函数，避免崩溃
function MinibossSpawner:safe_spawn_unit(unit_name, position, rotation)
    local success, result = pcall(function()
        return World:spawn_unit(unit_name, position, rotation)
    end)
    
    if success then
        return result
    else
        log("[MinibossSpawner] Error spawning unit: " .. tostring(result))
        return nil
    end
end

-- 查找最佳生成点 - 使用原版MOD的逻辑
function MinibossSpawner:find_best_spawn_point(target_pos)
    -- 获取所有刷怪点
    local all_spawn_points = self:get_all_spawn_points()
    if #all_spawn_points == 0 then
        --self:debug_message("No spawn points found")
        return nil
    end
    
    -- 找到距离目标位置最近的刷怪点
    local closest_point = nil
    local closest_distance = math.huge
    
    for _, point in ipairs(all_spawn_points) do
        local distance = mvector3.distance(target_pos, point)
        if distance < closest_distance then
            closest_distance = distance
            closest_point = point
        end
    end
    
    if closest_point then
        --self:debug_message("Found closest spawn point at distance: " .. tostring(math.floor(closest_distance)))
        return closest_point
    end
    
    return nil
end

-- 获取所有刷怪点
function MinibossSpawner:get_all_spawn_points()
    local spawn_points = {}
    
    -- 尝试通过GroupAI获取刷怪点
    local groupai_state = managers.groupai and managers.groupai:state()
    if groupai_state and groupai_state.area_data then
        local all_areas = groupai_state:area_data()
        if all_areas then
            for _, area in pairs(all_areas) do
                if area.spawn_points then
                    for _, spawn_point in pairs(area.spawn_points) do
                        if spawn_point.pos then
                            table.insert(spawn_points, spawn_point.pos)
                        end
                    end
                end
            end
        end
    end
    
    -- 如果没有找到刷怪点，使用备用方案
    if #spawn_points == 0 then
        --self:debug_message("No spawn points found in area data, using fallback")
        
        -- 获取所有玩家位置
        local player_positions = {}
        for i = 1, 4 do
            local peer = managers.network and managers.network:session() and managers.network:session():peer(i)
            local unit = peer and peer:unit() or nil
            if unit and alive(unit) then
                table.insert(player_positions, unit:position())
            end
        end
        
        -- 如果没有玩家，使用默认位置
        if #player_positions == 0 then
            if managers.player and managers.player:player_unit() then
                table.insert(player_positions, managers.player:player_unit():position())
            else
                table.insert(player_positions, Vector3(0, 0, 0))
            end
        end
        
        -- 为每个玩家位置创建一些随机偏移的生成点
        for _, pos in ipairs(player_positions) do
            for i = 1, 3 do
                local offset_pos = Vector3(
                    pos.x + math.random(-1000, 1000),
                    pos.y + math.random(-1000, 1000),
                    pos.z
                )
                table.insert(spawn_points, offset_pos)
            end
        end
    end
    
    --self:debug_message("Found " .. #spawn_points .. " spawn points")
    return spawn_points
end

-- 启动复活计时器
function MinibossSpawner:start_respawn_timer()
    if not Network:is_server() then
        return
    end
    
    local timer_manager = TimerManager:game()
    if not timer_manager then
        return
    end
    
    local current_time = timer_manager:time()
    
    -- 设置复活计时器
    self.Miniboss_info.respawn_timer = current_time + self.settings.respawn_delay
    self.Miniboss_info.respawn_active = true
    
    --self:debug_message("Respawn timer started, will respawn in " .. self.settings.respawn_delay .. " seconds")
end

-- 取消复活计时器
function MinibossSpawner:cancel_respawn_timer()
    self.Miniboss_info.respawn_active = false
    --self:debug_message("Respawn timer canceled")
end

-- 初始化计时器
Hooks:Add("GameSetupUpdate", "MinibossSpawner_GameSetupUpdate", function(t, dt)
    if not Network:is_server() then
        return
    end
    
    if not managers.groupai or not managers.groupai:state() then
        return
    end
    
    if not TimerManager:game() then
        return
    end
    
    local GAIS = managers.groupai:state()
    if not GAIS._task_data or not GAIS._task_data.assault then
        return
    end
    
    local current_time = TimerManager:game():time()
    if not current_time then
        return
    end
    
    -- 检测突击开始
    if GAIS._task_data.assault.phase == "build" and GAIS._assault_number ~= MinibossSpawner.Miniboss_info.current_assault_number then
        -- 检查是否跳过第一波突袭
        local heists_without_1st_assault = {
            "branchbank", "rvd1", "rvd2", "nail", "hvh", "help", "firestarter_1", 
            "firestarter_2", "firestarter_3", "pex", "bph", "vit", "hox_1", "hox_2", 
            "framing_frame_2", "pines", "run", "man", "firestarter_3", "mad", "wwh"
        }
        
        local is_heist_without_1st_assault = false
        if Global.level_data and Global.level_data.level_id and table.contains(heists_without_1st_assault, Global.level_data.level_id) then
            is_heist_without_1st_assault = true
        end
        
        -- 跳过第一波突袭
        if GAIS._assault_number == 1 and is_heist_without_1st_assault then
            MinibossSpawner.Miniboss_info.current_assault_number = GAIS._assault_number
            --MinibossSpawner:debug_message("Skipping first assault on this heist")
            return
        end
        
        -- 设置计时器
        MinibossSpawner.Miniboss_info.current_assault_number = GAIS._assault_number
        MinibossSpawner.Miniboss_info.spawn_timer = current_time + MinibossSpawner.settings.spawn_delay
        MinibossSpawner.Miniboss_info.timer_active = true
        
        -- 取消任何活动的复活计时器
        MinibossSpawner:cancel_respawn_timer()
        
        -- 发送消息
        --managers.chat:send_message(ChatManager.GAME, "System", "Miniboss will spawn in " .. MinibossSpawner.settings.spawn_delay .. " seconds if assault continues.")
        --MinibossSpawner:debug_message("Timer set for assault " .. GAIS._assault_number .. ", will spawn in " .. MinibossSpawner.settings.spawn_delay .. "s")
    end
    
    -- 尝试生成miniboss
    MinibossSpawner:try_spawn_miniboss()
    
    -- 尝试复活miniboss
    MinibossSpawner:try_respawn_miniboss()
    
    -- 检查突击是否结束，如果结束则取消所有计时器
    if GAIS._task_data.assault.phase == "end" then
        if MinibossSpawner.Miniboss_info.timer_active then
            MinibossSpawner.Miniboss_info.timer_active = false
            --MinibossSpawner:debug_message("Assault ended, canceling spawn timer")
        end
        
        if MinibossSpawner.Miniboss_info.respawn_active then
            MinibossSpawner:cancel_respawn_timer()
            --MinibossSpawner:debug_message("Assault ended, canceling respawn timer")
        end
    end
end)