---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local autoLocales = {
    ["Automatically prevented learning %s because it would make %s unavailable."] = {
        ["enUS"] = true,
        ["deDE"] = "Das Erlernen von %s wurde automatisch verhindert, weil %s dadurch nicht mehr verfügbar wäre.", -- 🤖
        ["esES"] = "Se impidió automáticamente aprender %s porque eso haría que %s dejara de estar disponible.", -- 🤖
        ["esMX"] = "Se impidió automáticamente aprender %s porque eso haría que %s dejara de estar disponible.", -- 🤖
        ["frFR"] = "L’apprentissage de %s a été automatiquement empêché, car %s deviendrait indisponible.", -- 🤖
        ["koKR"] = "%s 습득으로 인해 %s 퀘스트를 이용할 수 없게 되므로 자동으로 학습을 막았습니다.", -- 🤖
        ["ptBR"] = "O aprendizado de %s foi impedido automaticamente porque isso tornaria %s indisponível.", -- 🤖
        ["ruRU"] = "Изучение «%s» автоматически предотвращено, поскольку задание «%s» станет недоступным.", -- 🤖
        ["zhCN"] = "已自动阻止学习%s，因为这会使%s无法接取。", -- 🤖
        ["zhTW"] = "已自動阻止學習%s，因為這會使%s無法接取。", -- 🤖
    },
    ["Complete %s to unlock %s before turning in %s."] = {
        ["enUS"] = true,
        ["deDE"] = "Schließe %s ab, um %s freizuschalten, bevor du %s abgibst.", -- 🤖
        ["esES"] = "Completa %s para desbloquear %s antes de entregar %s.", -- 🤖
        ["esMX"] = "Completa %s para desbloquear %s antes de entregar %s.", -- 🤖
        ["frFR"] = "Terminez %s pour débloquer %s avant de remettre %s.", -- 🤖
        ["koKR"] = "%s 퀘스트를 완료하여 %s 퀘스트를 잠금 해제한 후 %s 퀘스트를 제출하세요.", -- 🤖
        ["ptBR"] = "Conclua %s para liberar %s antes de entregar %s.", -- 🤖
        ["ruRU"] = "Завершите %s, чтобы открыть задание %s, прежде чем сдавать %s.", -- 🤖
        ["zhCN"] = "请完成%s以解锁%s，然后再交付%s。", -- 🤖
        ["zhTW"] = "請完成%s以解鎖%s，然後再交回%s。", -- 🤖
    },
    ["One option before turning in %s is to complete %s to unlock %s."] = {
        ["enUS"] = true,
        ["deDE"] = "Eine Option vor der Abgabe von %s ist, %s abzuschließen, um %s freizuschalten.", -- 🤖
        ["esES"] = "Una opción antes de entregar %s es completar %s para desbloquear %s.", -- 🤖
        ["esMX"] = "Una opción antes de entregar %s es completar %s para desbloquear %s.", -- 🤖
        ["frFR"] = "Une option avant de remettre %s consiste à terminer %s pour débloquer %s.", -- 🤖
        ["koKR"] = "%s 퀘스트를 제출하기 전에 %s 퀘스트를 완료하여 %s 퀘스트를 잠금 해제하는 방법도 있습니다.", -- 🤖
        ["ptBR"] = "Uma opção antes de entregar %s é concluir %s para liberar %s.", -- 🤖
        ["ruRU"] = "Перед сдачей %s можно завершить %s, чтобы открыть задание %s.", -- 🤖
        ["zhCN"] = "交付%s前，可以先完成%s以解锁%s。", -- 🤖
        ["zhTW"] = "交回%s前，可以先完成%s以解鎖%s。", -- 🤖
    },
    ["Automatically prevented turning in quest %s because it would close these quest routes: %s."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Abgabe von Quest %s wurde automatisch verhindert, weil dadurch diese Quest-Routen geschlossen würden: %s.", -- 🤖
        ["esES"] = "Se impidió entregar automáticamente la misión %s porque cerraría estas rutas de misiones: %s.", -- 🤖
        ["esMX"] = "Se impidió entregar automáticamente la misión %s porque cerraría estas rutas de misiones: %s.", -- 🤖
        ["frFR"] = "La remise de la quête %s a été automatiquement empêchée, car elle fermerait ces parcours de quêtes : %s.", -- 🤖
        ["koKR"] = "%s 퀘스트를 완료하면 다음 퀘스트 경로가 차단되므로 자동으로 제출을 막았습니다: %s.", -- 🤖
        ["ptBR"] = "A entrega da missão %s foi impedida automaticamente porque fecharia estas rotas de missões: %s.", -- 🤖
        ["ruRU"] = "Автоматическая сдача задания %s предотвращена, поскольку она закроет следующие цепочки заданий: %s.", -- 🤖
        ["zhCN"] = "已自动阻止交付任务%s，因为这会关闭以下任务路线：%s。", -- 🤖
        ["zhTW"] = "已自動阻止交回任務%s，因為這會關閉以下任務路線：%s。", -- 🤖
    },
    ["Abandon %s first to reopen these quest routes: %s."] = {
        ["enUS"] = true,
        ["deDE"] = "Gib %s zuerst auf, um diese Quest-Routen wieder zu öffnen: %s.", -- 🤖
        ["esES"] = "Abandona primero %s para volver a abrir estas rutas de misiones: %s.", -- 🤖
        ["esMX"] = "Abandona primero %s para volver a abrir estas rutas de misiones: %s.", -- 🤖
        ["frFR"] = "Abandonnez d’abord %s pour rouvrir ces parcours de quêtes : %s.", -- 🤖
        ["koKR"] = "다음 퀘스트 경로를 다시 열려면 먼저 %s 퀘스트를 포기하세요: %s.", -- 🤖
        ["ptBR"] = "Abandone %s primeiro para reabrir estas rotas de missões: %s.", -- 🤖
        ["ruRU"] = "Сначала откажитесь от задания %s, чтобы снова открыть следующие цепочки заданий: %s.", -- 🤖
        ["zhCN"] = "请先放弃%s，以重新开启以下任务路线：%s。", -- 🤖
        ["zhTW"] = "請先放棄%s，以重新開啟以下任務路線：%s。", -- 🤖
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
