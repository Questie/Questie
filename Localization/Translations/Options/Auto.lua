---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local autoOptionsLocales = {
    ["Automatically prevented turning in quest %s. Accept one of these quests first: %s."] = {
        ["enUS"] = true,
    },
    ["Complete %s before turning in %s."] = {
        ["enUS"] = true,
    },
    ["Abandon %s first to make these quests available again: %s."] = {
        ["enUS"] = true,
    },
    ["Automatically prevented turning in quest %s because it would make these quests unavailable: %s. Accept them first."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Abgabe von Quest %s wurde automatisch verhindert, weil dadurch diese Quests nicht mehr verfügbar wären: %s. Nimm sie zuerst an.", -- 🤖
        ["esES"] = "Se impidió entregar automáticamente la misión %s porque hacerlo haría que estas misiones dejaran de estar disponibles: %s. Acéptalas primero.", -- 🤖
        ["esMX"] = "Se impidió entregar automáticamente la misión %s porque hacerlo haría que estas misiones dejaran de estar disponibles: %s. Acéptalas primero.", -- 🤖
        ["frFR"] = "La remise de la quête %s a été automatiquement empêchée, car elle rendrait ces quêtes indisponibles : %s. Acceptez-les d’abord.", -- 🤖
        ["koKR"] = "%s 퀘스트를 완료하면 다음 퀘스트를 수락할 수 없으므로 자동으로 완료를 막았습니다: %s. 먼저 해당 퀘스트를 수락하세요.", -- 🤖
        ["ptBR"] = "A entrega da missão %s foi impedida automaticamente porque isso deixaria estas missões indisponíveis: %s. Aceite-as primeiro.", -- 🤖
        ["ruRU"] = "Предотвращена автоматическая сдача задания %s, поскольку из-за этого станут недоступны следующие задания: %s. Сначала примите их.",
        ["zhCN"] = "已自动阻止交付任务 %s，因为交付后以下任务将无法接取：%s。请先接取这些任务。", -- 🤖
        ["zhTW"] = "已自動阻止交回任務 %s，因為交回後以下任務將無法接受：%s。請先接受這些任務。", -- 🤖
    },
    ["Auto Options"] = { -- this is for a feature called Questie Auto, which auto-accepts and auto-completes quests
        ["enUS"] = true,
        ["deDE"] = "Automatische Optionen", -- 🤖 Gemini Flash 3.8
        ["esES"] = "Opciones de automatización", -- 🤖 Gemini Flash 3.8
        ["esMX"] = "Opciones de automatización", -- 🤖 Gemini Flash 3.8
        ["frFR"] = "Options automatiques", -- 🤖 Gemini Flash 3.8
        ["koKR"] = "자동 수행 설정", -- 🤖 Gemini Flash 3.8
        ["ptBR"] = "Opções automáticas", -- 🤖 Gemini Flash 3.8
        ["ruRU"] = "Настройки автоматизации",
        ["zhCN"] = "自动选项", -- 🤖 Gemini Flash 3.8
        ["zhTW"] = "自動選項", -- 🤖 Gemini Flash 3.8
    },
    ["Auto Complete Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Quests automatisch abschließen",
        ["esES"] = "Entregar misiones",
        ["esMX"] = "Entregar misiones",
        ["frFR"] = "Remettre des quêtes",
        ["koKR"] = "퀘스트 자동 완료",
        ["ptBR"] = "Entregar missões",
        ["ruRU"] = "Вкл/выкл",
        ["zhCN"] = "自动交任务",
        ["zhTW"] = "自動回任務",
    },
    ["If checked, Questie will automatically hand in finished quests when talking to NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn aktiviert, wird Questie automatisch Quests abgeben.",
        ["esES"] = "Si está seleccionado, Questie entregará automáticamente las misiones completadas cuando hables con los PNJ.",
        ["esMX"] = "Si está seleccionado, Questie entregará automáticamente las misiones completadas cuando hables con los PNJ.",
        ["frFR"] = "Si cette option est cochée, Questie remettra automatiquement les quêtes terminées en parlant aux PNJ.",
        ["koKR"] = "이 옵션을 선택하면 Questie는 NPC와 대화할 때 완료된 퀘스트를 자동으로 제출합니다.",
        ["ptBR"] = "Se marcado, o Questie entregará automaticamente missões concluídas ao falar com NPCs.",
        ["ruRU"] = "Когда включено, задания будут завершаться автоматически при разговоре с NPC",
        ["zhCN"] = "启用时，与NPC对话时会自动提交已完成的任务",
        ["zhTW"] = "啟用時，和 NPC 對話會自動交回已完成的任務",
    },
    ["Auto Accept"] = {
        ["enUS"] = true,
        ["deDE"] = "Quests automatisch annehmen",
        ["esES"] = "Aceptación automática",
        ["esMX"] = "Aceptación automática",
        ["frFR"] = "Acceptation automatique",
        ["koKR"] = "자동 수락",
        ["ptBR"] = "Aceitação automática",
        ["ruRU"] = "Автопринятие",
        ["zhCN"] = "自动接任务",
        ["zhTW"] = "自動接任務",
    },
    ["If checked, Questie will automatically accept quest dialogs when they appear, depending on the rules below."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn aktiviert, wird Questie automatisch Quests annehmen, abhängig von den unten stehenden Regeln.",
        ["esES"] = "Si está seleccionado, Questie aceptará automáticamente las misiones cuando aparezcan, dependiendo de las reglas a continuación.",
        ["esMX"] = "Si está seleccionado, Questie aceptará automáticamente las misiones cuando aparezcan, dependiendo de las reglas a continuación.",
        ["frFR"] = "Si cette option est cochée, Questie acceptera automatiquement les quêtes lorsqu'elles apparaissent, en fonction des règles ci-dessous.",
        ["koKR"] = "이 옵션을 선택하면 Questie는 아래 규칙에 따라 퀘스트 대화 상자가 나타날 때 자동으로 수락합니다.",
        ["ptBR"] = "Se marcado, Questie aceitará automaticamente as missões quando aparecerem, dependendo das regras abaixo.",
        ["ruRU"] = "Когда включено, задания будут приниматься автоматически в зависимости от правил ниже",
        ["zhCN"] = "启用时，会根据下列规则，在任务对话框出现时自动接任务",
        ["zhTW"] = "啟用時，會根據下方的規則，在任務對話框出現時自動接受任務",
    },
    ["Rules for NPCs"] = {
        ["enUS"] = true,
        ["deDE"] = "Regeln für NPCs",
        ["esES"] = "Reglas para PNJ",
        ["esMX"] = "Reglas para PNJ",
        ["frFR"] = "Règles pour les PNJ",
        ["koKR"] = "NPC에 대한 규칙",
        ["ptBR"] = "Regras para NPCs",
        ["ruRU"] = "Правила для NPC",
        ["zhCN"] = "NPC 相关规则",
        ["zhTW"] = "NPC 相關規則",
    },
    ["Rules for players"] = {
        ["enUS"] = true,
        ["deDE"] = "Regeln für Spieler",
        ["esES"] = "Reglas para jugadores",
        ["esMX"] = "Reglas para jugadores",
        ["frFR"] = "Règles pour les joueurs",
        ["koKR"] = "플레이어에 대한 규칙",
        ["ptBR"] = "Regras para jogadores",
        ["ruRU"] = "Правила для игроков",
        ["zhCN"] = "玩家相关规则",
        ["zhTW"] = "玩家相關規則",
    },
    ["Automatically accept normal quests from NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "Normale Quests automatisch von NPCs annehmen.",
        ["esES"] = "Acepta automáticamente misiones normales de PNJ.",
        ["esMX"] = "Acepta automáticamente misiones normales de PNJ.",
        ["frFR"] = "Accepte automatiquement les quêtes normales des PNJ.",
        ["koKR"] = "NPC로부터 일반 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões normais de NPCs.",
        ["ruRU"] = "Автопринятие обычных заданий от NPC",
        ["zhCN"] = "自动接受 NPC 提供的普通任务",
        ["zhTW"] = "自動接受 NPC 提供的一般任務",
    },
    ["Automatically accept repeatable quests (including dailies) from NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "Wiederholbare Quests (inkl. Dailies) automatisch von NPCs annehmen.",
        ["esES"] = "Acepta automáticamente misiones repetibles (incluidas las diarias) de PNJ.",
        ["esMX"] = "Acepta automáticamente misiones repetibles (incluidas las diarias) de PNJ.",
        ["frFR"] = "Accepte automatiquement les quêtes répétables (y compris les quêtes quotidiennes) des PNJ.",
        ["koKR"] = "NPC로부터 반복 가능한 퀘스트(일일 퀘스트 포함)를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões repetíveis (incluindo diárias) de NPCs.",
        ["ruRU"] = "Автопринятие повторяемых заданий (включая ежедневные) от NPC",
        ["zhCN"] = "自动接受 NPC 提供的可重复任务（包括每日任务）",
        ["zhTW"] = "自動接受 NPC 提供的可重複任務（包括每日任務）",
    },
    ["Automatically accept dungeon and raid quests from NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "Instanz- und Raid Quests automatisch von NPCs annehmen.",
        ["esES"] = "Acepta automáticamente misiones de mazmorras y bandas de PNJ.",
        ["esMX"] = "Acepta automáticamente misiones de calabozos y bandas de PNJ.",
        ["frFR"] = "Accepte automatiquement les quêtes de donjons et de raids des PNJ.",
        ["koKR"] = "NPC로부터 던전 및 레이드 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões de masmorras e raides de NPCs.",
        ["ruRU"] = "Автопринятие заданий подземелий и рейдов от NPC",
        ["zhCN"] = "自动接受 NPC 提供的地下城和团队副本任务",
        ["zhTW"] = "自動接受 NPC 提供的地下城與團隊任務",
    },
    ["Automatically accept PvP quests from NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "PvP Quests automatisch von NPCs annehmen.",
        ["esES"] = "Acepta automáticamente misiones de JcJ de PNJ.",
        ["esMX"] = "Acepta automáticamente misiones de JcJ de PNJ.",
        ["frFR"] = "Accepte automatiquement les quêtes JcJ des PNJ.",
        ["koKR"] = "NPC로부터 PvP 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões de JxJ de NPCs.",
        ["ruRU"] = "Автопринятие PVP-заданий от NPC",
        ["zhCN"] = "自动接受 NPC 提供的 PvP 任务",
        ["zhTW"] = "自動接受 NPC 提供的 PvP 任務",
    },
    ["Automatically accept event quests (including event dailies) from NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "Event Quests (inkl. Event Dailies) automatisch von NPCs annehmen.",
        ["esES"] = "Acepta automáticamente misiones de eventos (incluidas las diarias de evento) de PNJ.",
        ["esMX"] = "Acepta automáticamente misiones de eventos (incluidas las diarias de evento) de PNJ.",
        ["frFR"] = "Accepte automatiquement les quêtes d’événement (y compris les quêtes quotidiennes d’événement) des PNJ.",
        ["koKR"] = "NPC로부터 이벤트 퀘스트(이벤트 일일 퀘스트 포함)를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões de eventos (incluindo diárias de evento) de NPCs.",
        ["ruRU"] = "Автопринятие заданий игровых событий (включая ежедневные) от NPC",
        ["zhCN"] = "自动接受 NPC 提供的活动任务（包括节日日常）",
        ["zhTW"] = "自動接受 NPC 提供的活動任務（包括活動日常）",
    },
    ["Automatically accept trivial (low-level) quests from NPCs."] = {
        ["enUS"] = true,
        ["deDE"] = "Triviale (niedrigstufige) Quests automatisch von NPCs annehmen.",
        ["esES"] = "Acepta automáticamente misiones triviales (de bajo nivel) de PNJ.",
        ["esMX"] = "Acepta automáticamente misiones triviales (de bajo nivel) de PNJ.",
        ["frFR"] = "Accepte automatiquement les quêtes triviales (de bas niveau) des PNJ.",
        ["koKR"] = "NPC로부터 저레벨 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões triviais (de baixo nível) de NPCs.",
        ["ruRU"] = "Автопринятие простых (низкоуровневых) заданий от NPC",
        ["zhCN"] = "自动接受 NPC 提供的琐碎（低等级）任务",
        ["zhTW"] = "自動接受來自 NPC 的低等級任務",
    },
    ["Automatically accept normal quests from players."] = {
        ["enUS"] = true,
        ["deDE"] = "Normale Quests automatisch von Spielern annehmen.",
        ["esES"] = "Acepta automáticamente las misiones normales de los jugadores.",
        ["esMX"] = "Acepta automáticamente las misiones normales de los jugadores.",
        ["frFR"] = "Accepter automatiquement les quêtes normales des joueurs",
        ["koKR"] = "플레이어로부터 일반 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceitar automaticamente missões normais dos jogadores",
        ["ruRU"] = "Автопринятие обычных заданий от игроков",
        ["zhCN"] = "自动接受来自玩家的普通任务",
        ["zhTW"] = "自動接受來自玩家的一般任務",
    },
    ["Automatically accept repeatable quests (including dailies) from players."] = {
        ["enUS"] = true,
        ["deDE"] = "Wiederholbare Quests (inkl. Dailies) automatisch von Spielern annehmen.",
        ["esES"] = "Acepta automáticamente misiones repetibles (incluidas las diarias) de los jugadores.",
        ["esMX"] = "Acepta automáticamente misiones repetibles (incluidas las diarias) de los jugadores.",
        ["frFR"] = "Accepter automatiquement les quêtes répétables (y compris les quotidiennes) des joueurs",
        ["koKR"] = "플레이어로부터 반복 가능한 퀘스트(일일 퀘스트 포함)를 자동으로 수락합니다.",
        ["ptBR"] = "Aceitar automaticamente missões repetíveis (incluindo diárias) dos jogadores",
        ["ruRU"] = "Автопринятие повторяемых заданий (включая ежедневные) от игроков",
        ["zhCN"] = "自动接受来自玩家的可重复任务（包括日常）",
        ["zhTW"] = "自動接受來自玩家的可重覆任務（包含日常）",
    },
    ["Automatically accept dungeon and raid quests from players."] = {
        ["enUS"] = true,
        ["deDE"] = "Dungeon- und Schlachtzug-Quests automatisch von Spielern annehmen.",
        ["esES"] = "Acepta automáticamente misiones de mazmorra y banda de los jugadores.",
        ["esMX"] = "Acepta automáticamente misiones de calabozo y banda de los jugadores.",
        ["frFR"] = "Accepte automatiquement les quêtes de donjon et de raid des joueurs.",
        ["koKR"] = "플레이어로부터 던전 및 레이드 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões de masmorra e raide dos jogadores.",
        ["ruRU"] = "Автопринятие заданий подземелий и рейдов от игроков",
        ["zhCN"] = "自动接受来自玩家的地下城和团队任务",
        ["zhTW"] = "自動接受來自玩家的地下城和團隊任務",
    },
    ["Automatically accept PvP quests from players."] = {
        ["enUS"] = true,
        ["deDE"] = "PvP-Quests automatisch von Spielern annehmen.",
        ["esES"] = "Acepta automáticamente las misiones de JcJ de los jugadores.",
        ["esMX"] = "Acepta automáticamente las misiones de JcJ de los jugadores.",
        ["frFR"] = "Accepter automatiquement les quêtes JcJ des joueurs",
        ["koKR"] = "플레이어로부터 PvP 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceitar automaticamente missões JxJ dos jogadores",
        ["ruRU"] = "Автопринятие PVP-заданий от игроков",
        ["zhCN"] = "自动接受来自玩家的 PvP 任务",
        ["zhTW"] = "自動接受來自玩家的 PvP 任務",
    },
    ["Automatically accept event quests (including event dailies) from players."] = {
        ["enUS"] = true,
        ["deDE"] = "Event-Quests (inkl. Event-Dailies) automatisch von Spielern annehmen.",
        ["esES"] = "Acepta automáticamente misiones de evento (incluidos los diarios de eventos) de los jugadores.",
        ["esMX"] = "Acepta automáticamente misiones de evento (incluidos los diarios de eventos) de los jugadores.",
        ["frFR"] = "Accepte automatiquement les quêtes d'événement (y compris les quotidiennes d'événement) des joueurs.",
        ["koKR"] = "플레이어로부터 이벤트 퀘스트(이벤트 일일 퀘스트 포함)를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões de evento (incluindo diárias de evento) dos jogadores.",
        ["ruRU"] = "Автопринятие заданий игровых событий (включая ежедневные) от игроков",
        ["zhCN"] = "自动接受来自玩家的节日任务（包括节日日常）",
        ["zhTW"] = "自動接受來自玩家的節慶任務（包括節慶日常）",
    },
    ["Automatically accept trivial (low-level) quests from players."] = {
        ["enUS"] = true,
        ["deDE"] = "Triviale (niedrigstufige) Quests automatisch von Spielern annehmen.",
        ["esES"] = "Acepta automáticamente misiones triviales (de bajo nivel) de los jugadores.",
        ["esMX"] = "Acepta automáticamente misiones triviales (de bajo nivel) de los jugadores.",
        ["frFR"] = "Accepte automatiquement les quêtes triviales (de bas niveau) des joueurs.",
        ["koKR"] = "플레이어로부터 저레벨 퀘스트를 자동으로 수락합니다.",
        ["ptBR"] = "Aceita automaticamente missões triviais (de baixo nível) dos jogadores.",
        ["ruRU"] = "Автопринятие простых (низкоуровневых) заданий от игроков",
        ["zhCN"] = "自动接受来自玩家的低等级任务",
        ["zhTW"] = "自動接受來自玩家的低等級任務",
    },
    ["Dungeon/Raid Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Dungeon-/Schlachtzug-Quests",
        ["esES"] = "Misiones de mazmorra y banda",
        ["esMX"] = "Misiones de calabozo y banda",
        ["frFR"] = "Quêtes de donjon/raid",
        ["koKR"] = "던전/레이드 퀘스트",
        ["ptBR"] = "Missões de masmorra/raide",
        ["ruRU"] = "Подземелья/рейды",
        ["zhCN"] = "地下城/团队任务",
        ["zhTW"] = "地下城/團隊任務",
    },
    ["Trivial Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Triviale Quests",
        ["esES"] = "Misiones triviales",
        ["esMX"] = "Misiones triviales",
        ["frFR"] = "Quêtes triviales",
        ["koKR"] = "사소한 퀘스트",
        ["ptBR"] = "Missões triviais",
        ["ruRU"] = "Простые задания",
        ["zhCN"] = "低等级任务",
        ["zhTW"] = "低等級任務",
    },
    ["Auto Reject"] = {
        ["enUS"] = true,
        ["deDE"] = "Quests automatisch ablehnen",
        ["esES"] = "Rechazo automático",
        ["esMX"] = "Rechazo automático",
        ["frFR"] = "Rejet automatique",
        ["koKR"] = "자동 거절",
        ["ptBR"] = "Rejeição automática",
        ["ruRU"] = "Автоотклонение",
        ["zhCN"] = "自动拒绝",
        ["zhTW"] = "自動拒絕",
    },
    ["Reject quests shared in battlegrounds"] = {
        ["enUS"] = true,
        ["deDE"] = "Quests in Schlachtfeldern automatisch ablehnen",
        ["esES"] = "Rechazar misiones compartidas en campos de batalla",
        ["esMX"] = "Rechazar misiones compartidas en campos de batalla",
        ["frFR"] = "Rejeter les quêtes partagées dans les champs de bataille",
        ["koKR"] = "전장에서 공유된 퀘스트 거절",
        ["ptBR"] = "Rejeitar missões compartilhadas em campos de batalha",
        ["ruRU"] = "Отклонять на полях боя",
        ["zhCN"] = "拒绝在战场中共享的任务",
        ["zhTW"] = "拒絕在戰場中分享的任務",
    },
    ["Automatically reject quests shared by players while in a battleground instance. This feature overrides autoaccept behavior."] = {
        ["enUS"] = true,
        ["deDE"] = "Quests, die in Schlachtfeldern geteilt werden, automatisch ablehnen.",
        ["esES"] = "Rechaza automáticamente las misiones compartidas por los jugadores mientras estás en un campo de batalla. Esta característica anula la aceptación automática.",
        ["esMX"] = "Rechaza automáticamente las misiones compartidas por los jugadores mientras estás en un campo de batalla. Esta característica anula la aceptación automática.",
        ["frFR"] = "Rejette automatiquement les quêtes partagées par les joueurs pendant une instance de champ de bataille. Cette fonctionnalité remplace le comportement d'acceptation automatique.",
        ["koKR"] = "전장 인스턴스에서 플레이어가 공유한 퀘스트를 자동으로 거절합니다. 이 기능은 자동 수락 동작을 무시합니다.",
        ["ptBR"] = "Rejeita automaticamente missões compartilhadas por jogadores enquanto estiver em uma instância de campo de batalha. Esta funcionalidade substitui o comportamento de aceitação automática.",
        ["ruRU"] = "Автоматически отклонять задания, предлагаемые другими игроками, находясь на поле боя. Эта настройка отменяет поведение автопринятия",
        ["zhCN"] = "在战场中，自动拒绝其他玩家分享的任务。此选项会覆盖自动接受行为",
        ["zhTW"] = "在戰場中時，自動拒絕其他玩家分享的任務。此選項會取代自動接受",
    },
    ["Reject quests shared by non-friends"] = {
        ["enUS"] = true,
        ["deDE"] = "Quests von Nicht-Freunden automatisch ablehnen",
        ["esES"] = "Rechazar misiones compartidas por no amigos",
        ["esMX"] = "Rechazar misiones compartidas por no amigos",
        ["frFR"] = "Rejeter les quêtes partagées par des non-amis",
        ["koKR"] = "친구 목록에 없는 플레이어가 공유한 퀘스트 거절",
        ["ptBR"] = "Rejeitar missões compartilhadas por não-amigos",
        ["ruRU"] = "Отклонять от не-друзей",
        ["zhCN"] = "拒绝非好友分享的任务",
        ["zhTW"] = "拒絕非好友分享的任務",
    },
    ["Automatically reject quests shared by players that aren't on your friends list. This feature overrides autoaccept behavior."] = {
        ["enUS"] = true,
        ["deDE"] = "Quests, die von Nicht-Freunden geteilt werden, automatisch ablehnen.",
        ["esES"] = "Rechaza automáticamente misiones compartidas por jugadores que no están en tu lista de amigos. Esta característica anula la aceptación automática.",
        ["esMX"] = "Rechaza automáticamente misiones compartidas por jugadores que no están en tu lista de amigos. Esta característica anula la aceptación automática.",
        ["frFR"] = "Rejette automatiquement les quêtes partagées par des joueurs qui ne sont pas dans votre liste d'amis. Cette fonctionnalité remplace le comportement d'acceptation automatique.",
        ["koKR"] = "친구 목록에 없는 플레이어가 공유한 퀘스트를 자동으로 거절합니다. 이 기능은 자동 수락 동작을 무시합니다.",
        ["ptBR"] = "Rejeita automaticamente missões compartilhadas por jogadores que não estão na sua lista de amigos. Esta funcionalidade substitui o comportamento de aceitação automática.",
        ["ruRU"] = "Автоматически отклонять задания, предлагаемые другими игроками, которые не в списке ваших друзей. Эта настройка отменяет поведение автопринятия",
        ["zhCN"] = "自动拒绝非好友分享的任务。此选项会覆盖自动接受行为",
        ["zhTW"] = "自動拒絕由不在你的好友名單中的玩家所分享的任務。此選項會取代自動接受",
    },
    ["Protect breadcrumb and missable quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Brotkrumen-Quests und verpassbare Quests schützen", -- 🤖
        ["esES"] = "Proteger misiones de rastro y misiones que se pueden perder", -- 🤖
        ["esMX"] = "Proteger misiones de migajas y misiones que se pueden perder", -- 🤖
        ["frFR"] = "Protéger les quêtes d’orientation et les quêtes que vous pourriez manquer", -- 🤖
        ["koKR"] = "길잡이 퀘스트와 놓칠 수 있는 퀘스트 보호", -- 🤖
        ["ptBR"] = "Proteger missões de encaminhamento e missões que podem ser perdidas", -- 🤖
        ["ruRU"] = "Защищать предзадания и пропускаемые задания",
        ["zhCN"] = "保护线索任务和可能错过的任务", -- 🤖
        ["zhTW"] = "保護線索任務和可能錯過的任務", -- 🤖
    },
    ["Automatically abandon a quest if you accept it before completing its breadcrumb or if accepting it would lock you out of another quest you could do first. Block turn-ins that would make another available quest impossible to accept. Repeatable quests are excluded from turn-in protection."] = {
        ["enUS"] = true,
        ["deDE"] = "Bricht eine Quest automatisch ab, wenn du sie vor Abschluss ihrer Brotkrumen-Quest annimmst oder wenn die Annahme eine andere Quest sperren würde, die du zuerst erledigen könntest. Verhindert die Abgabe einer Quest, wenn du danach eine andere verfügbare Quest nicht mehr annehmen könntest. Wiederholbare Quests sind vom Schutz bei der Abgabe ausgenommen.", -- 🤖
        ["esES"] = "Abandona automáticamente una misión si la aceptas antes de completar su misión de rastro o si aceptarla te impediría hacer otra que podrías completar primero. Impide entregar una misión si al hacerlo ya no podrías aceptar otra que aún está disponible. Esta protección al entregar misiones no se aplica a las misiones repetibles.", -- 🤖
        ["esMX"] = "Abandona automáticamente una misión si la aceptas antes de completar su misión de migajas o si aceptarla te impediría hacer otra que podrías completar primero. Impide entregar una misión si al hacerlo ya no podrías aceptar otra que aún está disponible. Esta protección al entregar misiones no se aplica a las misiones repetibles.", -- 🤖
        ["frFR"] = "Abandonne automatiquement une quête si vous l’acceptez avant d’avoir terminé sa quête d’orientation ou si l’accepter vous empêcherait de faire une autre quête que vous pourriez terminer d’abord. Empêche de rendre une quête si cela vous empêche d’en accepter une autre encore disponible. La protection à la remise ne s’applique pas aux quêtes répétables.", -- 🤖
        ["koKR"] = "길잡이 퀘스트를 완료하기 전에 후속 퀘스트를 수락하거나, 수락 시 먼저 완료할 수 있는 다른 퀘스트를 진행할 수 없게 되면 해당 퀘스트를 자동으로 포기합니다. 퀘스트를 완료하면 아직 수락할 수 있는 다른 퀘스트를 더는 수락할 수 없게 되는 경우, 완료를 막습니다. 반복 퀘스트는 완료 시 보호 대상에서 제외됩니다.", -- 🤖
        ["ptBR"] = "Abandona automaticamente uma missão se você a aceitar antes de concluir sua missão de encaminhamento ou se aceitá-la impedir você de fazer outra missão que poderia concluir primeiro. Impede a entrega de uma missão se isso impedir você de aceitar outra missão ainda disponível. A proteção na entrega não se aplica a missões repetíveis.", -- 🤖
        ["ruRU"] = "Задание будет автоматически отменено, если вы примете его до завершения предзадания или если его принятие заблокирует доступ к другому заданию, которое вы могли бы выполнить раньше. Блокирует сдачу заданий, если это сделает невозможным принятие другого доступного задания. Повторяемые задания исключаются из защиты от сдачи",
        ["zhCN"] = "如果你在线索任务完成前接取后续任务，或接取任务会导致你无法完成另一个原本可以先做的任务，则自动放弃所接取的任务。如果交付任务会使另一个当前可接取的任务变得无法接取，则阻止交付。交付保护不适用于可重复任务。", -- 🤖
        ["zhTW"] = "如果你在線索任務完成前接受後續任務，或接受任務會讓你無法完成另一個原本可以先做的任務，則會自動放棄所接受的任務。如果交回任務會使另一個目前可接受的任務變得無法接受，則會阻止交回。交回保護不適用於可重複任務。", -- 🤖
    },
    ["Automatically abandoned quest %s because accepting it would make %s unavailable."] = {
        ["enUS"] = true,
        ["deDE"] = "Quest %s wurde automatisch abgebrochen, weil ihre Annahme %s nicht verfügbar machen würde.", -- 🤖
        ["esES"] = "Se ha abandonado automáticamente la misión %s porque aceptarla haría que %s dejara de estar disponible.", -- 🤖
        ["esMX"] = "Se abandonó automáticamente la misión %s porque aceptarla haría que %s dejara de estar disponible.", -- 🤖
        ["frFR"] = "La quête %s a été abandonnée automatiquement, car l’accepter rendrait %s indisponible.", -- 🤖
        ["koKR"] = "%s 퀘스트를 수락하면 %s 퀘스트를 진행할 수 없게 되므로 자동으로 포기했습니다.", -- 🤖
        ["ptBR"] = "A missão %s foi abandonada automaticamente porque aceitá-la deixaria %s indisponível.", -- 🤖
        ["ruRU"] = "Задание %s автоматически отменено, поскольку его принятие сделало бы недоступным %s.",
        ["zhCN"] = "已自动放弃任务 %s，因为接取它会使 %s 无法接取。", -- 🤖
        ["zhTW"] = "已自動放棄任務 %s，因為接受它會讓 %s 無法接受。", -- 🤖
    },
    ["Further Auto customization is coming in a future Questie update."] = {
        ["enUS"] = true,
        ["deDE"] = "Weitere Anpassungsmöglichkeiten werden in einem zukünftigen Questie-Update kommen.",
        ["esES"] = "Una mayor personalización automática llegará en una futura actualización de Questie.",
        ["esMX"] = "Una mayor personalización automática llegará en una futura actualización de Questie.",
        ["frFR"] = "Des personnalisations automatiques supplémentaires arriveront dans une future mise à jour de Questie.",
        ["koKR"] = "추후 Questie 업데이트에서 더 많은 자동화 커스터마이징 기능이 제공될 예정입니다.",
        ["ptBR"] = "Mais personalizações automáticas estão chegando em uma futura atualização de Questie.",
        ["ruRU"] = "Другие настройки автоматизации будут добавлены в будущих версиях Questie.",
        ["zhCN"] = "未来版本会提供更多自定义功能",
        ["zhTW"] = "未來的版本會提供更多自訂自動的功能",
    },
}

for k, v in pairs(autoOptionsLocales) do
    l10n.translations[k] = v
end
