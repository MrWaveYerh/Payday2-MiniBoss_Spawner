-- miniboss死亡追踪
Hooks:PreHook(CopDamage, "die", "MinibossSpawner_miniboss_deathtracker", function(self, attack_data)
    local unit_tags = self._unit:base():char_tweak().tags or {}
    
    -- 只处理原版miniboss
    if table.contains(unit_tags, "DS_BW_tag_miniboss") then
        -- 安全移除轮廓
        pcall(function()
            self._unit:contour():remove("generic_interactable_selected", true)
        end)
        
        if MinibossSpawner and MinibossSpawner.Miniboss_info.is_alive then
            MinibossSpawner.Miniboss_info.kill_counter = MinibossSpawner.Miniboss_info.kill_counter + 1
            
            -- 从boss_units列表中移除死亡的单位
            if MinibossSpawner.Miniboss_info.boss_units then
                for i, boss_unit in ipairs(MinibossSpawner.Miniboss_info.boss_units) do
                    if boss_unit == self._unit then
                        table.remove(MinibossSpawner.Miniboss_info.boss_units, i)
                        break
                    end
                end
            end
            
            -- 检查是否所有原版miniboss都已死亡
            if MinibossSpawner.Miniboss_info.kill_counter >= 2 then
                managers.chat:send_message(ChatManager.GAME, "System", "Miniboss defeated, damage resistance reduced back to normal.")
                MinibossSpawner.Miniboss_info.is_alive = false
                MinibossSpawner.Miniboss_info.kill_counter = 0
                
                -- 启动复活计时器
                MinibossSpawner:start_respawn_timer()
            else
                managers.chat:send_message(ChatManager.GAME, "System", "One miniboss down, one to go!")
            end
        end
    end
end)

-- 检查是否为BOSS单位
function CopDamage:is_miniboss()
    local unit_tags = self._unit:base():char_tweak().tags or {}
    return table.contains(unit_tags, "DS_BW_tag_miniboss") or table.contains(unit_tags, "DS_BW_tag_grenader")
end

-- 应用减伤效果（只对原版miniboss生效）
local orig_damage_bullet = CopDamage.damage_bullet
function CopDamage:damage_bullet(attack_data)
    if MinibossSpawner and MinibossSpawner.Miniboss_info.is_alive then
        -- 只对原版miniboss应用减伤
        local unit_tags = self._unit:base():char_tweak().tags or {}
        if table.contains(unit_tags, "DS_BW_tag_miniboss") then
            -- 应用20%减伤
            if attack_data.damage then
                attack_data.damage = attack_data.damage * (1 - MinibossSpawner.settings.damage_resistance)
            end
        end
    end
    
    return orig_damage_bullet(self, attack_data)
end

-- 对所有BOSS免疫爆炸伤害
local orig_damage_explosion = CopDamage.damage_explosion
function CopDamage:damage_explosion(attack_data)
    if self:is_miniboss() then
        -- BOSS免疫爆炸伤害
        return
    end
    
    return orig_damage_explosion(self, attack_data)
end
  
    return orig_damage_fire(self, attack_data)
end

-- 对其他伤害类型也应用减伤（只对原版miniboss生效）
local damage_types = {"damage_melee"}
for _, damage_type in ipairs(damage_types) do
    if CopDamage[damage_type] then
        local orig_func = CopDamage[damage_type]
        CopDamage[damage_type] = function(self, attack_data)
            if MinibossSpawner and MinibossSpawner.Miniboss_info.is_alive then
                local unit_tags = self._unit:base():char_tweak().tags or {}
                if table.contains(unit_tags, "DS_BW_tag_miniboss") then
                    if attack_data.damage then
                        attack_data.damage = attack_data.damage * (1 - MinibossSpawner.settings.damage_resistance)
                    end
                end
            end
            return orig_func(self, attack_data)
        end
    end
end