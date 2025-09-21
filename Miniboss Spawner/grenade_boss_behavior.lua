if not _G.MinibossSpawner then
    return
end

-- 基于btg.lua的投掷逻辑
function MinibossSpawner:grenade_boss_throw_loop()
    if not Network:is_server() then
        return
    end
    
    if not self.Miniboss_info.grenade_boss_units or #self.Miniboss_info.grenade_boss_units == 0 then
        return
    end
    
    -- 遍历所有手雷BOSS
    for _, boss_unit in ipairs(self.Miniboss_info.grenade_boss_units) do
        if alive(boss_unit) then
            -- 检查BOSS类型并投掷相应手雷
            local boss_tags = boss_unit:base() and boss_unit:base():char_tweak() and boss_unit:base():char_tweak().tags or {}
            
            if table.contains(boss_tags, "DS_BW_tag_grenader_boom") then
                -- Boom_Grenader投掷爆炸手雷
                self:throw_grenade_for_boss(boss_unit, "rocket_ray_frag")
            elseif table.contains(boss_tags, "DS_BW_tag_grenader_molotov") then
                -- Molotovs_Grenader投掷燃烧瓶
                self:throw_grenade_for_boss(boss_unit, "molotov")
            end
        end
    end
    
    -- 设置下一次投掷时间 (0.5-2秒)
    local next_throw_delay = math.random(5, 20) / 10
    DelayedCalls:Add("MinibossSpawner_GrenadeThrowLoop", next_throw_delay, function()
        self:grenade_boss_throw_loop()
    end)
end

-- 基于btg.lua的投掷函数
function MinibossSpawner:throw_grenade_for_boss(boss_unit, grenade_type)
    if not alive(boss_unit) then
        return
    end
    
    -- 获取玩家位置
    local target_pos, player_name = self:get_random_player()
    if not target_pos then
        return
    end
    
    -- 检查BOSS是否可以投掷
    local can_throw, target_unit = self:can_boss_throw(boss_unit)
    if not can_throw then
        return
    end
    
    -- 播放投掷动画
    local mov_ext = boss_unit:movement()
    if mov_ext and mov_ext.play_redirect and mov_ext:play_redirect("throw_grenade") then
        managers.network:session():send_to_peers_synched("play_distance_interact_redirect", boss_unit, "throw_grenade")
    end
    
    -- 投掷手雷
    ProjectileBase.throw_projectile_npc(grenade_type, boss_unit:movement():m_com(), target_pos, boss_unit)
    
    -- 调试信息
    local boss_name = boss_unit:base()._custom_name or "Grenade Boss"
    --self:debug_message(boss_name .. " threw a " .. grenade_type)
end

-- 检查BOSS是否可以投掷（基于btg.lua的VWC_btg_Can_throw函数）
function MinibossSpawner:can_boss_throw(unit)
    if unit and alive(unit) then
        local attention_data = unit:brain() and unit:brain()._logic_data and unit:brain()._logic_data.attention_obj
        local target_unit = attention_data and attention_data.unit
        local target_verify = attention_data and attention_data.verified
        
        if target_unit and alive(target_unit) and target_verify then
            return true, target_unit
        else
            return false
        end
    end
    
    return false
end

-- 降低BOSS开枪欲望
Hooks:PostHook(CopBrain, "on_recovered", "MinibossSpawner_ReduceShootingDesire", function(self, attention, reason)
    local unit = self._unit
    if unit and unit:base() and unit:base():char_tweak() and unit:base():char_tweak().tags then
        local tags = unit:base():char_tweak().tags
        if table.contains(tags, "DS_BW_tag_grenader") then
            -- 降低 grenader boss 的开枪欲望
            if self._logic_data then
                self._logic_data.weapon_range_factor = 0.7 -- 减少70%的射击欲望
            end
        end
    end
end)