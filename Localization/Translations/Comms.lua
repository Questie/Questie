local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local commsLocales = {
    ["A Major patch for Questie exists!"] = {
        ["enUS"] = true,
        ["deDE"] = "Es gibt eine neue Major-Version von Questie!",
        ["esES"] = "¡Existe un parche importante para Questie!",
        ["esMX"] = "¡Existe un parche importante para Questie!",
        ["frFR"] = "Une mise à jour majeure pour Questie est disponible !",
        ["koKR"] = "퀘스티의 중요 업데이트가 존재합니다!",
        ["ptBR"] = "Existe uma atualização importante para o Questie!",
        ["ruRU"] = "Выпущено важное обновление Questie!",
        ["zhCN"] = "任务提示插件 Questie 已发布重要的更新版本！",
        ["zhTW"] = "任務位置提示插件 Questie 已有重要的更新版本！",
    },
    ["Please update as soon as possible!"] = {
        ["enUS"] = true,
        ["deDE"] = "Bitte update so bald wie möglich!",
        ["esES"] = "¡Por favor, actualiza lo antes posible!",
        ["esMX"] = "¡Por favor, actualiza lo antes posible!",
        ["frFR"] = "Veuillez mettre à jour dès que possible !",
        ["koKR"] = "최대한 빨리 업데이트를 해주세요",
        ["ptBR"] = "Por favor, atualize o mais rápido possível!",
        ["ruRU"] = "Пожалуйста, обновите как можно скорее!",
        ["zhCN"] = "请尽快更新！",
        ["zhTW"] = "請盡快更新！",
    },
    ["You have an outdated version of Questie!"] = {
        ["enUS"] = true,
        ["deDE"] = "Du hast eine veraltete Questie-Version!",
        ["esES"] = "¡Tienes una versión desactualizada de Questie!",
        ["esMX"] = "¡Tienes una versión desactualizada de Questie!",
        ["frFR"] = "Vous avez une version obsolète de Questie !",
        ["koKR"] = "오래된 퀘스티 버전을 사용 중입니다",
        ["ptBR"] = "Você tem uma versão desatualizada de Questie!",
        ["ruRU"] = "Вы используете устаревшую версию Questie!",
        ["zhCN"] = "你的任务提示插件 Questie 已经过期！",
        ["zhTW"] = "你的任務位置提示插件 Questie 已經過期！",
    },
    ["Please consider updating!"] = {
        ["enUS"] = true,
        ["deDE"] = "Bitte erwäge eine Aktualisierung",
        ["esES"] = "¡Por favor, considera actualizar!",
        ["esMX"] = "¡Por favor, considera actualizar!",
        ["frFR"] = "Veuillez envisager de mettre à jour !",
        ["koKR"] = "퀘스티 업데이트가 필요합니다",
        ["ptBR"] = "Por favor, considere atualizar!",
        ["ruRU"] = "Пожалуйста, рассмотрите возможность обновления!",
        ["zhCN"] = "请考虑更新插件！",
        ["zhTW"] = "請考慮更新插件！",
    },
    ["You have an incompatible QuestieComms message! Please update!"] = {
        ["enUS"] = true,
        ["deDE"] = "Du hast eine inkompatible QuestieComms-Nachricht! Bitte update!",
        ["esES"] = "¡Tienes un mensaje de QuestieComms incompatible! ¡Actualízalo!",
        ["esMX"] = "¡Tienes un mensaje de QuestieComms incompatible! ¡Actualízalo!",
        ["frFR"] = "Vous avez un message QuestieComms incompatible ! Veuillez mettre à jour !",
        ["koKR"] = "퀘스티 통신 오류! 퀘스티를 업데이트 해주세요",
        ["ptBR"] = "Você tem uma mensagem QuestieComms incompatível! Por favor, atualize!",
        ["ruRU"] = "Имеется несовместимое сообщение QuestieComms! Пожалуйста, обновите!",
        ["zhCN"] = "你有不兼容版本的 QuestieComms 信息！请更新插件！",
        ["zhTW"] = "你有不相容版本的 QuestieComms 訊息！請更新插件！",
    },
    ["  Yours: v"] = {
        ["enUS"] = true,
        ["deDE"] = "  Deine: v",
        ["esES"] = "  Tuyo: v",
        ["esMX"] = "  Tuyo: v",
        ["frFR"] = "  Le vôtre : v",
        ["koKR"] = "  당신의: v",
        ["ptBR"] = "  Seu: v",
        ["ruRU"] = "  Ваша версия: v",
        ["zhCN"] = "  你的: v",
        ["zhTW"] = "  你的: v",
    },
    ["has an incompatible Questie version, QuestieComms won't work!"] = {
        ["enUS"] = true,
        ["deDE"] = "hat eine inkompatible Questie-Version, QuestieComms wird nicht funktionieren!",
        ["esES"] = "tiene una versión de Questie incompatible, ¡QuestieComms no funcionará!",
        ["esMX"] = "tiene una versión de Questie incompatible, ¡QuestieComms no funcionará!",
        ["frFR"] = "a une version incompatible de Questie, QuestieComms ne fonctionnera pas !",
        ["koKR"] = "호환 되지 않는 퀘스티 버전입니다. 퀘스티와 통신이 안됩니다!",
        ["ptBR"] = "possui uma versão incompatível de Questie, o QuestieComms não funcionará!",
        ["ruRU"] = "имеет несовместимую версию Questie, QuestieComms работать не будет!",
        ["zhCN"] = "是不兼容版本的任务提示插件 Questie和 QuestieComms 无法使用！",
        ["zhTW"] = "是不相容版本的任務位置提示插件 Questie，QuestieComms 無法使用！",
    },
}

for k, v in pairs(commsLocales) do
    l10n.translations[k] = v
end
