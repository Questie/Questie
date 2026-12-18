local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local minimapIconLocales = {
    ["Error"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Warning"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Information"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["QuestieDB is running in Source mode."] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Client: %s (build %s, %s)"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Interface: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Project: %s (%s)"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Questie expansion: %s (%s)"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Season: %s (%s), active: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Region: %s (%s), locale: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Client flags: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Realm flags: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Region flags: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["QuestieDB Source load information."] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Provider version: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Data expansion: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Read mode: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Provider contracts: %s to %s; Questie requires %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Client diagnostics unavailable: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Provider diagnostics unavailable: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Questie could not start: %s"] = { -- Debug message, do not translate
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = true,
        ["esMX"] = true,
        ["frFR"] = true,
        ["koKR"] = true,
        ["ptBR"] = true,
        ["ruRU"] = true,
        ["zhCN"] = true,
        ["zhTW"] = true,
    },
    ["Update Questie and QuestieDB, then reload the UI."] = {
        ["enUS"] = true,
        ["deDE"] = "Aktualisiere Questie und QuestieDB und lade dann das Interface neu.",
        ["esES"] = "Actualiza Questie y QuestieDB y luego reinicia la IU.",
        ["esMX"] = "Actualiza Questie y QuestieDB y luego recarga la IU.",
        ["frFR"] = "Mettez à jour Questie et QuestieDB, puis rechargez l'interface.",
        ["koKR"] = false,
        ["ptBR"] = "Atualize o Questie e o QuestieDB e depois recarregue a IU.",
        ["ruRU"] = "Обновите Questie и QuestieDB, затем перезагрузите интерфейс.",
        ["zhCN"] = "请更新 Questie 和 QuestieDB，然后重新加载UI。",
        ["zhTW"] = "請更新 Questie 和 QuestieDB，然後重新載入介面。",
    },
    ["Reload the UI. If the problem persists, report this error."] = {
        ["enUS"] = true,
        ["deDE"] = "Lade das Interface neu. Wenn das Problem weiterhin besteht, melde bitte diesen Fehler.",
        ["esES"] = "Reinicia la IU. Si el problema persiste, informa de este error.",
        ["esMX"] = "Recarga la IU. Si el problema persiste, informa de este error.",
        ["frFR"] = "Rechargez l'interface. Si le problème persiste, veuillez signaler cette erreur.",
        ["koKR"] = false,
        ["ptBR"] = "Recarregue a IU. Se o problema persistir, informe este erro.",
        ["ruRU"] = "Перезагрузите интерфейс. Если проблема не исчезнет, сообщите об этой ошибке.",
        ["zhCN"] = "请重新加载UI。如果问题仍然存在，请报告此错误。",
        ["zhTW"] = "請重新載入介面。如果問題仍然存在，請回報此錯誤。",
    },
    ["Toggle Menu"] = {
        ["enUS"] = true,
        ["deDE"] = "Menü zeigen/verstecken",
        ["esES"] = "Mostrar menú",
        ["esMX"] = "Mostrar menú",
        ["frFR"] = "Afficher le menu",
        ["koKR"] = "메뉴 표시",
        ["ptBR"] = "Mostrar menu",
        ["ruRU"] = "Открыть меню",
        ["zhCN"] = "切换主菜单",
        ["zhTW"] = "顯示/隱藏選單",
    },
    ["Toggle My Journey"] = {
        ["enUS"] = true,
        ["deDE"] = "Meine Reise zeigen/verstecken",
        ["esES"] = "Mostrar mi viaje",
        ["esMX"] = "Mostrar mi viaje",
        ["frFR"] = "Afficher mon voyage",
        ["koKR"] = "나의 여정 창 열기",
        ["ptBR"] = "Mostrar minha viagem",
        ["ruRU"] = "Открыть Путешествие",
        ["zhCN"] = "显示/隐藏我的旅程",
        ["zhTW"] = "顯示/隱藏我的冒險日記",
    },
    ["Hide Minimap Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Minimap-Icons verstecken", -- AI 🤖
        ["esES"] = "Ocultar iconos del minimapa", -- AI 🤖
        ["esMX"] = "Ocultar iconos del minimapa", -- AI 🤖
        ["frFR"] = "Cacher les icônes de la minicarte", -- AI 🤖
        ["koKR"] = "미니맵 아이콘 숨기기", -- AI 🤖
        ["ptBR"] = "Ocultar ícones do minimapa", -- AI 🤖
        ["ruRU"] = "Скрыть значки на миникарте", -- AI 🤖
        ["zhCN"] = "隐藏小地图图标", -- AI 🤖
        ["zhTW"] = "隱藏小地圖圖示", -- AI 🤖
    },
    ["Show Minimap Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Minimap-Icons anzeigen", -- AI 🤖
        ["esES"] = "Mostrar iconos del minimapa", -- AI 🤖
        ["esMX"] = "Mostrar iconos del minimapa", -- AI 🤖
        ["frFR"] = "Afficher les icônes de la minicarte", -- AI 🤖
        ["koKR"] = "미니맵 아이콘 표시", -- AI 🤖
        ["ptBR"] = "Mostrar ícones do minimapa", -- AI 🤖
        ["ruRU"] = "Показать значки на миникарте", -- AI 🤖
        ["zhCN"] = "显示小地图图标", -- AI 🤖
        ["zhTW"] = "顯示小地圖圖示", -- AI 🤖
    },
    ["Reload Questie"] = {
        ["enUS"] = true,
        ["deDE"] = "Questie neu laden",
        ["esES"] = "Recargar Questie",
        ["esMX"] = "Recargar Questie",
        ["frFR"] = "Recharger Questie",
        ["koKR"] = "Questie 리로드",
        ["ptBR"] = "Recarregar Questie",
        ["ruRU"] = "Перезагрузить Questie",
        ["zhCN"] = "重新载入Questie",
        ["zhTW"] = "重新載入任務位置提示",
    },
    ["Available Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Verfügbare Quests",
        ["esES"] = "Misión disponible",
        ["esMX"] = "Misión disponible",
        ["frFR"] = "Quêtes disponibles",
        ["koKR"] = "수행 가능한 퀘스트",
        ["ptBR"] = "Missões disponiveis",
        ["ruRU"] = "Доступные задания",
        ["zhCN"] = "可接的任务",
        ["zhTW"] = "可接的任務",
    },
    ["Trivial Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Niedrigstufige Quests",
        ["esES"] = "Misión trivial",
        ["esMX"] = "Misión trivial",
        ["frFR"] = "Quêtes de bas niveau",
        ["koKR"] = "기타 퀘스트",
        ["ptBR"] = "Missões triviais",
        ["ruRU"] = "Простые задания",
        ["zhCN"] = "低等级任务",
        ["zhTW"] = "低等級任務",
    },
    ["Questie will open after combat ends."] = {
        ["enUS"] = true,
        ["deDE"] = "Questie öffnet sich nach dem Kampf.",
        ["esES"] = "Questie se abrirá cuando estés fuera de combate.",
        ["esMX"] = "Questie se abrirá cuando estés fuera de combate.",
        ["frFR"] = "La quête s'ouvrira après la fin du combat.",
        ["koKR"] = "전투 종료 후 퀘스티가 열립니다",
        ["ptBR"] = "Questie será aberta após o término do combate.",
        ["ruRU"] = "Questie откроется по завершении боя.",
        ["zhCN"] = "Questie 会在战斗结束后打开",
        ["zhTW"] = "Questie 會在戰鬥結束後開啟",
    },
    ["QuestieTrace started"] = {
        ["enUS"] = true,
        ["deDE"] = "QuestieTrace gestartet", -- 🤖
        ["esES"] = "QuestieTrace iniciado", -- 🤖
        ["esMX"] = "QuestieTrace iniciado", -- 🤖
        ["frFR"] = "QuestieTrace démarré", -- 🤖
        ["koKR"] = "QuestieTrace 시작됨", -- 🤖
        ["ptBR"] = "QuestieTrace iniciado", -- 🤖
        ["ruRU"] = "QuestieTrace запущен", -- 🤖
        ["zhCN"] = "QuestieTrace 已开始", -- 🤖
        ["zhTW"] = "QuestieTrace 已開始", -- 🤖
    },
    ["QuestieTrace stopped"] = {
        ["enUS"] = true,
        ["deDE"] = "QuestieTrace gestoppt", -- 🤖
        ["esES"] = "QuestieTrace detenido", -- 🤖
        ["esMX"] = "QuestieTrace detenido", -- 🤖
        ["frFR"] = "QuestieTrace arrêté", -- 🤖
        ["koKR"] = "QuestieTrace 중지됨", -- 🤖
        ["ptBR"] = "QuestieTrace interrompido", -- 🤖
        ["ruRU"] = "QuestieTrace остановлен", -- 🤖
        ["zhCN"] = "QuestieTrace 已停止", -- 🤖
        ["zhTW"] = "QuestieTrace 已停止", -- 🤖
    },
}

for k, v in pairs(minimapIconLocales) do
    l10n.translations[k] = v
end
