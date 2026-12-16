local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local soundsOptionsLocales = {
    ["Sounds"] = {
        ["enUS"] = true,
        ["deDE"] = true,
        ["esES"] = "Sonidos",
        ["esMX"] = "Sonidos",
        ["frFR"] = "Sons",
        ["koKR"] = "사운드",
        ["ptBR"] = "Sons",
        ["ruRU"] = "Звуки",
        ["zhCN"] = "音效",
        ["zhTW"] = "音效",
    },
    ["Load custom sounds"] = {
        ["enUS"] = true,
        ["deDE"] = "Custom Sounds laden",
        ["esES"] = "Cargar sonidos personalizados",
        ["esMX"] = "Cargar sonidos personalizados",
        ["frFR"] = "Charger les sons personnalisés",
        ["koKR"] = "사용자 지정 사운드 불러오기",
        ["ptBR"] = "Carregar sons personalizados",
        ["ruRU"] = "Пользовательские звуки",
        ["zhCN"] = "加载自定义声音",
        ["zhTW"] = "載入自訂音效",
    },
    ["If checked, sounds added through LibSharedMedia are loaded."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, werden Custom Sounds geladen, die über LibSharedMedia hinzugefügt wurden.",
        ["esES"] = "Si está seleccionado, los sonidos añadidos a través de LibSharedMedia estarán cargados.",
        ["esMX"] = "Si está seleccionado, los sonidos añadidos a través de LibSharedMedia estarán cargados.",
        ["frFR"] = "Si cette option est cochée, les sons du LibSharedMedia sont chargés.",
        ["koKR"] = "이 옵션을 선택하면 LibSharedMedia를 통해 추가된 사운드가 로드됩니다.",
        ["ptBR"] = "Se marcado, os sons adicionados através do LibSharedMedia são carregados.",
        ["ruRU"] = "Когда включено, загружаются звуки, добавленные через LibSharedMedia",
        ["zhCN"] = "启用时，通过 LibSharedMedia 添加的声音将会被加载",
        ["zhTW"] = "啟用時，會載入透過 LibSharedMedia 加入的音效",
    },
    ["Play a short sound when completing a quest when it is ready to turn in."] = {
        ["enUS"] = true,
        ["deDE"] = "Spielt einen kurzen Ton, wenn eine Quest fertig ist und abgegeben werden kann.",
        ["esES"] = "Reproduce un sonido corto al completar una misión.",
        ["esMX"] = "Reproduce un sonido corto al completar una misión.",
        ["frFR"] = "Jouer un court son lorsqu'une quête est terminée.",
        ["koKR"] = "퀘스트가 완료되어 제출할 준비가 되었을 때 짧은 사운드를 재생합니다.",
        ["ptBR"] = "Reproduz um som curto ao concluir uma missão.",
        ["ruRU"] = "Воспроизводить короткий звук при выполнении задания, обозначая готовность его сдачи",
        ["zhCN"] = "完成任务可以交付的时候播放音效",
        ["zhTW"] = "完成任務可以交付的時候播放音效",
    },
    ["Quest objective completed"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest-Ziel abgeschlossen",
        ["esES"] = "Objetivo de misión completado",
        ["esMX"] = "Objetivo de misión completado",
        ["frFR"] = "Objectif de quête terminé",
        ["koKR"] = "퀘스트 목표 완료",
        ["ptBR"] = "Objetivo de missão concluído",
        ["ruRU"] = "Цель задания выполнена",
        ["zhCN"] = "任务目标已完成",
        ["zhTW"] = "任務目標已完成",
    },
    ["Play a short sound when completing a quest objective."] = {
        ["enUS"] = true,
        ["deDE"] = "Spielt einen kurzen Ton, wenn ein Quest-Ziel abgeschlossen ist.",
        ["esES"] = "Reproduce un sonido corto al completar un objetivo de misión.",
        ["esMX"] = "Reproduce un sonido corto al completar un objetivo de misión.",
        ["frFR"] = "Jouer un court son lorsqu'un objectif de quête est terminé.",
        ["koKR"] = "퀘스트 목표 완료 시 짧은 사운드를 재생합니다.",
        ["ptBR"] = "Reproduz um som curto ao concluir um objetivo de missão.",
        ["ruRU"] = "Воспроизводить короткий звук при выполнении цели задания",
        ["zhCN"] = "完成任务目标时播放短音效",
        ["zhTW"] = "完成任務目標時播放短音效",
    },
    ["Quest Complete Sound Selection"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest abgeschlossen",
        ["esES"] = "Sonido al completar misión",
        ["esMX"] = "Sonido al completar misión",
        ["frFR"] = "Son de terminaison de quête",
        ["koKR"] = "퀘스트 완료 사운드 선택",
        ["ptBR"] = "Som ao concluir missão",
        ["ruRU"] = "Выбор звука",
        ["zhCN"] = "选择任务完成音效",
        ["zhTW"] = "選擇任務完成音效",
    },
    ["The sound you hear when a quest is completed"] = {
        ["enUS"] = true,
        ["deDE"] = "Der Ton, der abgespielt wird, wenn eine Quest abgeschlossen ist.",
        ["esES"] = "El sonido cuando se completa una misión.",
        ["esMX"] = "El sonido cuando se completa una misión.",
        ["frFR"] = "Le son que vous entendez lorsque qu'une quête est terminée.",
        ["koKR"] = "퀘스트가 완료되었을 때 재생되는 사운드",
        ["ptBR"] = "O som quando uma missão é concluída.",
        ["ruRU"] = "Звук при выполнении задания",
        ["zhCN"] = "任务完成时听到的音效",
        ["zhTW"] = "任務完成時聽到的音效",
    },
    ["Objective Complete Sound Selection"] = {
        ["enUS"] = true,
        ["deDE"] = "Ton für Quest-Ziel abgeschlossen",
        ["esES"] = "Sonido al completar objetivo",
        ["esMX"] = "Sonido al completar objetivo",
        ["frFR"] = "Son de terminaison d'objectif",
        ["koKR"] = "목표 완료 사운드 선택",
        ["ptBR"] = "Som ao concluir objetivo",
        ["ruRU"] = "Выбор звука",
        ["zhCN"] = "目标完成音效选择",
        ["zhTW"] = "目標完成音效選擇",
    },
    ["The sound you hear when an objective is completed"] = {
        ["enUS"] = true,
        ["deDE"] = "Der Ton, der abgespielt wird, wenn ein Quest-Ziel abgeschlossen ist.",
        ["esES"] = "El sonido cuando se completa un objetivo.",
        ["esMX"] = "El sonido cuando se completa un objetivo.",
        ["frFR"] = "Le son que vous entendez lorsque qu'un objectif est terminé.",
        ["koKR"] = "목표가 완료되었을 때 재생되는 사운드",
        ["ptBR"] = "O som quando um objetivo é concluído.",
        ["ruRU"] = "Звук при выполнении цели задания",
        ["zhCN"] = "当目标完成时所听到的音效",
        ["zhTW"] = "當目標完成時所聽到的音效",
    },
    ["Quest objective progress"] = {
        ["enUS"] = true,
        ["deDE"] = "Ton für Quest-Ziel-Fortschritte",
        ["esES"] = "Progreso del objetivo",
        ["esMX"] = "Progreso del objetivo",
        ["frFR"] = "Progression de l'objectif",
        ["koKR"] = "퀘스트 목표 진행",
        ["ptBR"] = "Progresso do objetivo",
        ["ruRU"] = "Прогресс цели задания",
        ["zhCN"] = "任务目标进度",
        ["zhTW"] = "任務目標進度",
    },
    ["Play a short sound when making progress on a quest objective."] = {
        ["enUS"] = true,
        ["deDE"] = "Spielt einen kurzen Ton, beim Fortschritt eines Quest-Ziels.",
        ["esES"] = "Reproduce un sonido corto al avanzar en un objetivo de misión.",
        ["esMX"] = "Reproduce un sonido corto al avanzar en un objetivo de misión.",
        ["frFR"] = "Jouer un court son lorsqu'un progrès est réalisé sur un objectif de quête.",
        ["koKR"] = "퀘스트 목표 진행 시 짧은 사운드를 재생합니다.",
        ["ptBR"] = "Reproduz um som curto ao fazer progresso em um objetivo de missão.",
        ["ruRU"] = "Воспроизводить короткий звук при прогрессе цели задания",
        ["zhCN"] = "当任务目标取得进展时播放短音效",
        ["zhTW"] = "當任務目標取得進展時播放短音效",
    },
    ["Objective Progress Sound Selection"] = {
        ["enUS"] = true,
        ["deDE"] = "Ton für Quest-Ziel Fortschritt",
        ["esES"] = "Sonido al avanzar en un objetivo",
        ["esMX"] = "Sonido al avanzar en un objetivo",
        ["frFR"] = "Son de progression de l'objectif",
        ["koKR"] = "목표 진행 사운드 선택",
        ["ptBR"] = "Som de progresso do objetivo",
        ["ruRU"] = "Выбор звука",
        ["zhCN"] = "目标进度音效选择",
        ["zhTW"] = "目標進度音效選擇",
    },
    ["The sound you hear when you make progress on a quest objective"] = {
        ["enUS"] = true,
        ["deDE"] = "Der Ton, der abgespielt wird, wenn du Fortschritt bei einem Quest-Ziel machst.",
        ["esES"] = "El sonido cuando avanzas en un objetivo de misión.",
        ["esMX"] = "El sonido cuando avanzas en un objetivo de misión.",
        ["frFR"] = "Le son que vous entendez lorsque vous progressez sur un objectif de quête.",
        ["koKR"] = "퀘스트 목표 진행 시 재생되는 사운드",
        ["ptBR"] = "O som quando faz progresso em um objetivo de missão.",
        ["ruRU"] = "Звук при прогрессе цели задания",
        ["zhCN"] = "当你在任务目标上取得进展时所听到的音效",
        ["zhTW"] = "當你在任務目標上取得進展時所聽到的音效",
    },
    ["Quest starting item looted"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest-startender Gegenstand erhalten", -- AI 🤖
        ["esES"] = "Objeto que inicia misión obtenido", -- AI 🤖
        ["esMX"] = "Objeto que inicia misión obtenido", -- AI 🤖
        ["frFR"] = "Objet de début de quête looté", -- AI 🤖
        ["koKR"] = "퀘스트 시작 아이템 획득", -- AI 🤖
        ["ptBR"] = "Item que inicia missão obtido", -- AI 🤖
        ["ruRU"] = "Получен предмет, начинающий задание", -- AI 🤖
        ["zhCN"] = "获得开始任务的物品", -- AI 🤖
        ["zhTW"] = "獲得開始任務的物品", -- AI 🤖
    },
    ["Play a short sound when you loot an item that starts a quest."] = {
        ["enUS"] = true,
        ["deDE"] = "Spielt einen kurzen Ton, wenn du einen Gegenstand erhältst, der eine Quest startet.", -- AI 🤖
        ["esES"] = "Reproduce un sonido corto al obtener un objeto que inicia una misión.", -- AI 🤖
        ["esMX"] = "Reproduce un sonido corto al obtener un objeto que inicia una misión.", -- AI 🤖
        ["frFR"] = "Joue un court son lorsque vous lootez un objet qui commence une quête.", -- AI 🤖
        ["koKR"] = "퀘스트를 시작하는 아이템을 획득하면 짧은 소리를 재생합니다.", -- AI 🤖
        ["ptBR"] = "Toca um som curto ao obter um item que inicia uma missão.", -- AI 🤖
        ["ruRU"] = "Воспроизводит короткий звук при получении предмета, начинающего задание.", -- AI 🤖
        ["zhCN"] = "获得可开始任务的物品时播放简短音效。", -- AI 🤖
        ["zhTW"] = "獲得可開始任務的物品時播放簡短音效。", -- AI 🤖
    },
    ["Quest Starting Item Sound Selection"] = {
        ["enUS"] = true,
        ["deDE"] = "Sound-Auswahl für quest-startenden Gegenstand", -- AI 🤖
        ["esES"] = "Selección de sonido de objeto que inicia misión", -- AI 🤖
        ["esMX"] = "Selección de sonido de objeto que inicia misión", -- AI 🤖
        ["frFR"] = "Sélection du son d'objet de début de quête", -- AI 🤖
        ["koKR"] = "퀘스트 시작 아이템 소리 선택", -- AI 🤖
        ["ptBR"] = "Seleção de som de item que inicia missão", -- AI 🤖
        ["ruRU"] = "Выбор звука предмета, начинающего задание", -- AI 🤖
        ["zhCN"] = "开始任务物品的音效选择", -- AI 🤖
        ["zhTW"] = "開始任務物品的音效選擇", -- AI 🤖
    },
    ["The sound you hear when you loot an item that starts a quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Der Ton, den du hörst, wenn du einen Gegenstand erhältst, der eine Quest startet", -- AI 🤖
        ["esES"] = "El sonido que oyes al obtener un objeto que inicia una misión", -- AI 🤖
        ["esMX"] = "El sonido que oyes al obtener un objeto que inicia una misión", -- AI 🤖
        ["frFR"] = "Le son que vous entendez lorsque vous lootez un objet qui commence une quête", -- AI 🤖
        ["koKR"] = "퀘스트를 시작하는 아이템을 획득할 때 들리는 소리", -- AI 🤖
        ["ptBR"] = "O som que você ouve ao obter um item que inicia uma missão", -- AI 🤖
        ["ruRU"] = "Звук, который вы слышите при получении предмета, начинающего задание", -- AI 🤖
        ["zhCN"] = "获得开始任务的物品时听到的音效", -- AI 🤖
        ["zhTW"] = "獲得開始任務的物品時聽到的音效", -- AI 🤖
    },
    ["Progress Sound Delay"] = {
        ["enUS"] = true,
        ["deDE"] = "Fortschritts-Sound-Verzögerung",
        ["esES"] = "Retraso en el sonido de progreso",
        ["esMX"] = "Retraso en el sonido de progreso",
        ["frFR"] = "Délai du son de progression",
        ["koKR"] = "진행음 지연",
        ["ptBR"] = "Atraso no som de progresso",
        ["ruRU"] = "Задержка звука прогресса",
        ["zhCN"] = "延迟播放进度声音",
        ["zhTW"] = "延遲播放進度音效",
    },
    ["Delay (in seconds, default: %s) for playing objective progress and completion sounds. Increase this if you hear double sounds."] = {
        ["enUS"] = true,
        ["deDE"] = "Verzögerung (in Sekunden, Voreinstellung: %s) beim Abspielen von Quest-Ziel-Fortschritts-Sounds. Diesen Wert erhöhen, falls Sounds doppelt abgespielt werden.",
        ["esES"] = "Retraso (en segundos, predeterminado: %s) para reproducir los sonidos de progreso y completación de objetivos. Aumenta este valor si escuchas sonidos duplicados.",
        ["esMX"] = "Retraso (en segundos, predeterminado: %s) para reproducir los sonidos de progreso y completación de objetivos. Aumenta este valor si escuchas sonidos duplicados.",
        ["frFR"] = "Délai (en secondes, par défaut : %s) pour jouer les sons de progression et de terminaison des objectifs. Augmentez ce délai si vous entendez des sons doublés.",
        ["koKR"] = "퀘스트 목표 진행 및 완료 사운드를 재생할 때의 지연(초 단위, 기본값: %s)이 발생합니다. 소리가 두 번 재생되는 경우 이 설정을 늘립니다.",
        ["ptBR"] = "Atraso (em segundos, padrão: %s) para reproduzir os sons de progresso e conclusão dos objetivos. Aumente isso se ouvir sons duplicados.",
        ["ruRU"] = "Задержка (в секундах, по умолчанию: %s) для воспроизведения звуков прогресса и выполнения целей. Увеличьте это значение, если вы слышите двойные звуки",
        ["zhCN"] = "播放任务目标进度和完成音效的延迟（以秒为单位，默认：%s）。如果听到重复音效，请将此数值调高",
        ["zhTW"] = "播放任務目標進度及完成音效的延遲（以秒為單位，預設：%s）。如果聽到重複音效，請將此數值調高",
    },
    ["Sound Channel"] = {
        ["enUS"] = true,
        ["deDE"] = "Audiokanal",
        ["esES"] = "Canal de sonido",
        ["esMX"] = "Canal de sonido",
        ["frFR"] = "Canal audio",
        ["koKR"] = "사운드 채널",
        ["ptBR"] = "Canal de som",
        ["ruRU"] = "Звуковой канал",
        ["zhCN"] = "声道",
        ["zhTW"] = "聲道",
    },
    ["The sound channel used for Questie's notification sounds."] = {
        ["enUS"] = true,
        ["deDE"] = "Der Audio Kanal, um Questie Töne abzuspielen.",
        ["esES"] = "El canal de sonido usado para los sonidos de notificación de Questie.",
        ["esMX"] = "El canal de sonido usado para los sonidos de notificación de Questie.",
        ["frFR"] = "Le canal audio utilisé pour les sons de notification de Questie.",
        ["koKR"] = "Questie 알림음에 사용되는 사운드 채널입니다.",
        ["ptBR"] = "O canal de som usado para os sons de notificação do Questie.",
        ["ruRU"] = "Звуковой канал, используемый для уведомлений Questie",
        ["zhCN"] = "用于Questie通知音效的声道",
        ["zhTW"] = "Questie 通知音效所使用的聲道",
    },
}

for k, v in pairs(soundsOptionsLocales) do
    l10n.translations[k] = v
end
