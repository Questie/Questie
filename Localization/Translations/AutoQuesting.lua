---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local autoLocales = {
    ["Complete %s to unlock %s before turning in %s."] = {
        ["enUS"] = true,
    },
    ["One option before turning in %s is to complete %s to unlock %s."] = {
        ["enUS"] = true,
    },
    ["Automatically prevented turning in quest %s because it would close these quest routes: %s."] = {
        ["enUS"] = true,
    },
    ["Abandon %s first to reopen these quest routes: %s."] = {
        ["enUS"] = true,
    },
    ["Automatically rejected quest shared by player."] = {
        ["enUS"] = true,
        ["deDE"] = "Von Spieler geteilte Quest wurde automatisch abgelehnt.",
        ["esES"] = "Se rechazó automáticamente la misión compartida por el jugador.",
        ["esMX"] = "Se rechazó automáticamente la misión compartida por el jugador.",
        ["frFR"] = "La quête partagée par le joueur a été rejetée automatiquement.",
        ["koKR"] = "플레이어로부터 공유받은 퀘스트를 자동으로 거절합니다.",
        ["ptBR"] = "Rejeitou-se automaticamente a missão compartilhada pelo jogador.",
        ["ruRU"] = "Задание, которым поделился другой игрок, автоматически отменено.",
        ["zhCN"] = "已自动拒绝玩家分享的任务",
        ["zhTW"] = "已自動拒絕玩家分享的任務",
    },
}

for k, v in pairs(autoLocales) do
    l10n.translations[k] = v
end
