-- 检查miniboss是否存在
Hooks:PostHook(GroupAIStateBase, "update", "MinibossSpawner_check_boss_exists", function(self, t, dt)
    if not MinibossSpawner or not MinibossSpawner.Miniboss_info.is_alive then
        return
    end
    
    -- if boss unit was not found while its supposed to be active, pop a message and update vars related to them.
    -- could happen during mission scripts that kill all enemies, for example beneeath the mountatin after going up the elevator zip line
    if MinibossSpawner.Miniboss_info.is_alive then
        local is_boss_unit_found = false
        for u_key, u_data in pairs(managers.enemy:all_enemies()) do
            if u_data.unit:base():char_tweak().tags and table.contains(u_data.unit:base():char_tweak().tags, "DS_BW_tag_miniboss") then
                is_boss_unit_found = true
            end
        end
        if not is_boss_unit_found then
            MinibossSpawner.Miniboss_info.is_alive = false
            MinibossSpawner.Miniboss_info.kill_counter = 0
            if not MinibossSpawner.end_stats_header_printed then -- if bosses dissapear but we are at the game over screen, dont send messages
                managers.chat:send_message(ChatManager.GAME, "System", "Miniboss is gone, enemy damage resistance reduced back to normal.")
            end
        end
    end
end)

-- 更新剧本值
local orig_drama = GroupAIStateBase._add_drama
function GroupAIStateBase:_add_drama(amount)
    -- 跟踪信息
    if MinibossSpawner then
        MinibossSpawner.Assault_info = MinibossSpawner.Assault_info or {}
        MinibossSpawner.Assault_info.number = self._assault_number
        MinibossSpawner.Assault_info.phase = (self._task_data and self._task_data.assault and self._task_data.assault.phase) or "unknown"
        MinibossSpawner.Assault_info.is_infinite = self._hunt_mode
        
        -- 防止剧本值过高跳过预期阶段
        if MinibossSpawner.DS_difficultycheck and Global.level_data and Global.level_data.level_id == "nmh" then
            -- No Mercy特殊处理
            if self._assault_number <= 1 then
                if self._task_data and self._task_data.assault and self._task_data.assault.phase == "anticipation" and self._drama_data.amount ~= 0.999 then
                    self._drama_data.amount = 0.999
                    amount = 0
                elseif self._task_data and self._task_data.assault and self._task_data.assault.phase == "fade" and self._drama_data.amount ~= 0.01 then
                    self._drama_data.amount = 0.01
                    amount = 0
                end
            else
                if self._drama_data.amount + amount ~= 0.9 then
                    self._drama_data.amount = 0.9
                    amount = 0
                end
            end
        elseif MinibossSpawner.DS_difficultycheck == true then
            if (not self._task_data.assault.phase or self._task_data.assault.phase == "anticipation") and self._assault_number == 0 then
                if self._drama_data.amount + amount ~= 0.99 then
                    self._drama_data.amount = 0.99
                    amount = 0
                end
            else
                if self._drama_data.amount + amount ~= 0.9 then
                    self._drama_data.amount = 0.9
                    amount = 0
                end
            end
        end
    end
    
    orig_drama(self, amount)
end