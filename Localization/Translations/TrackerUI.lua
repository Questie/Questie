---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local trackerUILocales = {
    ["Tracked Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Verfolgte Quests", -- AI 🤖
        ["esES"] = "Misiones en seguimiento", -- AI 🤖
        ["esMX"] = "Misiones en seguimiento", -- AI 🤖
        ["frFR"] = "Quêtes suivies", -- AI 🤖
        ["koKR"] = "추적 중인 퀘스트", -- AI 🤖
        ["ptBR"] = "Missões rastreadas", -- AI 🤖
        ["ruRU"] = "Отслеживаемые задания", -- AI 🤖
        ["zhCN"] = "追踪的任务", -- AI 🤖
        ["zhTW"] = "追蹤的任務", -- AI 🤖
    },
    ["Show objective"] = {
        ["enUS"] = true,
        ["deDE"] = "Ziel anzeigen", -- AI 🤖
        ["esES"] = "Mostrar objetivo", -- AI 🤖
        ["esMX"] = "Mostrar objetivo", -- AI 🤖
        ["frFR"] = "Afficher l’objectif", -- AI 🤖
        ["koKR"] = "목표 표시", -- AI 🤖
        ["ptBR"] = "Mostrar objetivo", -- AI 🤖
        ["ruRU"] = "Показать цель", -- AI 🤖
        ["zhCN"] = "显示目标", -- AI 🤖
        ["zhTW"] = "顯示目標", -- AI 🤖
    },
    ["Show turn-in"] = {
        ["enUS"] = true,
        ["deDE"] = "Abgabeort anzeigen", -- AI 🤖
        ["esES"] = "Ver entrega", -- AI 🤖
        ["esMX"] = "Ver entrega", -- AI 🤖
        ["frFR"] = "Voir où rendre la quête", -- AI 🤖
        ["koKR"] = "완료 위치 표시", -- AI 🤖
        ["ptBR"] = "Mostrar entrega", -- AI 🤖
        ["ruRU"] = "Показать место сдачи", -- AI 🤖
        ["zhCN"] = "显示交付地点", -- AI 🤖
        ["zhTW"] = "顯示交付地點", -- AI 🤖
    },
    ["Hide objective icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Zielsymbole ausblenden", -- AI 🤖
        ["esES"] = "Ocultar iconos del objetivo", -- AI 🤖
        ["esMX"] = "Ocultar iconos del objetivo", -- AI 🤖
        ["frFR"] = "Masquer les icônes de l’objectif", -- AI 🤖
        ["koKR"] = "목표 아이콘 숨기기", -- AI 🤖
        ["ptBR"] = "Ocultar ícones do objetivo", -- AI 🤖
        ["ruRU"] = "Скрыть значки цели", -- AI 🤖
        ["zhCN"] = "隐藏目标图标", -- AI 🤖
        ["zhTW"] = "隱藏目標圖示", -- AI 🤖
    },
    ["Show objective icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Zielsymbole anzeigen", -- AI 🤖
        ["esES"] = "Mostrar iconos del objetivo", -- AI 🤖
        ["esMX"] = "Mostrar iconos del objetivo", -- AI 🤖
        ["frFR"] = "Afficher les icônes de l’objectif", -- AI 🤖
        ["koKR"] = "목표 아이콘 표시", -- AI 🤖
        ["ptBR"] = "Mostrar ícones do objetivo", -- AI 🤖
        ["ruRU"] = "Показать значки цели", -- AI 🤖
        ["zhCN"] = "显示目标图标", -- AI 🤖
        ["zhTW"] = "顯示目標圖示", -- AI 🤖
    },
    ["Quest icons are hidden"] = {
        ["enUS"] = true,
        ["deDE"] = "Questsymbole sind ausgeblendet", -- AI 🤖
        ["esES"] = "Iconos de misión ocultos", -- AI 🤖
        ["esMX"] = "Iconos de misión ocultos", -- AI 🤖
        ["frFR"] = "Icônes de quête masquées", -- AI 🤖
        ["koKR"] = "퀘스트 아이콘이 숨겨져 있습니다", -- AI 🤖
        ["ptBR"] = "Ícones da missão ocultos", -- AI 🤖
        ["ruRU"] = "Значки задания скрыты", -- AI 🤖
        ["zhCN"] = "任务图标已隐藏", -- AI 🤖
        ["zhTW"] = "任務圖示已隱藏", -- AI 🤖
    },
    ["Objective icons are hidden"] = {
        ["enUS"] = true,
        ["deDE"] = "Zielsymbole sind ausgeblendet", -- AI 🤖
        ["esES"] = "Iconos de objetivo ocultos", -- AI 🤖
        ["esMX"] = "Iconos de objetivo ocultos", -- AI 🤖
        ["frFR"] = "Icônes d’objectif masquées", -- AI 🤖
        ["koKR"] = "목표 아이콘이 숨겨져 있습니다", -- AI 🤖
        ["ptBR"] = "Ícones de objetivo ocultos", -- AI 🤖
        ["ruRU"] = "Значки цели скрыты", -- AI 🤖
        ["zhCN"] = "目标图标已隐藏", -- AI 🤖
        ["zhTW"] = "目標圖示已隱藏", -- AI 🤖
    },
    ["Map location unavailable"] = {
        ["enUS"] = true,
        ["deDE"] = "Kartenposition nicht verfügbar", -- AI 🤖
        ["esES"] = "Ubicación no disponible", -- AI 🤖
        ["esMX"] = "Ubicación no disponible", -- AI 🤖
        ["frFR"] = "Position indisponible", -- AI 🤖
        ["koKR"] = "위치 정보 없음", -- AI 🤖
        ["ptBR"] = "Localização indisponível", -- AI 🤖
        ["ruRU"] = "Местоположение недоступно", -- AI 🤖
        ["zhCN"] = "地图位置不可用", -- AI 🤖
        ["zhTW"] = "地圖位置無法使用", -- AI 🤖
    },
    ["Bind from bags"] = {
        ["enUS"] = true,
        ["deDE"] = "Über die Tasche zuweisen", -- AI 🤖
        ["esES"] = "Asignar desde las bolsas", -- AI 🤖
        ["esMX"] = "Asignar desde las bolsas", -- AI 🤖
        ["frFR"] = "Assigner depuis les sacs", -- AI 🤖
        ["koKR"] = "가방에서 지정", -- AI 🤖
        ["ptBR"] = "Atribuir nas bolsas", -- AI 🤖
        ["ruRU"] = "Назначить из сумки", -- AI 🤖
        ["zhCN"] = "从背包绑定", -- AI 🤖
        ["zhTW"] = "從背包綁定", -- AI 🤖
    },
    ["Use from bags"] = {
        ["enUS"] = true,
        ["deDE"] = "Aus Tasche benutzen", -- AI 🤖
        ["esES"] = "Usar desde las bolsas", -- AI 🤖
        ["esMX"] = "Usar desde las bolsas", -- AI 🤖
        ["frFR"] = "Utiliser depuis les sacs", -- AI 🤖
        ["koKR"] = "가방에서 사용", -- AI 🤖
        ["ptBR"] = "Usar nas bolsas", -- AI 🤖
        ["ruRU"] = "Использовать из сумки", -- AI 🤖
        ["zhCN"] = "从背包使用", -- AI 🤖
        ["zhTW"] = "從背包使用", -- AI 🤖
    },
    ["Ready in %ds"] = {
        ["enUS"] = true,
        ["deDE"] = "In %ds bereit", -- AI 🤖
        ["esES"] = "Disponible en %ds", -- AI 🤖
        ["esMX"] = "Disponible en %ds", -- AI 🤖
        ["frFR"] = "Prêt dans %ds", -- AI 🤖
        ["koKR"] = "%d초 후 사용 가능", -- AI 🤖
        ["ptBR"] = "Pronto em %ds", -- AI 🤖
        ["ruRU"] = "Через %d сек.", -- AI 🤖
        ["zhCN"] = "%d秒后可用", -- AI 🤖
        ["zhTW"] = "%d秒後可用", -- AI 🤖
    },
    ["Play narration"] = {
        ["enUS"] = true,
        ["deDE"] = "Vertonung abspielen", -- AI 🤖
        ["esES"] = "Reproducir narración", -- AI 🤖
        ["esMX"] = "Reproducir narración", -- AI 🤖
        ["frFR"] = "Lire la narration", -- AI 🤖
        ["koKR"] = "음성 재생", -- AI 🤖
        ["ptBR"] = "Reproduzir narração", -- AI 🤖
        ["ruRU"] = "Воспроизвести озвучку", -- AI 🤖
        ["zhCN"] = "播放旁白", -- AI 🤖
        ["zhTW"] = "播放旁白", -- AI 🤖
    },
    ["Stop narration"] = {
        ["enUS"] = true,
        ["deDE"] = "Vertonung stoppen", -- AI 🤖
        ["esES"] = "Detener narración", -- AI 🤖
        ["esMX"] = "Detener narración", -- AI 🤖
        ["frFR"] = "Arrêter la narration", -- AI 🤖
        ["koKR"] = "음성 정지", -- AI 🤖
        ["ptBR"] = "Parar narração", -- AI 🤖
        ["ruRU"] = "Остановить озвучку", -- AI 🤖
        ["zhCN"] = "停止旁白", -- AI 🤖
        ["zhTW"] = "停止旁白", -- AI 🤖
    },
    ["Track a quest first"] = {
        ["enUS"] = true,
        ["deDE"] = "Verfolge zuerst eine Quest", -- AI 🤖
        ["esES"] = "Sigue primero una misión", -- AI 🤖
        ["esMX"] = "Sigue primero una misión", -- AI 🤖
        ["frFR"] = "Suivez d’abord une quête", -- AI 🤖
        ["koKR"] = "먼저 퀘스트를 추적하세요", -- AI 🤖
        ["ptBR"] = "Rastreie uma missão primeiro", -- AI 🤖
        ["ruRU"] = "Сначала выберите задание для отслеживания", -- AI 🤖
        ["zhCN"] = "请先追踪一个任务", -- AI 🤖
        ["zhTW"] = "請先追蹤一個任務", -- AI 🤖
    },
    ["Quest title"] = {
        ["enUS"] = true,
        ["deDE"] = "Questtitel", -- AI 🤖
        ["esES"] = "Título de misión", -- AI 🤖
        ["esMX"] = "Título de misión", -- AI 🤖
        ["frFR"] = "Titre de quête", -- AI 🤖
        ["koKR"] = "퀘스트 제목", -- AI 🤖
        ["ptBR"] = "Título da missão", -- AI 🤖
        ["ruRU"] = "Название задания", -- AI 🤖
        ["zhCN"] = "任务标题", -- AI 🤖
        ["zhTW"] = "任務標題", -- AI 🤖
    },
    ["Tracked"] = {
        ["enUS"] = true,
        ["deDE"] = "Verfolgt", -- AI 🤖
        ["esES"] = "En seguimiento", -- AI 🤖
        ["esMX"] = "En seguimiento", -- AI 🤖
        ["frFR"] = "Suivies", -- AI 🤖
        ["koKR"] = "추적 중", -- AI 🤖
        ["ptBR"] = "Rastreadas", -- AI 🤖
        ["ruRU"] = "Отслеживаемые", -- AI 🤖
        ["zhCN"] = "已追踪", -- AI 🤖
        ["zhTW"] = "已追蹤", -- AI 🤖
    },
    ["All"] = {
        ["enUS"] = true,
        ["deDE"] = "Alle", -- AI 🤖
        ["esES"] = "Todas", -- AI 🤖
        ["esMX"] = "Todas", -- AI 🤖
        ["frFR"] = "Toutes", -- AI 🤖
        ["koKR"] = "전체", -- AI 🤖
        ["ptBR"] = "Todas", -- AI 🤖
        ["ruRU"] = "Все", -- AI 🤖
        ["zhCN"] = "全部", -- AI 🤖
        ["zhTW"] = "全部", -- AI 🤖
    },
    ["Item"] = {
        ["enUS"] = true,
        ["deDE"] = "Gegenstand", -- AI 🤖
        ["esES"] = "Objeto", -- AI 🤖
        ["esMX"] = "Objeto", -- AI 🤖
        ["frFR"] = "Objet", -- AI 🤖
        ["koKR"] = "아이템", -- AI 🤖
        ["ptBR"] = "Item", -- AI 🤖
        ["ruRU"] = "Предмет", -- AI 🤖
        ["zhCN"] = "物品", -- AI 🤖
        ["zhTW"] = "物品", -- AI 🤖
    },
    ["Actions"] = {
        ["enUS"] = true,
        ["deDE"] = "Aktionen", -- AI 🤖
        ["esES"] = "Acciones", -- AI 🤖
        ["esMX"] = "Acciones", -- AI 🤖
        ["frFR"] = "Actions", -- AI 🤖
        ["koKR"] = "행동", -- AI 🤖
        ["ptBR"] = "Ações", -- AI 🤖
        ["ruRU"] = "Действия", -- AI 🤖
        ["zhCN"] = "操作", -- AI 🤖
        ["zhTW"] = "動作", -- AI 🤖
    },
    ["Exit"] = {
        ["enUS"] = true,
        ["deDE"] = "Verlassen", -- AI 🤖
        ["esES"] = "Salir", -- AI 🤖
        ["esMX"] = "Salir", -- AI 🤖
        ["frFR"] = "Quitter", -- AI 🤖
        ["koKR"] = "나가기", -- AI 🤖
        ["ptBR"] = "Sair", -- AI 🤖
        ["ruRU"] = "Выйти", -- AI 🤖
        ["zhCN"] = "退出", -- AI 🤖
        ["zhTW"] = "離開", -- AI 🤖
    },
    ["Quest group"] = {
        ["enUS"] = true,
        ["deDE"] = "Questgruppe", -- AI 🤖
        ["esES"] = "Grupo de misiones", -- AI 🤖
        ["esMX"] = "Grupo de misiones", -- AI 🤖
        ["frFR"] = "Groupe de quêtes", -- AI 🤖
        ["koKR"] = "퀘스트 그룹", -- AI 🤖
        ["ptBR"] = "Grupo de missões", -- AI 🤖
        ["ruRU"] = "Группа заданий", -- AI 🤖
        ["zhCN"] = "任务分组", -- AI 🤖
        ["zhTW"] = "任務分組", -- AI 🤖
    },
    ["Change page"] = {
        ["enUS"] = true,
        ["deDE"] = "Seite wechseln", -- AI 🤖
        ["esES"] = "Cambiar de página", -- AI 🤖
        ["esMX"] = "Cambiar de página", -- AI 🤖
        ["frFR"] = "Changer de page", -- AI 🤖
        ["koKR"] = "페이지 전환", -- AI 🤖
        ["ptBR"] = "Mudar de página", -- AI 🤖
        ["ruRU"] = "Сменить страницу", -- AI 🤖
        ["zhCN"] = "切换页面", -- AI 🤖
        ["zhTW"] = "切換頁面", -- AI 🤖
    },
    ["Questie Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Aktive Quests",
        ["esES"] = "Rastreador de Questie",
        ["esMX"] = "Rastreador de Questie",
        ["frFR"] = "Suivi de Questie",
        ["koKR"] = "활성 퀘스트",
        ["ptBR"] = "Rastreador de Questie",
        ["ruRU"] = "Активные задания",
        ["zhCN"] = "Questie追踪器",
        ["zhTW"] = "任務",
    },
    ---------------------------------------------------------
    -- Sizer
    ["Sizer Mode"] = {
        ["enUS"] = true,
        ["deDE"] = "Sizer-Modus",
        ["esES"] = "Modo de medición",
        ["esMX"] = "Modo de medición",
        ["frFR"] = "Mode de calibrage",
        ["koKR"] = "사이저 모드",
        ["ptBR"] = "Modo de medição",
        ["ruRU"] = "Режим сайзера",
        ["zhCN"] = "缩放模式",
        ["zhTW"] = "調整模式",
    },
    ["Resize Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Größe des Trackers ändern",
        ["esES"] = "Redimensionar rastreador",
        ["esMX"] = "Redimensionar rastreador",
        ["frFR"] = "Redimensionner le suivi",
        ["koKR"] = "트래커 크기 조정",
        ["ptBR"] = "Redimensionar rastreador",
        ["ruRU"] = "Изменить размера трекера",
        ["zhCN"] = "调整追踪器",
        ["zhTW"] = "調整任務清單大小",
    },
    ["Reset Sizer"] = {
        ["enUS"] = true,
        ["deDE"] = "Sizer zurücksetzen",
        ["esES"] = "Restablecer medidor",
        ["esMX"] = "Restablecer medidor",
        ["frFR"] = "Réinitialiser le calibreur",
        ["koKR"] = "사이저 재설정",
        ["ptBR"] = "Redefinir medidor",
        ["ruRU"] = "Сбросить сайзер",
        ["zhCN"] = "重置大小",
        ["zhTW"] = "重置大小",
    },
    ["NOTE"] = {
        ["enUS"] = true,
        ["deDE"] = "NOTIZ",
        ["esES"] = "NOTA",
        ["esMX"] = "NOTA",
        ["frFR"] = "REMARQUE",
        ["koKR"] = "메모",
        ["ptBR"] = "NOTA",
        ["ruRU"] = "ПРИМЕЧАНИЕ",
        ["zhCN"] = "注意",
        ["zhTW"] = "注意",
    },
    ["The Tracker Height Ratio\nis ignored while in Manual mode"] = {
        ["enUS"] = true,
        ["deDE"] = "Das Tracker-Höhenverhältnis\nwird im manuellen Modus ignoriert",
        ["esES"] = "La relación de altura del rastreador\nse ignora mientras está en modo manual",
        ["esMX"] = "La relación de altura del rastreador\nse ignora mientras está en modo manual",
        ["frFR"] = "Le rapport de hauteur du suivi\nest ignoré en mode manuel",
        ["koKR"] = "수동 모드에서는 추적기 높이 비율이 무시됩니다.",
        ["ptBR"] = "A relação de altura do\nrastreador é ignorada no modo manual",
        ["ruRU"] = "Соотношение высоты трекера игнорируется в ручном режиме",
        ["zhCN"] = "在手动模式下忽略追踪器高度比例",
        ["zhTW"] = "手動模式下忽略任務清單的高度比例",
    },
    ---------------------------------------------------------
    -- Questie Icon (Active Quest Header)
    ["Toggle Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Einstellungen anzeigen/verstecken",
        ["esES"] = "Mostrar opciones",
        ["esMX"] = "Mostrar opciones",
        ["frFR"] = "Afficher options",
        ["koKR"] = "설정 열기",
        ["ptBR"] = "Mostrar / Ocultar opções",
        ["ruRU"] = "Открыть/закрыть настройки",
        ["zhCN"] = "打开设置",
        ["zhTW"] = "設定選項",
    },
    -- "Toggle My Journey" is in MinimapIcon.lua
    ["Drag while Unlocked"] = {
        ["enUS"] = true,
        ["deDE"] = "Ziehen, während entsperrt",
        ["esES"] = "Arrastra mientras está desbloqueado",
        ["esMX"] = "Arrastra mientras está desbloqueado",
        ["frFR"] = "Glisser pendant le déverrouillage",
        ["koKR"] = "잠금 해제 상태에서 드래그",
        ["ptBR"] = "Arraste enquanto desbloqueado",
        ["ruRU"] = "Перетаскивать, если разблокирован",
        ["zhCN"] = "解锁时拖动",
        ["zhTW"] = "解鎖時拖曳移動",
    },
    ["Drag while Locked"] = {
        ["enUS"] = true,
        ["deDE"] = "Ziehen, während gesperrt",
        ["esES"] = "Arrastra mientras está bloqueado",
        ["esMX"] = "Arrastra mientras está bloqueado",
        ["frFR"] = "Glisser pendant le verrouillage",
        ["koKR"] = "잠금 상태에서 드래그",
        ["ptBR"] = "Arraste enquanto estiver bloqueado",
        ["ruRU"] = "Перетаскивать, если заблокирован",
        ["zhCN"] = "锁定时拖动",
        ["zhTW"] = "鎖定時拖曳移動",
    },
    -- VoiceOver Integration
    ["Toggle Questie Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Questie-Tracker zeigen/verstecken",
        ["esES"] = "Mostrar/ocultar el rastreador de Questie",
        ["esMX"] = "Mostrar/ocultar el rastreador de Questie",
        ["frFR"] = "Afficher/cacher le suivi de quêtes de Questie",
        ["koKR"] = "Questie 추적기 표시",
        ["ptBR"] = "Mostrar/ocultar o rastreador do Questie",
        ["ruRU"] = "Включить трекер Questie",
        ["zhCN"] = "切换Questie追踪器",
        ["zhTW"] = "切換Questie追蹤器",
    },
    ---------------------------------------------------------
    -- Quest/Achievement Right Click Menu
    ["Focus Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest fokussieren",
        ["esES"] = "Enfocar misión",
        ["esMX"] = "Enfocar misión",
        ["frFR"] = "Prioriser cette quête",
        ["koKR"] = "관심 퀘스트",
        ["ptBR"] = "Focar missão",
        ["ruRU"] = "Фокусировка на задании",
        ["zhCN"] = "关注任务",
        ["zhTW"] = "關注任務",
    },
    ["Unfocus"] = {
        ["enUS"] = true,
        ["deDE"] = "Fokus entfernen",
        ["esES"] = "Desenfocar",
        ["esMX"] = "Desenfocar",
        ["frFR"] = "Ne plus prioriser",
        ["koKR"] = "관심 퀘스트 해제",
        ["ptBR"] = "Desfocar",
        ["ruRU"] = "Сбросить фокусировку",
        ["zhCN"] = "停止关注",
        ["zhTW"] = "停止關注",
    },
    -- "Set TomTom Target" is in the Tracker.lua inside the Translations/Options directory
    ["Minimize Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest minimieren",
        ["esES"] = "Minimizar misión",
        ["esMX"] = "Minimizar misión",
        ["frFR"] = "Minimiser la quête",
        ["koKR"] = "퀘스트 최소화",
        ["ptBR"] = "Minimizar missão",
        ["ruRU"] = "Свернуть задание",
        ["zhCN"] = "最小化任务",
        ["zhTW"] = "最小化任務",
    },
    ["Hide Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Icons verstecken",
        ["esES"] = "Ocultar iconos",
        ["esMX"] = "Ocultar iconos",
        ["frFR"] = "Cacher les icônes",
        ["koKR"] = "아이콘 가리기",
        ["ptBR"] = "Ocultar ícones",
        ["ruRU"] = "Скрыть значки",
        ["zhCN"] = "隐藏图标",
        ["zhTW"] = "隱藏圖示",
    },
    ["Show Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Icons anzeigen",
        ["esES"] = "Mostrar iconos",
        ["esMX"] = "Mostrar iconos",
        ["frFR"] = "Afficher les icônes",
        ["koKR"] = "아이콘 표시",
        ["ptBR"] = "Mostrar ícones",
        ["ruRU"] = "Показать значки",
        ["zhCN"] = "显示图标",
        ["zhTW"] = "顯示圖示",
    },
    ["Show on Map"] = {
        ["enUS"] = true,
        ["deDE"] = "Auf der Karte zeigen",
        ["esES"] = "Mostrar en mapa",
        ["esMX"] = "Mostrar en mapa",
        ["frFR"] = "Afficher sur la carte",
        ["koKR"] = "지도에 표시",
        ["ptBR"] = "Mostrar no mapa",
        ["ruRU"] = "Показать на карте",
        ["zhCN"] = "在地图上显示",
        ["zhTW"] = "在地圖上顯示",
    },
    ["Show in Quest Log"] = {
        ["enUS"] = true,
        ["deDE"] = "In Questlog anzeigen",
        ["esES"] = "Mostrar en registro de misiones",
        ["esMX"] = "Mostrar en registro de misiones",
        ["frFR"] = "Afficher dans le journal de quête",
        ["koKR"] = "퀘스트 목록에서 열기",
        ["ptBR"] = "Mostrar no registro de missões",
        ["ruRU"] = "Показать в журнале заданий",
        ["zhCN"] = "开启任务日志",
        ["zhTW"] = "顯示任務內容",
    },
    ["Show in Achievements Log"] = {
        ["enUS"] = true,
        ["deDE"] = "Im Erfolgsprotokoll anzeigen",
        ["esES"] = "Mostrar en registro de logros",
        ["esMX"] = "Mostrar en registro de logros",
        ["frFR"] = "Afficher dans le journal des réalisations",
        ["koKR"] = "업적 로그에 표시",
        ["ptBR"] = "Mostrar no Registro de Conquistas",
        ["ruRU"] = "Показать в журнале достижений",
        ["zhCN"] = "在成就日志中显示",
        ["zhTW"] = "顯示成就內容",
    },
    ["Link Quest to chat"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest in Chat verlinken",
        ["esES"] = "Vincular misión al chat",
        ["esMX"] = "Vincular misión al chat",
        ["frFR"] = "Linker la quêter dans la discussion",
        ["koKR"] = "채팅창에 퀘스트 링크",
        ["ptBR"] = "Enviar missão para o chat",
        ["ruRU"] = "Ссылка на задание в чат",
        ["zhCN"] = "将任务链接到聊天框",
        ["zhTW"] = "將任務貼到對話視窗",
    },
    ["Share Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest teilen",
        ["esES"] = "Compartir misión",
        ["esMX"] = "Compartir misión",
        ["frFR"] = "Partager la quête",
        ["koKR"] = "퀘스트 공유",
        ["ptBR"] = "Compartilhar missão",
        ["ruRU"] = "Поделиться заданием",
        ["zhCN"] = "共享任务",
        ["zhTW"] = "分享任務",
    },
    ["Link Achievement to chat"] = {
        ["enUS"] = true,
        ["deDE"] = "Erfolg in Chat verlinken",
        ["esES"] = "Vincular logro al chat",
        ["esMX"] = "Vincular logro al chat",
        ["frFR"] = "Lier la réussite au chat",
        ["koKR"] = "업적을 채팅에 연결",
        ["ptBR"] = "Conquista de link para bate-papo",
        ["ruRU"] = "Ссылка на достижение в чат",
        ["zhCN"] = "将成就链接到聊天框",
        ["zhTW"] = "將成就貼到對話視窗",
    },
    ["Untrack Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest nicht mehr verfolgen",
        ["esES"] = "No rastrear misión",
        ["esMX"] = "No rastrear misión",
        ["frFR"] = "Annuler le suivi",
        ["koKR"] = "퀘스트 추적해제",
        ["ptBR"] = "Não rastrear a missão",
        ["ruRU"] = "Не отслеживать задание",
        ["zhCN"] = "停止追踪任务",
        ["zhTW"] = "取消追蹤任務",
    },
    ["Untrack Achievement"] = {
        ["enUS"] = true,
        ["deDE"] = "Erfolg nicht mehr verfolgen",
        ["esES"] = "No rastrear logro",
        ["esMX"] = "No rastrear logro",
        ["frFR"] = "Annuler le suivi des réalisations",
        ["koKR"] = "업적 추적 해제",
        ["ptBR"] = "Descompactar conquista",
        ["ruRU"] = "Не отслеживать достижение",
        ["zhCN"] = "取消追踪成就",
        ["zhTW"] = "取消追蹤成就",
    },
    ["Abandon Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest abbrechen",
        ["esES"] = "Abandonar misión",
        ["esMX"] = "Abandonar misión",
        ["frFR"] = "Abandonner la quête",
        ["koKR"] = "퀘스트 포기",
        ["ptBR"] = "Abandonar Missão",
        ["ruRU"] = "Отменить задание",
        ["zhCN"] = "放弃任务",
        ["zhTW"] = "放棄任務",
    },
    -- This message appears on screen after the player holds CTRL + C
    -- (Keyboard shortcut for Copy) - WoWHead URL StaticPopUp.
    ["Copied URL to clipboard"] = {
        ["enUS"] = true,
        ["deDE"] = "URL in die Zwischenablage kopiert",
        ["esES"] = "URL copiada al portapapeles",
        ["esMX"] = "URL copiada al portapapeles",
        ["frFR"] = "URL copiée dans le presse-papiers",
        ["koKR"] = "클립보드에 URL을 복사하였습니다",
        ["ptBR"] = "URL copiada para a área de transferência",
        ["ruRU"] = "URL скопирован в буфер обмена",
        ["zhCN"] = "已将 URL 复制到剪贴板",
        ["zhTW"] = "複製 URL",
    },
    -- "Lock Tracker" is in the Tracker.lua inside the Translations/Options directory
    ["Unlock Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker entsperren",
        ["esES"] = "Desbloquear rastreador",
        ["esMX"] = "Desbloquear rastreador",
        ["frFR"] = "Déverrouiller la fenêtre du suivi",
        ["koKR"] = "추적기 잠금해제",
        ["ptBR"] = "Desbloquear rastreador",
        ["ruRU"] = "Разблокировать трекер",
        ["zhCN"] = "解锁追踪器",
        ["zhTW"] = "解鎖任務清單",
    },
    ---------------------------------------------------------
    -- Misc Translations
    ["Quest Complete!"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest abgeschlossen!",
        ["esES"] = "¡Misión completada!",
        ["esMX"] = "¡Misión completada!",
        ["frFR"] = "Quête terminée !",
        ["koKR"] = "퀘스트 완료!",
        ["ptBR"] = "Missão concluída!",
        ["ruRU"] = "Задание выполнено!",
        ["zhCN"] = "任务完成！",
        ["zhTW"] = "任務完成！",
    },
    ["Quest Failed!"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest fehlgeschlagen!",
        ["esES"] = "¡Misión fracasada!",
        ["esMX"] = "¡Misión fracasada!",
        ["frFR"] = "Quête échec !",
        ["koKR"] = "퀘스트 실패",
        ["ptBR"] = "Missão fracassada!",
        ["ruRU"] = "Задание провалено!",
        ["zhCN"] = "任务失败！",
        ["zhTW"] = "任務失敗！",
    },
    ["Opening the quest log from Questie is disabled in controller mode. Open it with your controller instead."] = {
        ["enUS"] = true,
        ["deDE"] = "Das Öffnen des Questlogs über Questie ist im Controller-Modus deaktiviert. Öffne es stattdessen mit deinem Controller.", -- AI 🤖
        ["esES"] = "Abrir el registro de misiones desde Questie está desactivado en el modo mando. Ábrelo con tu mando en su lugar.", -- AI 🤖
        ["esMX"] = "Abrir el registro de misiones desde Questie está desactivado en el modo de control. Ábrelo con tu control en su lugar.", -- AI 🤖
        ["frFR"] = "L'ouverture du journal de quêtes depuis Questie est désactivée en mode manette. Ouvrez-le plutôt avec votre manette.", -- AI 🤖
        ["koKR"] = "컨트롤러 모드에서는 Questie에서 퀘스트 로그를 여는 기능이 비활성 화됩니다. 대신 컨트롤러로 여세요.", -- AI 🤖
        ["ptBR"] = "Abrir o diário de missões pelo Questie está desativado no modo controle. Abra-o com o seu controle.", -- AI 🤖
        ["ruRU"] = "Открытие журнала заданий через Questie отключено в режиме контроллера. Откройте его с помощью контроллера.", -- AI 🤖
        ["zhCN"] = "在手柄模式下，无法通过 Questie 打开任务日志。请改用手柄打开。", -- AI 🤖
        ["zhTW"] = "在控制器模式下，無法透過 Questie開啟任務日誌。請改用控制器開 啟。", -- AI 🤖
    },
    ["Can't open Quest Log while in combat. Open it manually."] = {
        ["enUS"] = true,
        ["deDE"] = "Das Quest Log kann nicht im Kampf geöffnet werden. Bitte öffne es manuell.",
        ["esES"] = "No se puede abrir el registro de misiones durante el combate. Ábrelo manualmente.",
        ["esMX"] = "No se puede abrir el registro de misiones durante el combate. Ábrelo manualmente.",
        ["frFR"] = "Impossible d'ouvrir le journal des quêtes en combat. Ouvrez-le manuellement.",
        ["koKR"] = "전투 중에는 퀘스트 목록을 열 수 없습니다. 수동으로 열어주세요.",
        ["ptBR"] = "Não é possível abrir o registro de missões durante o combate. Abra-o manualmente.",
        ["ruRU"] = "Невозможно автоматически открыть журнал заданий, находясь в бою. Откройте его вручную.",
        ["zhCN"] = "战斗中无法打开任务日志，需要手动打开",
        ["zhTW"] = "戰鬥中無法打開任務日誌",
    },
    ["Can't share a Quest while in combat."] = {
        ["enUS"] = true,
        ["deDE"] = "Quests können im Kampf nicht geteilt werden.", -- AI 🤖
        ["esES"] = "No se puede compartir una misión durante el combate.", -- AI 🤖
        ["esMX"] = "No se puede compartir una misión durante el combate.", -- AI 🤖
        ["frFR"] = "Impossible de partager une quête en combat.", -- AI 🤖
        ["koKR"] = "전투 중에는 퀘스트를 공유할 수 없습니다.", -- AI 🤖
        ["ptBR"] = "Não é possível compartilhar uma missão durante o combate.", -- AI 🤖
        ["ruRU"] = "Невозможно поделиться заданием, находясь в бою.", -- AI 🤖
        ["zhCN"] = "战斗中无法共享任务", -- AI 🤖
        ["zhTW"] = "戰鬥中無法分享任務", -- AI 🤖
    },
    ["Quest can't be shared"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest kann nicht geteilt werden", -- AI 🤖
        ["esES"] = "La misión no se puede compartir", -- AI 🤖
        ["esMX"] = "La misión no se puede compartir", -- AI 🤖
        ["frFR"] = "La quête ne peut pas être partagée", -- AI 🤖
        ["koKR"] = "퀘스트를 공유할 수 없습니다", -- AI 🤖
        ["ptBR"] = "A missão não pode ser compartilhada", -- AI 🤖
        ["ruRU"] = "Заданием нельзя поделиться", -- AI 🤖
        ["zhCN"] = "任务无法共享", -- AI 🤖
        ["zhTW"] = "任務無法分享", -- AI 🤖
    },
    ["Maximize Quest"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest maximieren",
        ["esES"] = "Maximizar misión",
        ["esMX"] = "Maximizar misión",
        ["frFR"] = "Maximiser la quête",
        ["koKR"] = "퀘스트 크기 최대화",
        ["ptBR"] = "Maximizar missão",
        ["ruRU"] = "Развернуть задание",
        ["zhCN"] = "最大化任务",
        ["zhTW"] = "最大化任務",
    },
    ["Time's up!"] = {
        ["enUS"] = true,
        ["deDE"] = "Zeit abgelaufen!",
        ["esES"] = "¡Se acabó el tiempo!",
        ["esMX"] = "¡Se acabó el tiempo!",
        ["frFR"] = "Le temps est écoulé !",
        ["koKR"] = "시간 종료!",
        ["ptBR"] = "O tempo acabou!",
        ["ruRU"] = "Время закончилось!",
        ["zhCN"] = "计时结束！",
        ["zhTW"] = "計時結束！",
    },
}

for k, v in pairs(trackerUILocales) do
    l10n.translations[k] = v
end
