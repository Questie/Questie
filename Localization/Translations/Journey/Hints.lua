---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local hintsLocales = {
    ["The Journey has been rebuilt! Click the Questie icon to take a look."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Reise wurde komplett neu gebaut! Klicke auf das Questie-Symbol, um sie dir anzusehen.", -- AI 🤖
        ["esES"] = "¡El Viaje se ha reconstruido! Haz clic en el icono de Questie para echarle un vistazo.", -- AI 🤖
        ["esMX"] = "¡El Viaje se ha reconstruido! Haz clic en el icono de Questie para echarle un vistazo.", -- AI 🤖
        ["frFR"] = "Le Voyage a été entièrement refait ! Clique sur l'icône de Questie pour y jeter un œil.", -- AI 🤖
        ["koKR"] = "여정이 새롭게 바뀌었습니다! Questie 아이콘을 클릭해 확인해 보세요.", -- AI 🤖
        ["ptBR"] = "A Viagem foi reconstruída! Clique no ícone do Questie para dar uma olhada.", -- AI 🤖
        ["ruRU"] = "Путешествие полностью переработано! Нажмите на значок Questie, чтобы посмотреть.", -- AI 🤖
        ["zhCN"] = "旅程已全面重做！点击 Questie 图标来看看吧。", -- AI 🤖
        ["zhTW"] = "冒險日記已全面重製！點擊 Questie 圖示來看看吧。", -- AI 🤖
    },
    ["Click + to open the overview and find quests, places or items."] = {
        ["enUS"] = true,
        ["deDE"] = "Klicke auf +, um die Übersicht zu öffnen und Quests, Orte oder Gegenstände zu finden.", -- AI 🤖
        ["esES"] = "Haz clic en + para abrir el resumen y encontrar misiones, lugares u objetos.", -- AI 🤖
        ["esMX"] = "Haz clic en + para abrir el resumen y encontrar misiones, lugares u objetos.", -- AI 🤖
        ["frFR"] = "Clique sur + pour ouvrir l'aperçu et trouver des quêtes, des lieux ou des objets.", -- AI 🤖
        ["koKR"] = "+를 클릭해 개요를 열고 퀘스트, 장소, 아이템을 찾아보세요.", -- AI 🤖
        ["ptBR"] = "Clique em + para abrir a visão geral e encontrar missões, lugares ou itens.", -- AI 🤖
        ["ruRU"] = "Нажмите +, чтобы открыть обзор и найти задания, места или предметы.", -- AI 🤖
        ["zhCN"] = "点击 + 打开总览，查找任务、地点或物品。", -- AI 🤖
        ["zhTW"] = "點擊 + 開啟總覽，尋找任務、地點或物品。", -- AI 🤖
    },
    ["Your current zone is always in the first tab."] = {
        ["enUS"] = true,
        ["deDE"] = "Deine aktuelle Zone ist immer im ersten Tab.", -- AI 🤖
        ["esES"] = "Tu zona actual siempre está en la primera pestaña.", -- AI 🤖
        ["esMX"] = "Tu zona actual siempre está en la primera pestaña.", -- AI 🤖
        ["frFR"] = "Ta zone actuelle est toujours dans le premier onglet.", -- AI 🤖
        ["koKR"] = "현재 지역은 항상 첫 번째 탭에 있습니다.", -- AI 🤖
        ["ptBR"] = "Sua zona atual está sempre na primeira aba.", -- AI 🤖
        ["ruRU"] = "Ваша текущая зона всегда на первой вкладке.", -- AI 🤖
        ["zhCN"] = "你当前所在的区域始终在第一个标签页。", -- AI 🤖
        ["zhTW"] = "你目前所在的區域一律在第一個分頁。", -- AI 🤖
    },
    ["Your History moved here."] = {
        ["enUS"] = true,
        ["deDE"] = "Dein Verlauf ist hierher umgezogen.", -- AI 🤖
        ["esES"] = "Tu historial se ha movido aquí.", -- AI 🤖
        ["esMX"] = "Tu historial se ha movido aquí.", -- AI 🤖
        ["frFR"] = "Ton historique a déménagé ici.", -- AI 🤖
        ["koKR"] = "기록이 여기로 옮겨졌습니다.", -- AI 🤖
        ["ptBR"] = "Seu histórico foi movido para cá.", -- AI 🤖
        ["ruRU"] = "Ваша история теперь здесь.", -- AI 🤖
        ["zhCN"] = "你的历史记录已移到这里。", -- AI 🤖
        ["zhTW"] = "你的歷史記錄已移到這裡。", -- AI 🤖
    },
}

for k, v in pairs(hintsLocales) do
    l10n.translations[k] = v
end
