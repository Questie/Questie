---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local trackerOptionsLocales = {
    ["Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker",
        ["esES"] = "Rastreador",
        ["esMX"] = "Rastreador",
        ["frFR"] = "Suivi",
        ["koKR"] = "추적기",
        ["ptBR"] = "Rastreador",
        ["ruRU"] = "Трекер",
        ["zhCN"] = "追踪器",
        ["zhTW"] = "任務清單",
    },
    ["Tracker Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Questie-Tracker Einstellungen",
        ["esES"] = "Opciones del rastreador",
        ["esMX"] = "Opciones del rastreador",
        ["frFR"] = "Options du suivi",
        ["koKR"] = "퀘스트 추적기 설정",
        ["ptBR"] = "Opções do rastreador",
        ["ruRU"] = "Настройки Трекера заданий",
        ["zhCN"] = "追踪器选项",
        ["zhTW"] = "任務清單選項",
    },
    ---------------------------------------------------------
    ["Auto Track Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Quests automatisch verfolgen",
        ["esES"] = "Rastrear misiones automáticamente",
        ["esMX"] = "Rastrear misiones automáticamente",
        ["frFR"] = "Suivi auto des quêtes",
        ["koKR"] = "자동 추적 퀘스트",
        ["ptBR"] = "Missões de rastreamento automático",
        ["ruRU"] = "Автоотслеживание",
        ["zhCN"] = "自动追踪任务",
        ["zhTW"] = "自動追蹤所有任務",
    },
    ["This is the same as \"Enable Automatic Quest Tracking\" in the Blizzard Interface Options. If checked, the Questie Tracker will automatically track all Quests in your Quest Log. Disabling this option will untrack all Quests. You will have to manually select which Quests to track.\n\nNOTE: \"Show Complete Quests\" is disabled while this option is not being used."] = {
        ["enUS"] = true,
        ["deDE"] = "Dies ist dasselbe wie \"Automatische Questverfolgung aktivieren\" in den Schnittstellenoptionen. Wenn aktiviert, verfolgt der Questie-Tracker automatisch alle Quests im Questlog. Dies verhindert die manuelle Verfolgung durch \"Shift + Linksklick\".",
        ["esES"] = "Esto es lo mismo que \"Activar el seguimiento automático de misiones\" en las opciones de la interfaz. Si está seleccionado, el rastreador rastreará automáticamente todas las misiones en tu registro. Esto evita el seguimiento manual de clic de cambio.",
        ["esMX"] = "Esto es lo mismo que \"Activar el seguimiento automático de misiones\" en las opciones de la interfaz. Si está seleccionado, el rastreador rastreará automáticamente todas las misiones en tu registro. Esto evita el seguimiento manual de clic de cambio.",
        ["frFR"] = "Cela revient à utiliser « Activer le suivi automatique des quêtes » dans les options d'interface. Le suivi des quêtes suivra alors automatiquement toutes les quêtes de votre journal et cela empêchera le suivi manuel Maj-clic.",
        ["koKR"] = "인터페이스 옵션의 \"자동 퀘스트 추적 사용 \"과 동일합니다. 활성화하면 Questie Tracker가 로그의 모든 퀘스트를 자동으로 추적합니다. 이렇게하면 Shift- 클릭 수동 추적이 방지됩니다.",
        ["ptBR"] = "É o mesmo que \"Ativar rastreamento automático de missões\" nas opções da interface. Se marcado, o rastreador rastreia automaticamente todas as missões em seu registro. Isso evita o rastreamento manual com a tecla Shift pressionada.",
        ["ruRU"] = "Когда включено, Трекер будет автоматически отслеживать все задания в вашем журнале (это то же самое, что и \"Отслеживание заданий\" в настройках интерфейса игры). Отключение данной настройки приведет к отмене отслеживания всех заданий в вашем журнале, вам придется вручную выбрать задания для отслеживания.\n\nПРИМЕЧАНИЕ: Настройка \"Выполненные задания\" будет отключена при отключении данной настройки",
        ["zhCN"] = "这与暴雪界面选项中的\"启用自动任务追踪\"相同。启用时，Questie追踪器将自动追踪日志中的所有任务。关闭此选项可以取消所有追踪的任务，需要手动选择。\n\n注意：停用本选项也会停用\"显示已完成的任务\"",
        ["zhTW"] = "和遊戲內建的選項 \"啟用自動追蹤任務\" 相同。啟用時，Questie任務清單將會自動追蹤任務日誌中的所有任務。停用此選項將會取消追蹤所有任務，必須手動選擇要追蹤的任務。\n\n注意：停用此選項時也會停用 \"顯示已完成的任務\"",
    },
    ---------------------------------------------------------
    ["Show Completed Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Abgeschlossene Quests anzeigen",
        ["esES"] = "Mostrar misiones completadas",
        ["esMX"] = "Mostrar misiones completadas",
        ["frFR"] = "Afficher les quêtes terminées",
        ["koKR"] = "완료된 퀘스트 표시",
        ["ptBR"] = "Mostrar missões concluídas",
        ["ruRU"] = "Выполненные задания",
        ["zhCN"] = "显示已完成的任务",
        ["zhTW"] = "顯示已完成的任務",
    },
    ["If checked, completed Quests will show in the Questie Tracker.\n\nNOTE: This setting only works when \"Auto Track Quests\" is enabled."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden abgeschlossene Quests im Questie-Tracker angezeigt.\n\nHINWEIS: Diese Einstellung funktioniert nur, wenn \"Quests automatisch verfolgen\" aktiviert ist.",
        ["esES"] = "Si está seleccionado, las misiones completadas se mostrarán en el rastreador.\n\nNOTA: Esta configuración solo funciona cuando el \"Rastrear misiones automáticamente\" está seleccionado.",
        ["esMX"] = "Si está seleccionado, las misiones completadas se mostrarán en el rastreador.\n\nNOTA: Esta configuración solo funciona cuando el \"Rastrear misiones automáticamente\" está seleccionado.",
        ["frFR"] = "Si cette option est cochée, les quêtes terminées s'afficheront dans le suivi.\n\nREMARQUE : Ce paramètre ne fonctionne que lorsque l'option « Suivi automatique des quêtes » est cochée.",
        ["koKR"] = "이 옵션을 선택하면 완료된 퀘스트가 Questie 추적기에 표시됩니다.\n\n참고: 이 설정은 \"자동 퀘스트 추적\"이 활성화된 경우에만 작동합니다.",
        ["ptBR"] = "Se marcado, as missões concluída serão exibidas no rastreador de missões de Questie.\n\nNOTA: Esta configuração só funciona quando \"Rastrear missões automaticamente\" está marcado.",
        ["ruRU"] = "Показать/скрыть выполненные задания в Трекере.\n\nПРИМЕЧАНИЕ: Эта настройка работает только при включенной настройке \"Автоотслеживание\"",
        ["zhCN"] = "启用时，任务列表中会显示已完成的任务\n\n注意: 必须先启用 \"自动追踪所有任务\"，此设置才有用",
        ["zhTW"] = "啟用時，任務清單中會顯示已完成的任務\n\n注意: 必須先啟用 \"自動追蹤所有任務\"，此設定才有效果",
    },
    ---------------------------------------------------------
    ["Show Quest Level"] = {
        ["enUS"] = true,
        ["deDE"] = "Questlevel anzeigen",
        ["esES"] = "Mostrar nivel de misión",
        ["esMX"] = "Mostrar nivel de misión",
        ["frFR"] = "Afficher le niveau des quêtes",
        ["koKR"] = "퀘스트 레벨 표시",
        ["ptBR"] = "Mostrar nível da missão",
        ["ruRU"] = "Уровень заданий",
        ["zhCN"] = "显示任务等级",
        ["zhTW"] = "顯示任務等級",
    },
    ["If checked, the Quest Level Tags for Quest Titles will show in the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden die Quest-Level-Tags für Quest-Titel im Questie-Tracker angezeigt.",
        ["esES"] = "Si está seleccionado, el nivel de la misión se mostrará en el rastreador.",
        ["esMX"] = "Si está seleccionado, el nivel de la misión se mostrará en el rastreador.",
        ["frFR"] = "Si cette option est cochée, le niveau de la quête sera affiché dans le suivi.",
        ["koKR"] = "이 옵션을 선택하면 퀘스트 제목에 대한 퀘스트 레벨 태그가 Questie 트래커에 표시됩니다.",
        ["ptBR"] = "Se marcado, o nível da missão será mostrado no rastreador.",
        ["ruRU"] = "Показать/скрыть уровень заданий слева от их названий",
        ["zhCN"] = "启用时，任务标题的任务等级将显示在Questie追踪窗口",
        ["zhTW"] = "啟用時，任務清單中的任務標題將會顯示任務等級",
    },
    ["Only Show Quests In Current Zone"] = {
        ["enUS"] = true,
        ["deDE"] = "Nur Quests im aktuellen Gebiet anzeigen",
        ["esES"] = "Mostrar solo misiones de la zona actual", -- AI 🤖
        ["esMX"] = "Mostrar solo misiones de la zona actual", -- AI 🤖
        ["frFR"] = "Afficher uniquement les quêtes de la zone actuelle", -- AI 🤖
        ["koKR"] = "현재 지역의 퀘스트만 표시", -- AI 🤖
        ["ptBR"] = "Mostrar apenas missões da zona atual", -- AI 🤖
        ["ruRU"] = "Только задания текущей зоны", -- AI 🤖
        ["zhCN"] = "只显示当前区域的任务", -- AI 🤖
        ["zhTW"] = "只顯示目前區域的任務", -- AI 🤖
    },
    ["If checked, the Questie Tracker only shows Quests of the zone you are in. Quests of other zones are hidden from the Tracker but still show on the map."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, zeigt der Questie-Tracker nur Quests des Gebiets an, in dem du dich befindest. Quests anderer Gebiete werden im Tracker ausgeblendet, aber weiterhin auf der Karte angezeigt.",
        ["esES"] = "Si está seleccionado, el rastreador de Questie solo muestra las misiones de la zona en la que estás. Las misiones de otras zonas se ocultan del rastreador, pero siguen apareciendo en el mapa.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, el rastreador de Questie solo muestra las misiones de la zona en la que estás. Las misiones de otras zonas se ocultan del rastreador, pero siguen apareciendo en el mapa.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, le suivi de Questie n'affiche que les quêtes de la zone où vous vous trouvez. Les quêtes des autres zones sont masquées dans le suivi, mais restent affichées sur la carte.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 Questie 추적기에 현재 있는 지역의 퀘스트만 표시됩니다. 다른 지역의 퀘스트는 추적기에서 숨겨지지만 지도에는 계속 표시됩니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, o rastreador de Questie mostra apenas as missões da zona em que você está. As missões de outras zonas ficam ocultas no rastreador, mas continuam aparecendo no mapa.", -- AI 🤖
        ["ruRU"] = "Когда включено, Трекер показывает только задания зоны, в которой вы находитесь. Задания других зон скрываются из Трекера, но по-прежнему отображаются на карте",
        ["zhCN"] = "启用时，Questie追踪器只显示你所在区域的任务。其他区域的任务会从追踪器中隐藏，但仍会显示在地图上。", -- AI 🤖
        ["zhTW"] = "啟用時，Questie 追蹤器只顯示你所在區域的任務。其他區域的任務會從追蹤器中隱藏，但仍會顯示在地圖上。", -- AI 🤖
    },
    ---------------------------------------------------------
    ["Auto Minimize Completed Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Abgeschlossene Quests automatisch minimieren",
        ["esES"] = "Minimizar misiones completadas",
        ["esMX"] = "Minimizar misiones completadas",
        ["frFR"] = "Réduire les quêtes terminées",
        ["koKR"] = "완료된 퀘스트 자동 최소화",
        ["ptBR"] = "Minimizar missões concluídas",
        ["ruRU"] = "Свернуть выполненные",
        ["zhCN"] = "自动最小化已完成的任务",
        ["zhTW"] = "自動最小化已完成的任務",
    },
    ["If checked, completed Quests will automatically minimize."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, werden abgeschlossene Quests automatisch minimiert.",
        ["esES"] = "Si está seleccionado, las misiones completadas se minimizarán automáticamente.",
        ["esMX"] = "Si está seleccionado, las misiones completadas se minimizarán automáticamente.",
        ["frFR"] = "Si cette option est cochée, les quêtes terminées seront automatiquement réduites.",
        ["koKR"] = "이 옵션을 선택하면 완료된 퀘스트가 자동으로 최소화됩니다.",
        ["ptBR"] = "Se marcado, as missões concluídas serão automaticamente minimizadas.",
        ["ruRU"] = "Когда включено, задания будут автоматически сворачиваться после их выполнения",
        ["zhCN"] = "启用时，已完成的任务将自动收起",
        ["zhTW"] = "啟用時，已完成的任務會自動收合起來",
    },
    ---------------------------------------------------------
    ["Hide Completed Quest Objectives"] = {
        ["enUS"] = true,
        ["deDE"] = "Abgeschlossene Quest-Ziele ausblenden",
        ["esES"] = "Ocultar objetivos completados",
        ["esMX"] = "Ocultar objetivos completados",
        ["frFR"] = "Cacher les objectifs terminés",
        ["koKR"] = "완료된 퀘스트 목표 숨기기",
        ["ptBR"] = "Ocultar objetivos concluídos",
        ["ruRU"] = "Скрыть выполн. цели заданий",
        ["zhCN"] = "隐藏已完成的任务目标",
        ["zhTW"] = "隱藏已完成的任務目標",
    },
    ["If checked, completed Quest Objectives will automatically be removed from the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden abgeschlossene Quest-Ziele automatisch aus dem Questie-Tracker entfernt.",
        ["esES"] = "Si está seleccionado, los objetivos de misiones completados se eliminarán automáticamente del rastreador.",
        ["esMX"] = "Si está seleccionado, los objetivos de misiones completados se eliminarán automáticamente del rastreador.",
        ["frFR"] = "Si cette option est cochée, les objectifs des quêtes terminées seront automatiquement supprimés du suivi.",
        ["koKR"] = "이 옵션을 선택하면 완료된 퀘스트 목표가 자동으로 Questie 추적기에서 제거됩니다.",
        ["ptBR"] = "Se marcado, os objetivos de missões concluídos serão automaticamente removidos do rastreador.",
        ["ruRU"] = "Когда включено, выполненные цели заданий будут автоматически изъяты из Трекера",
        ["zhCN"] = "启用时，已完成的任务目标将自动从Questie追踪器中移除",
        ["zhTW"] = "啟用時，已完成的任務目標將自動從 Questie 追蹤器中移除",
    },
    ---------------------------------------------------------
    ["Hide Blizzard Completion Text"] = {
        ["enUS"] = true,
        ["deDE"] = "Blizzards Quest-Abgeschlossen-Text ausblenden",
        ["esES"] = "Ocultar texto de completación",
        ["esMX"] = "Ocultar texto de completación",
        ["frFR"] = "Cacher le texte de terminaison",
        ["koKR"] = "블리자드 완료 텍스트 숨기기",
        ["ptBR"] = "Ocultar texto de conclusão",
        ["ruRU"] = "Скрыть текст Blizzard",
        ["zhCN"] = "隐藏暴雪完成文本",
        ["zhTW"] = "隱藏內建的完成訊息",
    },
    ["If checked, Blizzard Completion Text will be hidden for completed Quests and instead show the old Questie tags: \"Quest Complete!\" or \"Quest Failed!\""] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird der Blizzard Quest-Abgeschlossen-Text für abgeschlossene Quests ausgeblendet und stattdessen die alten Questie-Tags angezeigt: 'Quest abgeschlossen!' oder 'Quest fehlgeschlagen!'",
        ["esES"] = "Si está seleccionado, el texto de completación de Blizzard se ocultará para las misiones completadas y en su lugar mostrará las etiquetas de Questie antiguas: \"¡Misión completada!\" o \"¡Misión fracasada!\"",
        ["esMX"] = "Si está seleccionado, el texto de completación de Blizzard se ocultará para las misiones completadas y en su lugar mostrará las etiquetas de Questie antiguas: \"¡Misión completada!\" o \"¡Misión fracasada!\"",
        ["frFR"] = "Si cette option est cochée, le texte de terminaison de Blizzard sera caché pour les quêtes terminées et à la place, les anciennes balises Questie seront affichées : « Quête terminée ! » ou « Quête échec ! »",
        ["koKR"] = "이 옵션을 선택하면 완료된 퀘스트에 대한 블리자드 완료 텍스트가 숨겨지고 이전 Questie 태그인 \"퀘스트 완료!\" 또는 \"퀘스트 실패!\"가 표시됩니다.",
        ["ptBR"] = "Se marcado, o texto de conclusão de Blizzard será ocultado para as missões concluídas e, em vez disso, mostrará as antigas etiquetas de Questie: \"Missão concluída!\" ou \"Missão fracassada!\"",
        ["ruRU"] = "Когда включено, текст Blizzard об окончании задания будет скрыт, а вместо него будет отображен текст Questie: \"Задание выполнено!\" или \"Задание провалено!\"",
        ["zhCN"] = "启用时，完成任务时不会显示游戏内建的完成信息，而会显示传统的信息：\"任务完成！\"和\"任务失败！\"",
        ["zhTW"] = "啟用時，完成任務時不會顯示遊戲內建的完成訊息，而會顯示傳統的訊息：\"任務完成！\"和\"任務失敗！\"",
    },
    ---------------------------------------------------------
    -- Wrath of the Lich King only
    ["Hide Completed Achieve Objectives"] = {
        ["enUS"] = true,
        ["deDE"] = "Abgeschlossene Erfolgsziele ausblenden",
        ["esES"] = "Ocultar objetivos de logros completados",
        ["esMX"] = "Ocultar objetivos de logros completados",
        ["frFR"] = "Cacher les objectifs des hauts faits terminées",
        ["koKR"] = "완료된 업적 목표 숨기기",
        ["ptBR"] = "Ocultar objetivos de conquistas concluídos",
        ["ruRU"] = "Скрыть выполн. цели достижений",
        ["zhCN"] = "隐藏已完成的成就目标",
        ["zhTW"] = "隱藏已完成的成就目標",
    },
    ["If checked, completed Achievement Objectives will automatically be removed from the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden abgeschlossene Erfolgsziele automatisch aus dem Questie-Tracker entfernt.",
        ["esES"] = "Si está seleccionado, los objetivos de logro completados serán eliminados automáticamente del rastreador.",
        ["esMX"] = "Si está seleccionado, los objetivos de logro completados serán eliminados automáticamente del rastreador.",
        ["frFR"] = "Si cette option est cochée, les objectifs des hauts faits terminées seront automatiquement supprimés du suivi.",
        ["koKR"] = "이 옵션을 선택하면 완료된 업적 목표가 자동으로 Questie 추적기에서 제거됩니다.",
        ["ptBR"] = "Se marcado, os objetivos de conquistas concluídos serão automaticamente removidos do rastreador.",
        ["ruRU"] = "Когда включено, выполненные цели достижений будут автоматически изъяты из Трекера",
        ["zhCN"] = "启用时，已完成的成就目标将自动从Questie追踪器中移除",
        ["zhTW"] = "啟用時，已完成的成就目標將自動從Questie追蹤器中移除",
    },
    ---------------------------------------------------------
    ["Enable Tracker Header"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Kopfzeile aktivieren",
        ["esES"] = "Activar encabezado del rastreador",
        ["esMX"] = "Activar encabezado del rastreador",
        ["frFR"] = "Activer l'en-tête du suivi",
        ["koKR"] = "추적기 헤더 활성화",
        ["ptBR"] = "Ativar cabeçalho do rastreador",
        ["ruRU"] = "Вкл/выкл",
        ["zhCN"] = "启用追踪器标题",
        ["zhTW"] = "啟用任務清單標題列",
    },
    ["If checked, the Tracker Header with the number of active quests and the Questie Icon will be permanently visible.\n\nWhen this is disabled the Questie Icon will fade in while your mouse is over the Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist sind die Tracker-Kopfzeile und das Questie Icon permanent sichtbar.\n\nWenn dies deaktiviert ist blendet sich das Questie Icon ein sobald die Maus über dem Tracker ist.",
        ["esES"] = "Si está seleccionado, el encabezado del rastreador con el número de misiones activas y el icono de Questie estarán permanentemente visibles.\n\nSi está desactivado, el icono de Questie desaparecerá mientras el ratón esté sobre el rastreador.",
        ["esMX"] = "Si está seleccionado, el encabezado del rastreador con el número de misiones activas y el icono de Questie estarán permanentemente visibles.\n\nSi está desactivado, el icono de Questie desaparecerá mientras el ratón esté sobre el rastreador.",
        ["frFR"] = "Si cette option est cochée, l'en-tête du suivi avec le nombre de quêtes actives et l'icône de Questie restera visible en permanence.\n\nSi cette option est désactivée, l'icône de Questie s'estompera lorsque votre souris survolera le suivi.",
        ["koKR"] = "이 옵션을 선택하면 활성화된 퀘스트 수와 Questie 아이콘이 추적기 헤더에 지속적으로 표시됩니다\n\n이 옵션을 선택 해제하면 마우스가 추적기 위에 있을 때만 Questie 아이콘이 나타납니다",
        ["ptBR"] = "Se marcado, o cabeçalho do rastreador com o número de missões ativas e o ícone de Questie ficará permanentemente visível.\n\nSe desativado, o ícone de Questie desaparecerá enquanto o cursor do mouse estiver sobre o rastreador.",
        ["ruRU"] = "Когда включено, заголовок Трекера с числом активных заданий и значком Questie будет всегда виден.\n\nКогда выключено, значок Questie будет появляться при наведении мышью на Трекер",
        ["zhCN"] = "启用时，带有当前活跃任务数量的追踪器标题以及Questie图标将始终可见\n\n停用时，当鼠标悬停在追踪器上时，Questie图标才会淡化显示",
        ["zhTW"] = "啟用時，會一直顯示任務數量和Questie圖示\n\n停用時，滑鼠指向清單時才會顯示Questie圖示",
    },
    ---------------------------------------------------------
    ["Show Tracker Header At The Bottom"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Kopfzeile unten anzeigen",
        ["esES"] = "Mostrar en la parte inferior",
        ["esMX"] = "Mostrar en la parte inferior",
        ["frFR"] = "Afficher l'en-tête du suivi en bas",
        ["koKR"] = "추적기 헤더 하단 표시",
        ["ptBR"] = "Mostrar na parte inferior",
        ["ruRU"] = "Заголовок Трекера внизу",
        ["zhCN"] = "在底部显示追踪器标题",
        ["zhTW"] = "標題列在下方",
    },
    ["If checked, the Tracker Header and/or the Questie Icon will be moved to the bottom of the Questie Tracker and the sizer to the top."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist wird die Tracker-Kopfzeile und/oder das Questie-Icon an den unteren und der Sizer an den oberen Rand des Questie-Tracker verschoben",
        ["esES"] = "Si está seleccionado, el encabezado del rastreador y/o el icono de Questie se moverán a la parte inferior del rastreador y el medidor a la parte superior.",
        ["esMX"] = "Si está seleccionado, el encabezado del rastreador y/o el icono de Questie se moverán a la parte inferior del rastreador y el medidor a la parte superior.",
        ["frFR"] = "Si cette option est cochée, l'en-tête du suivi et/ou l'icône de Questie seront déplacés en bas du suivi et le calibreur en haut.",
        ["koKR"] = "이 옵션을 선택하면 추적기 헤더와 Questie 아이콘이 Questie 추적기 하단으로 이동하고 크기 조정기가 상단으로 이동합니다.",
        ["ptBR"] = "Se marcado, o cabeçalho do rastreador e/ou o ícone de Questie serão movidos para a parte inferior do rastreador e o medidor para o topo.",
        ["ruRU"] = "Когда включено, заголовок Трекера и/или значок Questie будут перемещены в низ Трекера, а сайзер будет перемещен наверх",
        ["zhCN"] = "启用时，任务清单标题列和/或Questie图标会移动到清单的最下方，缩放大小的拖曳点会在最上方",
        ["zhTW"] = "啟用時，任務清單標題列和Questie圖示會移動到清單的最下方，縮放大小的拖曳點會在最上方",
    },
    ---------------------------------------------------------
    ["Sticky Durability Frame"] = {
        ["enUS"] = true,
        ["deDE"] = "Starre Haltbarkeitsanzeige",
        ["esES"] = "Marco de durabilidad fijo",
        ["esMX"] = "Marco de durabilidad fijo",
        ["frFR"] = "Cadre de durabilité fixe",
        ["koKR"] = "달라붙는 프레임",
        ["ptBR"] = "Quadro de durabilidade aderente",
        ["ruRU"] = "Индикатор прочности",
        ["zhCN"] = "固定耐久度框架",
        ["zhTW"] = "耐久度貼齊清單",
    },
    ["If checked, the durability frame will be placed on the left or right side of the Questie Tracker depending on where the Tracker is placed on your screen."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird die Haltbarkeitsanzeige auf der linken oder rechten Seite des Trackers platziert, je nachdem, wo sich der Tracker auf dem Bildschirm befindet.",
        ["esES"] = "Si está seleccionado, el marco de durabilidad se colocará en el lado izquierdo o derecho del rastreador, dependiendo de dónde esté ubicado el rastreador en su pantalla.",
        ["esMX"] = "Si está seleccionado, el marco de durabilidad se colocará en el lado izquierdo o derecho del rastreador, dependiendo de dónde esté ubicado el rastreador en su pantalla.",
        ["frFR"] = "Si cette option est cochée, le cadre de durabilité sera placé à gauche ou à droite du suivi en fonction de l’emplacement de celui-ci sur votre écran.",
        ["koKR"] = "이 옵션을 선택하면 화면에서 트래커의 위치에 따라 내구성 프레임이 트래커의 왼쪽 또는 오른쪽에 배치됩니다.",
        ["ptBR"] = "Se marcado, o quadro de durabilidade será colocado no lado esquerdo ou direito do Rastreador, dependendo de onde o Rastreador estiver colocado na tela.",
        ["ruRU"] = "Когда включено, индикатор прочности снаряжения будет расположен с левой или правой стороны Трекера (в зависимости от положения Трекера на экране)",
        ["zhCN"] = "启用时，耐久度框架会根据追踪器在屏幕上的位置，显示在Questie追踪器的左侧或右侧",
        ["zhTW"] = "啟用時，裝備耐久度框架會放在任務清單的左側或右側，依據任務清單在畫面上的位置而定",
    },
    ---------------------------------------------------------
    ["Minimize In Combat"] = {
        ["enUS"] = true,
        ["deDE"] = "Im Kampf minimieren",
        ["esES"] = "Minimizar en combate",
        ["esMX"] = "Minimizar en combate",
        ["frFR"] = "Réduire en combat",
        ["koKR"] = "전투 최소화",
        ["ptBR"] = "Minimizar em combate",
        ["ruRU"] = "Свернуть в бою",
        ["zhCN"] = "在战斗中最小化",
        ["zhTW"] = "戰鬥中最小化",
    },
    ["If checked, the Questie Tracker will automatically be minimized while entering combat."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, wird der Tracker beim Eintritt in den Kampf automatisch minimiert.",
        ["esES"] = "Si está seleccionado, el rastreador se minimizará automáticamente al entrar en combate.",
        ["esMX"] = "Si está seleccionado, el rastreador se minimizará automáticamente al entrar en combate.",
        ["frFR"] = "Si cette option est cochée, le suivi sera automatiquement réduit lors des combats.",
        ["koKR"] = "이 옵션을 선택하면 전투에 들어가는 동안 트래커가 자동으로 최소화됩니다.",
        ["ptBR"] = "Se marcado, o Rastreador será automaticamente minimizado ao entrar em combate.",
        ["ruRU"] = "Когда включено, при входе в бой Трекер будет автоматически свернут",
        ["zhCN"] = "启用时，进入战斗时追踪器将自动最小化",
        ["zhTW"] = "啟用時，進入戰鬥後會自動將任務清單最小化",
    },
    ---------------------------------------------------------
    ["Minimize In Instances"] = {
        ["enUS"] = true,
        ["deDE"] = "In Instanzen minimieren",
        ["esES"] = "Minimizar en estancias",
        ["esMX"] = "Minimizar en estancias",
        ["frFR"] = "Réduire dans les instances",
        ["koKR"] = "인스턴스 내 최소화",
        ["ptBR"] = "Minimizar em instâncias",
        ["ruRU"] = "Свернуть в инстансах",
        ["zhCN"] = "副本中最小化",
        ["zhTW"] = "副本中最小化",
    },
    ["If checked, the Questie Tracker will automatically be minimized when entering a dungeon, raid, or battleground."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn aktiviert, wird der Tracker beim Betreten eines Dungeons, Schlachtzugs oder Schlachtfelds automatisch minimiert.",
        ["esES"] = "Si está seleccionado, el rastreador se minimizará automáticamente al entrar en una mazmorra, banda o campo de batalla.",
        ["esMX"] = "Si está seleccionado, el rastreador se minimizará automáticamente al entrar en un calabozo, banda o campo de batalla.",
        ["frFR"] = "Si cette option est cochée, le suivi sera automatiquement réduit lors de l'entrée dans un donjon, un raid ou un champ de bataille.",
        ["koKR"] = "이 옵션을 선택하면 던전, 공격대 또는 전장에 들어갈 때 Questie 추적기가 자동으로 최소화됩니다.",
        ["ptBR"] = "Se marcado, o rastreador será minimizado automaticamente ao entrar em uma masmorra, raide ou campo de batalha.",
        ["ruRU"] = "Когда включено, Трекер будет автоматически свернут при входе в подземелье, рейд или на поле боя",
        ["zhCN"] = "启用时，进入地下城、团队副本或战场时，追踪器将自动最小化",
        ["zhTW"] = "啟用時，進入地下城、團隊副本或戰場時，任務清單將自動最小化",
    },
    ---------------------------------------------------------
    ["Hide In Combat"] = {
        ["enUS"] = true,
        ["deDE"] = "Im Kampf ausblenden",
        ["esES"] = "Ocultar en combate",
        ["esMX"] = "Ocultar en combate",
        ["frFR"] = "Cacher en combat",
        ["koKR"] = "전투 중 숨기기",
        ["ptBR"] = "Ocultar em combate",
        ["ruRU"] = "Скрывать в бою",
        ["zhCN"] = "在战斗中隐藏",
        ["zhTW"] = "戰鬥中隱藏",
    },
    ["If checked, the Questie Tracker will automatically be hidden when entering combat."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, wird der Tracker beim Eintritt in den Kampf automatisch ausgeblendet.",
        ["esES"] = "Si está seleccionado, el rastreador se ocultará automáticamente al entrar en combate.",
        ["esMX"] = "Si está seleccionado, el rastreador se ocultará automáticamente al entrar en combate.",
        ["frFR"] = "Si cette option est cochée, le suivi sera automatiquement caché lors des combats.",
        ["koKR"] = "이 옵션을 선택하면 전투에 들어갈 때 트래커가 자동으로 숨겨집니다.",
        ["ptBR"] = "Se marcado, o Rastreador será automaticamente ocultado ao entrar em combate.",
        ["ruRU"] = "Когда включено, при входе в бой Трекер будет автоматически скрыт",
        ["zhCN"] = "启用时，进入战斗时追踪器将自动隐藏",
        ["zhTW"] = "啟用時，進入戰鬥後會自動將任務清單隱藏",
    },
    ---------------------------------------------------------
    ["Hide In Instances"] = {
        ["enUS"] = true,
        ["deDE"] = "In Instanzen ausblenden",
        ["esES"] = "Ocultar en estancias",
        ["esMX"] = "Ocultar en estancias",
        ["frFR"] = "Cacher dans les instances",
        ["koKR"] = "인스턴스에서 숨기기",
        ["ptBR"] = "Ocultar em instâncias",
        ["ruRU"] = "Скрывать в инстансах",
        ["zhCN"] = "在副本中隐藏",
        ["zhTW"] = "在副本中隱藏",
    },
    ["If checked, the Questie Tracker will automatically be hidden when entering a dungeon, raid, or battleground."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn aktiviert, wird der Tracker beim Betreten eines Dungeons, Schlachtzugs oder Schlachtfelds automatisch ausgeblendet.",
        ["esES"] = "Si está seleccionado, el rastreador se ocultará automáticamente al entrar en una mazmorra, banda o campo de batalla.",
        ["esMX"] = "Si está seleccionado, el rastreador se ocultará automáticamente al entrar en un calabozo, banda o campo de batalla.",
        ["frFR"] = "Si cette option est cochée, le suivi sera automatiquement caché lors de l'entrée dans un donjon, un raid ou un champ de bataille.",
        ["koKR"] = "이 옵션을 선택하면 던전, 공격대 또는 전장에 들어갈 때 Questie 추적기가 자동으로 숨겨집니다.",
        ["ptBR"] = "Se marcado, o rastreador será automaticamente ocultado ao entrar em uma masmorra, raide ou campo de batalha.",
        ["ruRU"] = "Когда включено, Трекер будет автоматически скрыт при входе в подземелье, рейд или на поле боя",
        ["zhCN"] = "启用时，进入地下城、团队副本或战场时，追踪器将自动隐藏",
        ["zhTW"] = "啟用時，進入地下城、團隊副本或戰場時，任務清單將自動隱藏",
    },
    ---------------------------------------------------------
    ["Hide In Pet Battles"] = {
        ["enUS"] = true,
        ["deDE"] = "Im Haustierkampf ausblenden",
        ["esES"] = "Ocultar en duelos de mascotas",
        ["esMX"] = "Ocultar en duelos de mascotas",
        ["frFR"] = "Cacher pendant les combats de mascottes",
        ["koKR"] = "펫 배틀 시 숨기기",
        ["ptBR"] = "Ocultar em batalhas de mascotes",
        ["ruRU"] = "Скрывать в битвах питомцев",
        ["zhCN"] = "在宠物对战中隐藏",
        ["zhTW"] = "在寵物對戰中隱藏",
    },
    ["If checked, the Questie Tracker will automatically be hidden when entering a pet battle."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn aktiviert, wird der Tracker beim Betreten eines Haustierkampfs automatisch ausgeblendet.",
        ["esES"] = "Si está seleccionado, el rastreador se ocultará automáticamente al entrar en un duelo de mascotas.",
        ["esMX"] = "Si está seleccionado, el rastreador se ocultará automáticamente al entrar en un duelo de mascotas.",
        ["frFR"] = "Si cette option est cochée, le suivi sera automatiquement caché lors d’un combat de mascottes.",
        ["koKR"] = "이 옵션을 선택하면 펫 배틀을 시작할 때 Questie 추적기가 자동으로 숨겨집니다.",
        ["ptBR"] = "Se marcado, o rastreador será automaticamente ocultado ao entrar em uma batalha de mascotes.",
        ["ruRU"] = "Когда включено, Трекер будет автоматически скрыт при входе в битву питомцев",
        ["zhCN"] = "启用时，进入宠物对战时，追踪器会自动隐藏",
        ["zhTW"] = "啟用時，進入寵物對戰時，任務清單會自動隱藏",
    },
    ---------------------------------------------------------
    ["Fade Min/Max Buttons"] = {
        ["enUS"] = true,
        ["deDE"] = "Min/Max ausblenden",
        ["esES"] = "Desvanecer botones min/máx",
        ["esMX"] = "Desvanecer botones min/máx",
        ["frFR"] = "Fondu des boutons min/max",
        ["koKR"] = "페이드 최소 / 최대 BTN",
        ["ptBR"] = "Desvanecer botões min/max",
        ["ruRU"] = "Скрыть \"+\" и \"–\"",
        ["zhCN"] = "淡化最大化/最小化按钮",
        ["zhTW"] = "淡出最大化/最小化按鈕",
    },
    ["If checked, the Minimize and Maximize Buttons will fade and become transparent when not in use."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden die Buttons zum Minimieren und Maximieren von Quests ausgeblendet und transparent, wenn sie nicht verwendet werden.",
        ["esES"] = "Si está seleccionado, los botones minimizar y maximizar se desvanecerán y se volverán transparentes cuando no estén en uso.",
        ["esMX"] = "Si está seleccionado, los botones minimizar y maximizar se desvanecerán y se volverán transparentes cuando no estén en uso.",
        ["frFR"] = "Si cette option est cochée, les boutons min. et max. s’estompent et deviennent transparents lorsqu’ils ne sont pas utilisés.",
        ["koKR"] = "이 옵션을 선택하면 사용하지 않을 때 최소화 및 최대화 버튼이 사라지고 투명 해집니다.",
        ["ptBR"] = "Se marcado, os botões minimizar e maximizar desaparecerão e se tornarão transparentes quando não estiverem em uso.",
        ["ruRU"] = "Когда включено, кнопки сворачивания и разворачивания заданий исчезают и становятся прозрачными при неиспользовании",
        ["zhCN"] = "启用时，自动淡化按钮",
        ["zhTW"] = "啟用時，滑鼠沒有指向最大化和最小化按鈕時會變成透明",
    },
    ---------------------------------------------------------
    ["Fade Quest Item Buttons"] = {
        ["enUS"] = true,
        ["deDE"] = "Questgegenstände ausblenden",
        ["esES"] = "Desvanecer botones de objetos de misiones",
        ["esMX"] = "Desvanecer botones de objetos de misiones",
        ["frFR"] = "Fondu des objets de quête",
        ["koKR"] = "페이드 퀘스트 아이템 버튼",
        ["ptBR"] = "Desvanecer botões do item de missão",
        ["ruRU"] = "Скрыть предметы заданий",
        ["zhCN"] = "淡化任务物品按钮",
        ["zhTW"] = "淡出任務物品按鈕",
    },
    ["If checked, the Quest Item Buttons will fade and become transparent when not in use."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden die Buttons für die Quest-Gegenstände ausgeblendet und transparent, wenn sie nicht verwendet werden.",
        ["esES"] = "Si está seleccionado, los botones de objetos de misión se desvanecerán y se volverán transparentes cuando no estén en uso.",
        ["esMX"] = "Si está seleccionado, los botones de objetos de misión se desvanecerán y se volverán transparentes cuando no estén en uso.",
        ["frFR"] = "Si cette option est cochée, les boutons des objets de quête s’estompent et deviennent transparents lorsqu’ils ne sont pas utilisés.",
        ["koKR"] = "이 옵션을 선택하면 퀘스트 아이템 버튼이 사라지고 사용하지 않을 때 투명해집니다.",
        ["ptBR"] = "Se marcado, os botões de itens de missão desaparecerão e se tornarão transparentes quando não estiverem em uso.",
        ["ruRU"] = "Когда включено, кнопки предметов заданий исчезают и становятся прозрачными при неиспользовании",
        ["zhCN"] = "启用时，任务物品按钮在未使用时会淡化并变得透明",
        ["zhTW"] = "啟用時，任務物品按鈕在未使用時會淡化並變得透明",
    },
    ["Show Quest Focus Buttons"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest-Fokus-Buttons anzeigen",
        ["esES"] = "Mostrar botones de enfoque de misión", -- AI 🤖
        ["esMX"] = "Mostrar botones de enfoque de misión", -- AI 🤖
        ["frFR"] = "Afficher les boutons de focalisation de quête", -- AI 🤖
        ["koKR"] = "퀘스트 집중 버튼 표시", -- AI 🤖
        ["ptBR"] = "Mostrar botões de foco da missão", -- AI 🤖
        ["ruRU"] = "Показывать кнопки фокуса задания", -- AI 🤖
        ["zhCN"] = "显示任务聚焦按钮", -- AI 🤖
        ["zhTW"] = "顯示任務聚焦按鈕", -- AI 🤖
    },
    ["If checked, a round button in front of each Quest lets you focus or unfocus the Quest on the map."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, kannst du mit einem runden Button vor jeder Quest die Quest auf der Karte fokussieren oder den Fokus aufheben.",
        ["esES"] = "Si está seleccionado, un botón redondo delante de cada misión te permite enfocar o dejar de enfocar la misión en el mapa.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, un botón redondo delante de cada misión te permite enfocar o dejar de enfocar la misión en el mapa.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, un bouton rond devant chaque quête permet de focaliser ou de défocaliser la quête sur la carte.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 각 퀘스트 앞의 둥근 버튼으로 지도에서 퀘스트를 집중하거나 집중을 해제할 수 있습니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, um botão redondo na frente de cada missão permite focar ou desfocar a missão no mapa.", -- AI 🤖
        ["ruRU"] = "Когда включено, круглая кнопка перед названием каждого задания позволяет сфокусировать задание на карте или снять фокус",
        ["zhCN"] = "启用时，每个任务前的圆形按钮可让你在地图上聚焦或取消聚焦该任务。", -- AI 🤖
        ["zhTW"] = "啟用時，每個任務前的圓形按鈕可讓你在地圖上聚焦或取消聚焦該任務。", -- AI 🤖
    },
    ["Show Play Buttons"] = {
        ["enUS"] = true,
        ["deDE"] = "Abspiel-Buttons anzeigen", -- AI 🤖
        ["esES"] = "Mostrar botones de reproducción", -- AI 🤖
        ["esMX"] = "Mostrar botones de reproducción", -- AI 🤖
        ["frFR"] = "Afficher les boutons de lecture", -- AI 🤖
        ["koKR"] = "재생 버튼 표시", -- AI 🤖
        ["ptBR"] = "Mostrar botões de reprodução", -- AI 🤖
        ["ruRU"] = "Кнопки воспроизведения",
        ["zhCN"] = "显示播放按钮", -- AI 🤖
        ["zhTW"] = "顯示播放按鈕", -- AI 🤖
    },
    ["If checked, a button in front of each Quest plays its voice-over from VoiceOver or Spoken."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, spielt ein Button vor jeder Quest ihre Vertonung von VoiceOver oder Spoken ab.", -- AI 🤖
        ["esES"] = "Si está seleccionado, un botón delante de cada misión reproduce su locución de VoiceOver o Spoken.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, un botón delante de cada misión reproduce su locución de VoiceOver o Spoken.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, un bouton devant chaque quête lit son doublage vocal de VoiceOver ou Spoken.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 각 퀘스트 앞의 버튼으로 VoiceOver 또는 Spoken의 음성 더빙을 재생합니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, um botão na frente de cada missão reproduz sua narração do VoiceOver ou Spoken.", -- AI 🤖
        ["ruRU"] = "Когда включено, кнопка перед названием каждого задания воспроизводит его озвучку из VoiceOver или Spoken",
        ["zhCN"] = "启用时，每个任务前的按钮会播放来自 VoiceOver 或 Spoken 的任务配音。", -- AI 🤖
        ["zhTW"] = "啟用時，每個任務前的按鈕會播放來自 VoiceOver 或 Spoken 的任務配音。", -- AI 🤖
    },
    ["Follow Blizzard Super Tracking"] = {
        ["enUS"] = true,
        ["deDE"] = "Blizzard-Superverfolgung folgen", -- AI 🤖
        ["esES"] = "Seguir el superseguimiento de Blizzard", -- AI 🤖
        ["esMX"] = "Seguir el superseguimiento de Blizzard", -- AI 🤖
        ["frFR"] = "Suivre le super-suivi de Blizzard", -- AI 🤖
        ["koKR"] = "블리자드 슈퍼 추적 따르기", -- AI 🤖
        ["ptBR"] = "Seguir o super rastreamento da Blizzard", -- AI 🤖
        ["ruRU"] = "Следовать суперотслеживанию Blizzard", -- AI 🤖
        ["zhCN"] = "跟随暴雪超级追踪", -- AI 🤖
        ["zhTW"] = "跟隨暴雪超級追蹤", -- AI 🤖
    },
    ["If checked, the Quest Focus follows the quest that is super tracked by Blizzard, e.g. when accepting a quest or clicking it on the map."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, folgt der Quest-Fokus der von Blizzard superverfolgten Quest, z. B. beim Annehmen einer Quest oder beim Anklicken auf der Karte.", -- AI 🤖
        ["esES"] = "Si está seleccionado, el foco de misión sigue a la misión con superseguimiento de Blizzard, p. ej. al aceptar una misión o hacer clic en ella en el mapa.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, el foco de misión sigue a la misión con superseguimiento de Blizzard, p. ej. al aceptar una misión o hacer clic en ella en el mapa.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, le focus de quête suit la quête en super-suivi de Blizzard, par ex. lors de l'acceptation d'une quête ou d'un clic sur la carte.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 퀘스트를 수락하거나 지도에서 클릭할 때 블리자드가 슈퍼 추적하는 퀘스트를 퀘스트 포커스가 따라갑니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, o foco de missão segue a missão com super rastreamento da Blizzard, por ex. ao aceitar uma missão ou clicar nela no mapa.", -- AI 🤖
        ["ruRU"] = "Когда включено, фокус задания следует за заданием, которое суперотслеживает Blizzard, например, при принятии задания или щелчке по нему на карте",
        ["zhCN"] = "启用时，任务聚焦会跟随暴雪超级追踪的任务，例如接受任务或在地图上点击任务时。", -- AI 🤖
        ["zhTW"] = "啟用時，任務聚焦會跟隨暴雪超級追蹤的任務，例如接受任務或在地圖上點擊任務時。", -- AI 🤖
    },
    ["Fade Quest Focus Buttons"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest-Fokus-Buttons ausblenden",
        ["esES"] = "Desvanecer botones de enfoque de misión", -- AI 🤖
        ["esMX"] = "Desvanecer botones de enfoque de misión", -- AI 🤖
        ["frFR"] = "Fondu des boutons de focalisation de quête", -- AI 🤖
        ["koKR"] = "퀘스트 집중 버튼 페이드", -- AI 🤖
        ["ptBR"] = "Desvanecer botões de foco da missão", -- AI 🤖
        ["ruRU"] = "Скрывать кнопки фокуса задания", -- AI 🤖
        ["zhCN"] = "淡化任务聚焦按钮", -- AI 🤖
        ["zhTW"] = "淡出任務聚焦按鈕", -- AI 🤖
    },
    ["If checked, the Quest Focus Buttons will fade and become transparent when not in use."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden die Quest-Fokus-Buttons ausgeblendet und transparent, wenn sie nicht verwendet werden.",
        ["esES"] = "Si está seleccionado, los botones de enfoque de misión se desvanecerán y se volverán transparentes cuando no estén en uso.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, los botones de enfoque de misión se desvanecerán y se volverán transparentes cuando no estén en uso.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, les boutons de focalisation de quête s’estompent et deviennent transparents lorsqu’ils ne sont pas utilisés.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 퀘스트 집중 버튼이 사용하지 않을 때 사라지고 투명해집니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, os botões de foco da missão desaparecerão e se tornarão transparentes quando não estiverem em uso.", -- AI 🤖
        ["ruRU"] = "Когда включено, кнопки фокуса задания исчезают и становятся прозрачными при неиспользовании", -- AI 🤖
        ["zhCN"] = "启用时，任务聚焦按钮在未使用时会淡化并变得透明", -- AI 🤖
        ["zhTW"] = "啟用時，任務聚焦按鈕在未使用時會淡化並變得透明", -- AI 🤖
    },
    ---------------------------------------------------------
    ["Enable Background"] = {
        ["enUS"] = true,
        ["deDE"] = "Hintergrund anzeigen",
        ["esES"] = "Activar fondo",
        ["esMX"] = "Activar fondo",
        ["frFR"] = "Activer l'arrière-plan",
        ["koKR"] = "배경 사용",
        ["ptBR"] = "Ativar plano de fundo",
        ["ruRU"] = "Фон Трекера",
        ["zhCN"] = "启用背景",
        ["zhTW"] = "顯示背景",
    },
    ["If checked, the Questie Tracker Background becomes visible."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird der Questie-Tracker-Hintergrund angezeigt.",
        ["esES"] = "Si está seleccionado, el fondo del rastreador se vuelve visible.",
        ["esMX"] = "Si está seleccionado, el fondo del rastreador se vuelve visible.",
        ["frFR"] = "Si cette option est cochée, l’arrière-plan du suivi devient visible.",
        ["koKR"] = "이 옵션을 선택하면 Questie 추적기 배경이 나타납니다.",
        ["ptBR"] = "Se marcado, o fundo do rastreador de missões fica visível.",
        ["ruRU"] = "Показать/скрыть фон Трекера",
        ["zhCN"] = "启用时，将显示追踪器背景",
        ["zhTW"] = "啟用時，任務清單會顯示背景顏色",
    },
    ---------------------------------------------------------
    ["Enable Border"] = {
        ["enUS"] = true,
        ["deDE"] = "Rahmen anzeigen",
        ["esES"] = "Activar borde",
        ["esMX"] = "Activar borde",
        ["frFR"] = "Activer la bordure",
        ["koKR"] = "테두리 활성화",
        ["ptBR"] = "Ativar borda",
        ["ruRU"] = "Граница фона",
        ["zhCN"] = "启用边框",
        ["zhTW"] = "顯示邊框",
    },
    ["If checked, the Questie Tracker Border becomes visible."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, wird der Rand des Questie-Trackers sichtbar.",
        ["esES"] = "Si está seleccionado, el borde del rastreador se vuelve visible.",
        ["esMX"] = "Si está seleccionado, el borde del rastreador se vuelve visible.",
        ["frFR"] = "Si cette option est cochée, la bordure du suivi devient visible.",
        ["koKR"] = "이 옵션을 선택하면 Questie 트래커 테두리가 나타납니다.",
        ["ptBR"] = "Se marcado, a borda do rastreador de missões fica visível.",
        ["ruRU"] = "Показать/скрыть границу фона Трекера",
        ["zhCN"] = "启用时，Questie追踪器的边框将变得可见",
        ["zhTW"] = "啟用時，任務清單會顯示邊框",
    },
    ---------------------------------------------------------
    ["Fade Background"] = {
        ["enUS"] = true,
        ["deDE"] = "Hintergrund verblassen",
        ["esES"] = "Desvanecer fondo",
        ["esMX"] = "Desvanecer fondo",
        ["frFR"] = "Fondu de l'arrière-plan",
        ["koKR"] = "페이드 배경",
        ["ptBR"] = "Desvanecer fundo",
        ["ruRU"] = "Скрыть фон и границу",
        ["zhCN"] = "淡化背景",
        ["zhTW"] = "淡出背景",
    },
    ["If checked, the Questie Tracker background and border (if enabled) will fade and become transparent when not in use."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden der Hintergrund des Questie-Trackers und der Rahmen (falls aktiviert) ausgeblendet und transparent, wenn sie nicht verwendet werden.",
        ["esES"] = "Si está seleccionado, el fondo y el borde del rastreador (si está activado) se desvanecerán y se volverán transparentes cuando no estén en uso.",
        ["esMX"] = "Si está seleccionado, el fondo y el borde del rastreador (si está activado) se desvanecerán y se volverán transparentes cuando no estén en uso.",
        ["frFR"] = "Si cette option est cochée, l’arrière-plan et la bordure du suivi (si activée) s’estompent et deviennent transparents lorsqu’ils ne sont pas utilisés.",
        ["koKR"] = "이 옵션을 선택하면 Questie 트래커 배경 및 테두리 (사용 가능한 경우)가 사라지고 사용하지 않을 때 투명 해집니다.",
        ["ptBR"] = "Se marcado, o fundo e a borda do rastreador (se ativado) desaparecerão e se tornarão transparentes quando não estiverem em uso.",
        ["ruRU"] = "Когда включено, фон и граница Трекера исчезают и становятся прозрачными при неиспользовании",
        ["zhCN"] = "启用时，Questie追踪器的背景和边框（若已启用）在不使用时会淡化并变为透明。",
        ["zhTW"] = "啟用時，滑鼠沒有指向任務清單時，背景和（如果有啟用）邊框會變成透明",
    },
    ---------------------------------------------------------
    ["Fade Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker verblassen", -- AI 🤖
        ["esES"] = "Desvanecer rastreador", -- AI 🤖
        ["esMX"] = "Desvanecer rastreador", -- AI 🤖
        ["frFR"] = "Fondu du suivi", -- AI 🤖
        ["koKR"] = "트래커 페이드", -- AI 🤖
        ["ptBR"] = "Desvanecer rastreador", -- AI 🤖
        ["ruRU"] = "Скрывать Трекер", -- AI 🤖
        ["zhCN"] = "淡化追踪器", -- AI 🤖
        ["zhTW"] = "淡出任務清單", -- AI 🤖
    },
    ["If checked, the whole Questie Tracker will fade and become fully transparent when not in use."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird der gesamte Questie-Tracker ausgeblendet und vollständig transparent, wenn er nicht verwendet wird.", -- AI 🤖
        ["esES"] = "Si está seleccionado, todo el rastreador de Questie se desvanecerá y se volverá totalmente transparente cuando no esté en uso.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, todo el rastreador de Questie se desvanecerá y se volverá totalmente transparente cuando no esté en uso.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, tout le suivi de Questie s'estompe et devient totalement transparent lorsqu'il n'est pas utilisé.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 사용하지 않을 때 Questie 트래커 전체가 사라지고 완전히 투명해집니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, todo o rastreador do Questie desaparecerá e ficará totalmente transparente quando não estiver em uso.", -- AI 🤖
        ["ruRU"] = "Когда включено, весь Трекер исчезает и становится полностью прозрачным при неиспользовании",
        ["zhCN"] = "启用时，整个Questie追踪器在不使用时会淡化并变为完全透明。", -- AI 🤖
        ["zhTW"] = "啟用時，不使用時整個Questie任務清單會淡出並變為完全透明。", -- AI 🤖
    },
    ---------------------------------------------------------
    ["Disable Quest Hover Fade"] = {
        ["enUS"] = true,
        ["deDE"] = "Verblassen bei Quest-Hover deaktivieren",
        ["esES"] = "Desactivar desvanecimiento al pasar el cursor",
        ["esMX"] = "Desactivar desvanecimiento al pasar el cursor",
        ["frFR"] = "Désactiver l’estompage au survol",
        ["koKR"] = "퀘스트 호버 페이드 비활성화",
        ["ptBR"] = "Desativar desvanecimento ao passar o cursor",
        ["ruRU"] = "Отключить затухание по курсору",
        ["zhCN"] = "禁用任务悬停淡出",
        ["zhTW"] = "停用任務滑鼠懸停淡出",
    },
    ["If checked, the other quests in the tracker will stay fully opaque while hovering a quest."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird der Hover-Effekt von anderen Quests deaktiviert und sie verblassen nicht.",
        ["esES"] = "Si está seleccionado, las demás misiones del rastreador permanecerán totalmente opacas al pasar el cursor sobre una misión.",
        ["esMX"] = "Si está seleccionado, las demás misiones del rastreador permanecerán totalmente opacas al pasar el cursor sobre una misión.",
        ["frFR"] = "Si cette option est cochée, les autres quêtes du suivi resteront entièrement opaques lors du survol d’une quête.",
        ["koKR"] = "이 옵션을 선택하면 퀘스트에 마우스를 올려도 추적기 내의 다른 퀘스트가 완전히 불투명하게 유지됩니다.",
        ["ptBR"] = "Se marcado, as outras missões do rastreador permanecerão totalmente opacas ao passar o cursor sobre uma missão.",
        ["ruRU"] = "Когда включено, другие задания в Трекере останутся полностью непрозрачными при наведении курсора на задание",
        ["zhCN"] = "启用时，将鼠标悬停在某个任务上时，追踪器中的其他任务将保持完全不透明",
        ["zhTW"] = "啟用時，將滑鼠懸停在某個任務上時，追蹤器中的其他任務將保持完全不透明",
    },
    ---------------------------------------------------------
    ["Hide Tracker Sizer"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Sizer ausblenden",
        ["esES"] = "Ocultar medidor del rastreador",
        ["esMX"] = "Ocultar medidor del rastreador",
        ["frFR"] = "Cacher le calibreur du suivi",
        ["koKR"] = "추적기 크기 조정기 숨기기",
        ["ptBR"] = "Ocultar medidor do rastreador",
        ["ruRU"] = "Скрыть сайзер Трекера",
        ["zhCN"] = "隐藏追踪器缩放点",
        ["zhTW"] = "隱藏清單大小調整點",
    },
    ["If checked, the Questie Tracker Sizer that appears in the bottom or top right hand corner will be hidden."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird der Tracker-Sizer, der in der unteren oder oberen rechten Ecke angezeigt wird, ausgeblendet.",
        ["esES"] = "Si está seleccionado, el medidor del rastreador que aparece en la esquina inferior o superior derecha estará oculto.",
        ["esMX"] = "Si está seleccionado, el medidor del rastreador que aparece en la esquina inferior o superior derecha estará oculto.",
        ["frFR"] = "Si cette option est cochée, le calibreur du suivi qui apparaît dans le coin inférieur ou supérieur droit sera caché.",
        ["koKR"] = "이 옵션을 선택하면 오른쪽 하단 또는 상단에 나타나는 Questie 추적기 크기 조정기가 숨겨집니다.",
        ["ptBR"] = "Se marcado, o redimensionador do rastreador que aparece no canto inferior ou superior direito será ocultado.",
        ["ruRU"] = "Когда включено, скрывается сайзер (изменитель размера Трекера), который отображается в правом нижнем или в правом верхнем углу",
        ["zhCN"] = "启用时，出现在右下角或右上角的Questie追踪器缩放点将被隐藏",
        ["zhTW"] = "啟用時，任務清單下方或右上角調整點不會顯示出來",
    },
    ---------------------------------------------------------
    ["Show Header For Empty Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Kopfzeile für leeren Tracker anzeigen",
        ["esES"] = "Mostrar encabezado para el rastreador vacío",
        ["esMX"] = "Mostrar encabezado para el rastreador vacío",
        ["frFR"] = "Afficher l'en-tête pour le suivi vide",
        ["koKR"] = "빈 추적기 헤더 표시",
        ["ptBR"] = "Mostrar cabeçalho para o rastreador vazio",
        ["ruRU"] = "Отображать при пустом Трекере",
        ["zhCN"] = "追踪器为空时显示标题",
        ["zhTW"] = "空的追蹤器也要顯示標題列",
    },
    ["If checked, the Tracker Header will be visible even when no quests are being tracked versus the Tracker being hidden completely."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist wird die Tracker-Kopfzeile angezeigt, selbst wenn keine Quests verfolgt werden anstatt, dass der Tracker komplett ausgeblendet wird.",
        ["esES"] = "Si está seleccionado, el encabezado del rastreador será visible incluso cuando no se estén rastreando misiones, en lugar de que el rastreador esté completamente oculto.",
        ["esMX"] = "Si está seleccionado, el encabezado del rastreador será visible incluso cuando no se estén rastreando misiones, en lugar de que el rastreador esté completamente oculto.",
        ["frFR"] = "Si cette option est cochée, l'en-tête du suivi sera visible même lorsque aucune quête n'est suivie, contrairement à la dissimulation complète du suivi.",
        ["koKR"] = "이 옵션을 선택하면 퀘스트가 추적되지 않을 때와 추적기가 완전히 숨겨져 있을 때에도 추적기 헤더가 표시됩니다.",
        ["ptBR"] = "Se marcado, o cabeçalho do rastreador será visível mesmo quando nenhuma missão estiver sendo rastreada, ao contrário do rastreador sendo completamente oculto.",
        ["ruRU"] = "Когда включено, заголовок Трекера будет виден, даже если в Трекере нет отслеживаемых заданий",
        ["zhCN"] = "启用时，即使没有正在追踪的任务，追踪器标题也会保持可见，而不是整个追踪器完全隐藏。",
        ["zhTW"] = "啟用時，就算沒有追蹤任何任務，也會顯示任務清單的標題列，而不是完全隱藏清單",
    },
    ---------------------------------------------------------
    -- Wrath of the Lich King only
    ["List Achievements First"] = {
        ["enUS"] = true,
        ["deDE"] = "Erfolge zuerst anzeigen",
        ["esES"] = "Listar logros primero",
        ["esMX"] = "Listar logros primero",
        ["frFR"] = "Afficher d'abord les hauts faits",
        ["koKR"] = "업적 목록 먼저 표시",
        ["ptBR"] = "Listar conquistas primeiro",
        ["ruRU"] = "Достижения вверху",
        ["zhCN"] = "成就排前面",
        ["zhTW"] = "成就排在前面",
    },
    ["If checked, the Questie Tracker will list Achievements first then Quests."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, werden Erfolge im Tracker zuerst und dann Quests angezeigt.",
        ["esES"] = "Si está seleccionado, el rastreador listará primero los logros y después las misiones.",
        ["esMX"] = "Si está seleccionado, el rastreador listará primero los logros y después las misiones.",
        ["frFR"] = "Si cette option est cochée, le suivi affichera d'abord les hauts faits, puis les quêtes.",
        ["koKR"] = "이 옵션을 선택하면 Questie 추적기가 먼저 업적을 나열한 후 퀘스트를 나열합니다.",
        ["ptBR"] = "Se marcado, o rastreador listará primeiro as conquistas e depois as missões.",
        ["ruRU"] = "Когда включено, достижения в Трекере будут отображаться сверху заданий",
        ["zhCN"] = "启用时，Questie追踪器将先列出成就，然后再列出任务",
        ["zhTW"] = "啟用時，任務追蹤清單會將成就排列在任務的前面",
    },
    ---------------------------------------------------------
    -- VoiceOver Tracker Integration
    ["Sticky VoiceOver Frame"] = {
        ["enUS"] = true,
        ["deDE"] = "Sticky VoiceOver-Fenster",
        ["esES"] = "Marco VoiceOver pegajoso",
        ["esMX"] = "Marco VoiceOver pegajoso",
        ["frFR"] = "Cadre VoiceOver collant",
        ["koKR"] = "음성 안내 고정 프레임",
        ["ptBR"] = "Quadro VoiceOver fixo",
        ["ruRU"] = "Клейкое окно VoiceOver",
        ["zhCN"] = "贴齐VoiceOver框架",
        ["zhTW"] = "貼齊VoiceOver框體",
    },
    ["If checked, the VoiceOver talking head / sound queue frame will be placed on the left or right side of the Questie Tracker depending on where the Tracker is placed on your screen."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn diese Option aktiviert ist, wird das VoiceOver-Fenster auf der linken oder rechten Seite des Questie-Trackers platziert, je nachdem, wo sich der Tracker auf dem Bildschirm befindet.",
        ["esES"] = "Si está seleccionado, el marco de la cabeza parlante de VoiceOver / cola de sonido se colocará en el lado izquierdo o derecho del rastreador dependiendo de dónde esté ubicado el rastreador en la pantalla.",
        ["esMX"] = "Si está seleccionado, el marco de la cabeza parlante de VoiceOver / cola de sonido se colocará en el lado izquierdo o derecho del rastreador dependiendo de dónde esté ubicado el rastreador en la pantalla.",
        ["frFR"] = "Si cette option est cochée, le cadre de tête parlante / file d'attente sonore de VoiceOver sera placé sur le côté gauche ou droit du suivi en fonction de l'emplacement du suivi sur l'écran.",
        ["koKR"] = "이 옵션을 선택하면 화면에서 트래커가 배치된 위치에 따라 VoiceOver 토킹 헤드 / 음향 대기열 프레임이 Questie 트래커의 왼쪽 또는 오른쪽에 배치됩니다.",
        ["ptBR"] = "Se marcado, o quadro de cabeça falante / fila de som do VoiceOver será colocado no lado esquerdo ou direito do rastreador, dependendo de onde o rastreador estiver localizado na tela.",
        ["ruRU"] = "Когда включено, говорящая голова или окно очереди звука VoiceOver будет отображено слева или справа от Трекера в зависимости от того, где он расположен на вашем экране",
        ["zhCN"] = "启用时，VoiceOver框架将根据追踪器在屏幕上的位置，放置在 Questie 追踪器的左侧或右侧",
        ["zhTW"] = "啟用時，VoiceOver框架會放在任務清單的左側或右側，依據任務清單在畫面上的位置而定",
    },
    ---------------------------------------------------------
    ["Lock Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker sperren",
        ["esES"] = "Bloquear rastreador",
        ["esMX"] = "Bloquear rastreador",
        ["frFR"] = "Verrouiller le suivi",
        ["koKR"] = "추적기 잠금",
        ["ptBR"] = "Bloquear rastreador",
        ["ruRU"] = "Заблокировать Трекер",
        ["zhCN"] = "锁定追踪器",
        ["zhTW"] = "鎖定任務清單",
    },
    ["If checked, the Questie Tracker is locked and you need to hold CTRL when you want to move it."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, dann muss STRG gedrückt gehalten werden, wenn der Tracker bewegt werden soll.",
        ["esES"] = "Si está seleccionado, el rastreador estará bloqueado y debes mantener presionada la tecla CTRL cuando quieras moverlo.",
        ["esMX"] = "Si está seleccionado, el rastreador estará bloqueado y debes mantener presionada la tecla CTRL cuando quieras moverlo.",
        ["frFR"] = "Si cette option est cochée, le suivi est vérouillé, maintenez CTRL lorsque vous souhaitez le déplacer.",
        ["koKR"] = "이 옵션을 선택하면 Questie 추적기를 고정하며, 추적기의 위치를 이동하려면 CTRL 키를 눌러야 합니다.",
        ["ptBR"] = "Se marcado, o rastreador estará bloqueado e você precisará manter pressionada a tecla CTRL quando quiser movê-lo.",
        ["ruRU"] = "Когда включено, то Трекер заблокирован, и для его перемещения вам нужно зажать Ctrl",
        ["zhCN"] = "启用时，Questie追踪器被锁定，您需要按住 CTRL 键才能移动它",
        ["zhTW"] = "啟用時，會鎖定任務清單，必須按住 CTRL 鍵才能移動它",
    },
    ---------------------------------------------------------
    ["Enable Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Den Tracker anzeigen",
        ["esES"] = "Activar rastreador",
        ["esMX"] = "Activar rastreador",
        ["frFR"] = "Activer le suivi",
        ["koKR"] = "트래커 활성화",
        ["ptBR"] = "Ativar rastreador",
        ["ruRU"] = "Включить Трекер",
        ["zhCN"] = "启用追踪器",
        ["zhTW"] = "啟用任務清單",
    },
    ["Enabling the Tracker will replace the default Blizzard Quest Tracker with the Questie Tracker.\n\nNOTE: Changing this setting will reload the UI."] = {
        ["enUS"] = true,
        ["deDE"] = "Durch Aktivieren des Trackers wird der Standard-Blizzard-Quest-Tracker durch den Questie-Tracker ersetzt.\n\nHINWEIS: Das Ändern dieser Einstellung wird das Benutzerinterface neu laden.",
        ["esES"] = "Al activar el rastreador se reemplazará el rastreador de Blizzard predeterminado por el rastreador de Questie.\n\nNOTA: Cambiar esta configuración se recargará la interfaz de usuario.",
        ["esMX"] = "Al activar el rastreador se reemplazará el rastreador de  Blizzard predeterminado por el rastreador de Questie.\n\nNOTA: Cambiar esta configuración se recargará la interfaz de usuario.",
        ["frFR"] = "Activer le suivi remplacera le suivi de quête par défaut de Blizzard par le suivi de Questie.\n\nREMARQUE : Modifier ce paramètre rechargera l'interface utilisateur.",
        ["koKR"] = "추적기를 활성화하면 기본 블리자드 퀘스트 추적기가 Questie 추적기로 대체됩니다.\n\n참고: 이 설정을 변경하면 UI가 다시 로드됩니다.",
        ["ptBR"] = "Ativar o rastreador substituirá o rastreador de missões padrão de Blizzard pelo rastreador de Questie.\n\nNOTA: Alterar essa configuração recarregará a IU.",
        ["ruRU"] = "После нажатия данной кнопки Трекер Blizzard заменится Трекером Questie.\n\nПРИМЕЧАНИЕ: Эта настройка перезапускает пользовательский интерфейс",
        ["zhCN"] = "启用追踪器会将默认的暴雪自带任务追踪器替换为Questie追踪器。\n\n注意：更改后会重新载入界面",
        ["zhTW"] = "啟用任務位置提示插件的任務清單來取代遊戲內建的。\n\n更改後會重新載入介面",
    },
    ---------------------------------------------------------
    ["Reset Tracker"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Position zurücksetzen",
        ["esES"] = "Restablecer rastreador",
        ["esMX"] = "Restablecer rastreador",
        ["frFR"] = "Réinitialiser le suivi",
        ["koKR"] = "추적기 위치 재설정",
        ["ptBR"] = "Redefinir rastreador",
        ["ruRU"] = "Сброс позиции",
        ["zhCN"] = "重置追踪器",
        ["zhTW"] = "重置任務清單",
    },
    ["If the Questie Tracker is stuck offscreen or lost, you can reset it's location to the center of the screen with this button."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn der Questie-Tracker außerhalb des Bildschirms hängen bleibt oder verloren geht, kann seine Position mit dieser Schaltfläche auf die Mitte des Bildschirms zurückgesetzt werden (erfordert möglicherweise ein /reload).",
        ["esES"] = "Si el rastreador está atascado o perdido, puede restablecer su ubicación en el centro de la pantalla con este botón.",
        ["esMX"] = "Si el rastreador está atascado o perdido, puede restablecer su ubicación en el centro de la pantalla con este botón.",
        ["frFR"] = "Si le suivi est bloqué hors écran ou perdu, vous pouvez réinitialiser son emplacement au centre de l'écran avec ce bouton (peut nécessiter de /reload).",
        ["koKR"] = "Questie 트래커가 화면을 벗어나거나 잃어버린 경우, 이 버튼을 사용하여 화면 중앙으로 위치를 재설정 할 수 있습니다 (/reload 필요).",
        ["ptBR"] = "Se o rastreador estiver preso fora da tela ou perdido, você poderá redefinir sua localização para o centro da tela com este botão (pode exigir / recarregar).",
        ["ruRU"] = "Если Трекер исчез полностью или оказался за пределами экрана, то нажатие этой кнопки сбросит его положение в центр экрана (может потребоваться перезагрузка пользовательского интерфейса командой \"/reload\")",
        ["zhCN"] = "如果Questie追踪器卡在屏幕外或丢失，您可以使用此按钮将其位置重置到屏幕中央（可能需要重载界面 /reload）",
        ["zhTW"] = "如果任務清單跑出畫面或不見了，使用這個按鈕可以將它重置到畫面的中間",
    },
    ---------------------------------------------------------
    ["Objective Color"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest-Zielfarbe",
        ["esES"] = "Color del objetivo",
        ["esMX"] = "Color del objetivo",
        ["frFR"] = "Couleur du objectif",
        ["koKR"] = "퀘스트 목표 색상",
        ["ptBR"] = "Cor do objetivo",
        ["ruRU"] = "Цвет целей",
        ["zhCN"] = "目标颜色",
        ["zhTW"] = "目標顏色",
    },
    ["Change the color of Objectives in the Questie Tracker by how complete they are.\n\nNOTE: The Minimalistic option will not display the \"Blizzard Completion Text\" and just label the Quest as either \"Quest Complete!\" or \"Quest Failed!\"."] = {
        ["enUS"] = true,
        ["deDE"] = "Ändert die Farbe der Quest-Ziele im Questie-Tracker je nach Fortschritt.\n\nHINWEIS: Die minimalistische Option zeigt \"Blizzards Quest-Abgeschlossen-Text\" nicht an und kennzeichnet Quests nur mit \"Quest abgeschlossen!\" oder \"Quest fehlgeschlagen!\".",
        ["esES"] = "Cambia el color de los objetivos en el rastreador de misiones según lo completos que estén.\n\nNOTA: La opción Minimalista no mostrará el \"Texto de completación de Blizzard\" y solo mostrará la misión como \"¡Misión completada!\" o \"¡Misión fracasada!\".",
        ["esMX"] = "Cambia el color de los objetivos en el rastreador de misiones según lo completos que estén.\n\nNOTA: La opción Minimalista no mostrará el \"Texto de completación de Blizzard\" y solo mostrará la misión como \"¡Misión completada!\" o \"¡Misión fracasada!\".",
        ["frFR"] = "Modifiez la couleur des objectifs dans le suivi en fonction de leur état de terminaison.\n\nREMARQUE : L'option Minimaliste n'affichera pas le \"Texte de terminaison de Blizzard\" et se contentera d'afficher la quête comme \"Quête terminée !\" ou \"Quête échec !\".",
        ["koKR"] = "Questie 추적기에서 목표의 색을 완료도에 따라 변경합니다.\n\n참고: Minimalistic 옵션은 \"블리자드 완료 텍스트\"를 표시하지 않고 퀘스트를 \"퀘스트 완료!\" 또는 \"퀘스트 실패!\"로 표시합니다.",
        ["ptBR"] = "Mude a cor dos objetivos no rastreador conforme estiverem completos.\n\nNOTA: A opção Minimalista não mostrará o \"Texto de conclusão de Blizzard\" e apenas mostrará a missão como \"Missão concluída!\" ou \"Missão fracassada!\".",
        ["ruRU"] = "Изменение цвета целей заданий в Трекере в зависимости от прогресса выполнения.\n\nПРИМЕЧАНИЕ: Настройка \"Минимализм\" не будет отображать текст Blizzard об окончании задания, вместо этого будет отображаться \"Задание выполнено!\" или \"Задание провалено!\"",
        ["zhCN"] = "根据目标完成度更改Questie追踪器中目标的颜色。\n\n注意：极简选项将不会显示“暴雪完成文字”，只会将任务标记为“任务完成！”或“任务失败！”",
        ["zhTW"] = "依據目標完成度變更 Questie 追蹤器中目標的顏色。\n\n注意：極簡選項將不會顯示「暴雪完成文字」，僅將任務標記為「任務完成！」或「任務失敗！」",
    },
    ---------------------------------------------------------
    ["Red to Green"] = {
        ["enUS"] = true,
        ["deDE"] = "Rot zu Grün",
        ["esES"] = "Rojo a verde",
        ["esMX"] = "Rojo a verde",
        ["frFR"] = "Rouge à vert",
        ["koKR"] = "빨간색에서 초록색",
        ["ptBR"] = "Vermelho ao verde",
        ["ruRU"] = "От красного к зеленому",
        ["zhCN"] = "由红至绿",
        ["zhTW"] = "紅變綠",
    },
    ["White"] = {
        ["enUS"] = true,
        ["deDE"] = "Weiß",
        ["esES"] = "Blanco",
        ["esMX"] = "Blanco",
        ["frFR"] = "Blanc",
        ["koKR"] = "하얀색",
        ["ptBR"] = "Branco",
        ["ruRU"] = "Белый",
        ["zhCN"] = "白色",
        ["zhTW"] = "白色",
    },
    ["White and Green"] = {
        ["enUS"] = true,
        ["deDE"] = "Weiß und Grün",
        ["esES"] = "Blanco y verde",
        ["esMX"] = "Blanco y verde",
        ["frFR"] = "Blanc et vert",
        ["koKR"] = "하얀색과 초록색",
        ["ptBR"] = "Branco e verde",
        ["ruRU"] = "Белый и зеленый",
        ["zhCN"] = "白和绿",
        ["zhTW"] = "白和綠",
    },
    ["White to Green"] = {
        ["enUS"] = true,
        ["deDE"] = "Weiß zu Grün",
        ["esES"] = "Blanco a verde",
        ["esMX"] = "Blanco a verde",
        ["frFR"] = "Blanc à vert",
        ["koKR"] = "하얀색에서 초록색",
        ["ptBR"] = "Branco ao verde",
        ["ruRU"] = "От белого к зеленому",
        ["zhCN"] = "由白至绿",
        ["zhTW"] = "白變綠",
    },
    ["Minimalistic"] = {
        ["enUS"] = true,
        ["deDE"] = "Minimalistisch",
        ["esES"] = "Minimalista",
        ["esMX"] = "Minimalista",
        ["frFR"] = "Minimaliste",
        ["koKR"] = "미니멀리즘",
        ["ptBR"] = "Minimalista",
        ["ruRU"] = "Минимализм",
        ["zhCN"] = "极简",
        ["zhTW"] = "極簡",
    },
    ---------------------------------------------------------
    ["Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Sortierung", -- AI 🤖
        ["esES"] = "Ordenación", -- AI 🤖
        ["esMX"] = "Ordenación", -- AI 🤖
        ["frFR"] = "Tri", -- AI 🤖
        ["koKR"] = "정렬", -- AI 🤖
        ["ptBR"] = "Ordenação", -- AI 🤖
        ["ruRU"] = "Сортировка", -- AI 🤖
        ["zhCN"] = "排序", -- AI 🤖
        ["zhTW"] = "排序", -- AI 🤖
    },
    ["Zone Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Zonensortierung", -- AI 🤖
        ["esES"] = "Ordenación de las zonas", -- AI 🤖
        ["esMX"] = "Ordenación de las zonas", -- AI 🤖
        ["frFR"] = "Méthode de tri des zones", -- AI 🤖
        ["koKR"] = "지역 정렬", -- AI 🤖
        ["ptBR"] = "Ordenação das zonas", -- AI 🤖
        ["ruRU"] = "Сортировка зон", -- AI 🤖
        ["zhCN"] = "区域排序", -- AI 🤖
        ["zhTW"] = "區域排序", -- AI 🤖
    },
    ["How the zones are ordered in the Questie Tracker.\n\n\"None\" lists all Quests under one header."] = {
        ["enUS"] = true,
        ["deDE"] = "Wie die Zonen im Tracker sortiert werden.\n\n\"Keine\" listet alle Quests unter einer Überschrift auf.", -- AI 🤖
        ["esES"] = "La manera en que se ordenan las zonas en el rastreador.\n\n\"Ninguna\" muestra todas las misiones bajo un solo encabezado.", -- AI 🤖
        ["esMX"] = "La manera en que se ordenan las zonas en el rastreador.\n\n\"Ninguna\" muestra todas las misiones bajo un solo encabezado.", -- AI 🤖
        ["frFR"] = "Comment les zones sont triées dans le suivi.\n\n\"Aucun\" affiche toutes les quêtes sous un seul en-tête.", -- AI 🤖
        ["koKR"] = "Questie 추적기에서 지역이 정렬되는 방식.\n\n\"없음\"을 선택하면 모든 퀘스트가 하나의 제목 아래에 표시됩니다.", -- AI 🤖
        ["ptBR"] = "Como as zonas são ordenadas no rastreador.\n\n\"Nenhuma\" lista todas as missões sob um único cabeçalho.", -- AI 🤖
        ["ruRU"] = "Выбор типа сортировки зон в Трекере.\n\n\"Нет\" показывает все задания под одним заголовком",
        ["zhCN"] = "区域在Questie追踪器中的排序方式\n\n“无”会将所有任务列在同一个标题下", -- AI 🤖
        ["zhTW"] = "區域在Questie追蹤器中的排序方式\n\n「無」會將所有任務列在同一個標題下", -- AI 🤖
    },
    ["Reverse Zone Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Zonensortierung umkehren", -- AI 🤖
        ["esES"] = "Invertir el orden de las zonas", -- AI 🤖
        ["esMX"] = "Invertir el orden de las zonas", -- AI 🤖
        ["frFR"] = "Inverser le tri des zones", -- AI 🤖
        ["koKR"] = "지역 정렬 반전", -- AI 🤖
        ["ptBR"] = "Inverter a ordem das zonas", -- AI 🤖
        ["ruRU"] = "Обратная сортировка зон", -- AI 🤖
        ["zhCN"] = "反向区域排序", -- AI 🤖
        ["zhTW"] = "反向區域排序", -- AI 🤖
    },
    ["If checked, the zones are listed in the opposite order."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, werden die Zonen in umgekehrter Reihenfolge aufgelistet.", -- AI 🤖
        ["esES"] = "Si está seleccionado, las zonas se muestran en el orden inverso.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, las zonas se muestran en el orden inverso.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, les zones sont affichées dans l'ordre inverse.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 지역이 반대 순서로 표시됩니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, as zonas são listadas na ordem inversa.", -- AI 🤖
        ["ruRU"] = "Когда включено, зоны отображаются в обратном порядке", -- AI 🤖
        ["zhCN"] = "启用时，区域将按相反的顺序排列", -- AI 🤖
        ["zhTW"] = "啟用時，區域會以相反的順序排列", -- AI 🤖
    },
    ["Quest Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Questsortierung", -- AI 🤖
        ["esES"] = "Ordenación de las misiones", -- AI 🤖
        ["esMX"] = "Ordenación de las misiones", -- AI 🤖
        ["frFR"] = "Méthode de tri des quêtes", -- AI 🤖
        ["koKR"] = "퀘스트 정렬", -- AI 🤖
        ["ptBR"] = "Ordenação das missões", -- AI 🤖
        ["ruRU"] = "Сортировка заданий", -- AI 🤖
        ["zhCN"] = "任务排序", -- AI 🤖
        ["zhTW"] = "任務排序", -- AI 🤖
    },
    ["How the Quests under a header are ordered in the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Wie die Quests unter einer Überschrift im Tracker sortiert werden.", -- AI 🤖
        ["esES"] = "La manera en que se ordenan las misiones bajo un encabezado en el rastreador.", -- AI 🤖
        ["esMX"] = "La manera en que se ordenan las misiones bajo un encabezado en el rastreador.", -- AI 🤖
        ["frFR"] = "Comment les quêtes sous un en-tête sont triées dans le suivi.", -- AI 🤖
        ["koKR"] = "Questie 추적기에서 제목 아래의 퀘스트가 정렬되는 방식.", -- AI 🤖
        ["ptBR"] = "Como as missões sob um cabeçalho são ordenadas no rastreador.", -- AI 🤖
        ["ruRU"] = "Выбор типа сортировки заданий под заголовком в Трекере", -- AI 🤖
        ["zhCN"] = "标题下的任务在Questie追踪器中的排序方式", -- AI 🤖
        ["zhTW"] = "標題下的任務在Questie追蹤器中的排序方式", -- AI 🤖
    },
    ["Reverse Quest Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Questsortierung umkehren", -- AI 🤖
        ["esES"] = "Invertir el orden de las misiones", -- AI 🤖
        ["esMX"] = "Invertir el orden de las misiones", -- AI 🤖
        ["frFR"] = "Inverser le tri des quêtes", -- AI 🤖
        ["koKR"] = "퀘스트 정렬 반전", -- AI 🤖
        ["ptBR"] = "Inverter a ordem das missões", -- AI 🤖
        ["ruRU"] = "Обратная сортировка заданий", -- AI 🤖
        ["zhCN"] = "反向任务排序", -- AI 🤖
        ["zhTW"] = "反向任務排序", -- AI 🤖
    },
    ["Distant Quest Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Sortierung entfernter Quests", -- AI 🤖
        ["esES"] = "Ordenación de las misiones lejanas", -- AI 🤖
        ["esMX"] = "Ordenación de las misiones lejanas", -- AI 🤖
        ["frFR"] = "Méthode de tri des quêtes éloignées", -- AI 🤖
        ["koKR"] = "먼 퀘스트 정렬", -- AI 🤖
        ["ptBR"] = "Ordenação das missões distantes", -- AI 🤖
        ["ruRU"] = "Сортировка дальних заданий", -- AI 🤖
        ["zhCN"] = "远处任务排序", -- AI 🤖
        ["zhTW"] = "遠處任務排序", -- AI 🤖
    },
    ["How distant quests are ordered at the end of a zone."] = {
        ["enUS"] = true,
        ["deDE"] = "Wie entfernte Quests am Ende jeder Zonenliste sortiert werden.", -- AI 🤖
        ["esES"] = "Cómo se ordenan las misiones lejanas al final de la lista de cada zona.", -- AI 🤖
        ["esMX"] = "Cómo se ordenan las misiones lejanas al final de la lista de cada zona.", -- AI 🤖
        ["frFR"] = "Ordre des quêtes éloignées en fin de liste pour chaque zone.", -- AI 🤖
        ["koKR"] = "각 지역의 목록 끝에 표시되는 먼 퀘스트의 정렬 방식입니다.", -- AI 🤖
        ["ptBR"] = "Como as missões distantes são ordenadas no fim da lista de cada zona.", -- AI 🤖
        ["ruRU"] = "Порядок сортировки дальних заданий в конце списка каждой зоны.", -- AI 🤖
        ["zhCN"] = "设置每个区域任务列表末尾的远处任务的排序方式。", -- AI 🤖
        ["zhTW"] = "設定各區域任務清單末尾的遠處任務排序方式。", -- AI 🤖
    },
    ["Distant Quest Appearance"] = {
        ["enUS"] = true,
        ["deDE"] = "Darstellung entfernter Quests", -- AI 🤖
        ["esES"] = "Aspecto de las misiones lejanas", -- AI 🤖
        ["esMX"] = "Aspecto de las misiones lejanas", -- AI 🤖
        ["frFR"] = "Apparence des quêtes éloignées", -- AI 🤖
        ["koKR"] = "먼 퀘스트 표시 방식", -- AI 🤖
        ["ptBR"] = "Aparência das missões distantes", -- AI 🤖
        ["ruRU"] = "Вид дальних заданий", -- AI 🤖
        ["zhCN"] = "远处任务的外观", -- AI 🤖
        ["zhTW"] = "遠處任務的外觀", -- AI 🤖
    },
    ["Compact quest rows"] = {
        ["enUS"] = true,
        ["deDE"] = "Kompakte Questzeilen", -- AI 🤖
        ["esES"] = "Filas de misiones compactas", -- AI 🤖
        ["esMX"] = "Filas de misiones compactas", -- AI 🤖
        ["frFR"] = "Lignes de quêtes compactes", -- AI 🤖
        ["koKR"] = "간결한 퀘스트 행", -- AI 🤖
        ["ptBR"] = "Linhas de missões compactas", -- AI 🤖
        ["ruRU"] = "Компактные строки заданий", -- AI 🤖
        ["zhCN"] = "紧凑任务行", -- AI 🤖
        ["zhTW"] = "精簡任務列", -- AI 🤖
    },
    ["Horizontal dots"] = {
        ["enUS"] = true,
        ["deDE"] = "Horizontale Punkte", -- AI 🤖
        ["esES"] = "Puntos horizontales", -- AI 🤖
        ["esMX"] = "Puntos horizontales", -- AI 🤖
        ["frFR"] = "Points horizontaux", -- AI 🤖
        ["koKR"] = "가로 점", -- AI 🤖
        ["ptBR"] = "Pontos horizontais", -- AI 🤖
        ["ruRU"] = "Горизонтальные точки", -- AI 🤖
        ["zhCN"] = "横向圆点", -- AI 🤖
        ["zhTW"] = "水平圓點", -- AI 🤖
    },
    ["Same as Quest Sorting"] = {
        ["enUS"] = true,
        ["deDE"] = "Wie die Questsortierung", -- AI 🤖
        ["esES"] = "Igual que la ordenación de las misiones", -- AI 🤖
        ["esMX"] = "Igual que la ordenación de las misiones", -- AI 🤖
        ["frFR"] = "Identique au tri des quêtes", -- AI 🤖
        ["koKR"] = "퀘스트 정렬과 동일", -- AI 🤖
        ["ptBR"] = "Igual à ordenação das missões", -- AI 🤖
        ["ruRU"] = "Как сортировка заданий", -- AI 🤖
        ["zhCN"] = "与任务排序相同", -- AI 🤖
        ["zhTW"] = "與任務排序相同", -- AI 🤖
    },
    ["If checked, the Quests under a header are listed in the opposite order."] = {
        ["enUS"] = true,
        ["deDE"] = "Wenn dies aktiviert ist, werden die Quests unter einer Überschrift in umgekehrter Reihenfolge aufgelistet.", -- AI 🤖
        ["esES"] = "Si está seleccionado, las misiones bajo un encabezado se muestran en el orden inverso.", -- AI 🤖
        ["esMX"] = "Si está seleccionado, las misiones bajo un encabezado se muestran en el orden inverso.", -- AI 🤖
        ["frFR"] = "Si cette option est cochée, les quêtes sous un en-tête sont affichées dans l'ordre inverse.", -- AI 🤖
        ["koKR"] = "이 옵션을 선택하면 제목 아래의 퀘스트가 반대 순서로 표시됩니다.", -- AI 🤖
        ["ptBR"] = "Se marcado, as missões sob um cabeçalho são listadas na ordem inversa.", -- AI 🤖
        ["ruRU"] = "Когда включено, задания под заголовком отображаются в обратном порядке", -- AI 🤖
        ["zhCN"] = "启用时，标题下的任务将按相反的顺序排列", -- AI 🤖
        ["zhTW"] = "啟用時，標題下的任務會以相反的順序排列", -- AI 🤖
    },
    ---------------------------------------------------------
    ["None"] = {
        ["enUS"] = true,
        ["deDE"] = "Keine", -- AI 🤖
        ["esES"] = "Ninguna", -- AI 🤖
        ["esMX"] = "Ninguna", -- AI 🤖
        ["frFR"] = "Aucun", -- AI 🤖
        ["koKR"] = "없음", -- AI 🤖
        ["ptBR"] = "Nenhuma", -- AI 🤖
        ["ruRU"] = "Нет", -- AI 🤖
        ["zhCN"] = "无", -- AI 🤖
        ["zhTW"] = "無", -- AI 🤖
    },
    ["By Proximity (Steady)"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach Nähe (stabil)", -- AI 🤖
        ["esES"] = "Por proximidad (estable)", -- AI 🤖
        ["esMX"] = "Por proximidad (estable)", -- AI 🤖
        ["frFR"] = "Par proximité (stable)", -- AI 🤖
        ["koKR"] = "근접도 순 (안정형)", -- AI 🤖
        ["ptBR"] = "Por proximidade (estável)", -- AI 🤖
        ["ruRU"] = "По близости (стабильно)", -- AI 🤖
        ["zhCN"] = "按远近（稳定）", -- AI 🤖
        ["zhTW"] = "依遠近（穩定）", -- AI 🤖
    },
    ["By Relevance"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach Relevanz", -- AI 🤖
        ["esES"] = "Por relevancia", -- AI 🤖
        ["esMX"] = "Por relevancia", -- AI 🤖
        ["frFR"] = "Par pertinence", -- AI 🤖
        ["koKR"] = "관련도 순", -- AI 🤖
        ["ptBR"] = "Por relevância", -- AI 🤖
        ["ruRU"] = "По актуальности", -- AI 🤖
        ["zhCN"] = "按相关性", -- AI 🤖
        ["zhTW"] = "依相關性", -- AI 🤖
    },
    ["Summarize distant quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Entfernte Quests zusammenfassen", -- AI 🤖
        ["esES"] = "Resumir misiones lejanas", -- AI 🤖
        ["esMX"] = "Resumir misiones lejanas", -- AI 🤖
        ["frFR"] = "Regrouper les quêtes éloignées", -- AI 🤖
        ["koKR"] = "먼 퀘스트 요약", -- AI 🤖
        ["ptBR"] = "Resumir missões distantes", -- AI 🤖
        ["ruRU"] = "Сворачивать дальние задания", -- AI 🤖
        ["zhCN"] = "汇总远处任务", -- AI 🤖
        ["zhTW"] = "彙整遠處任務", -- AI 🤖
    },
    ["Group distant quests behind a clickable bar. Turn this off to show them in the regular quest list."] = {
        ["enUS"] = true,
        ["deDE"] = "Fasst entfernte Quests hinter einer anklickbaren Leiste zusammen. Deaktiviere diese Option, um sie in der normalen Questliste anzuzeigen.", -- AI 🤖
        ["esES"] = "Agrupa las misiones lejanas en una barra. Haz clic en ella para verlas. Desactiva esta opción para mostrarlas en la lista normal de misiones.", -- AI 🤖
        ["esMX"] = "Agrupa las misiones lejanas en una barra. Haz clic en ella para verlas. Desactiva esta opción para mostrarlas en la lista normal de misiones.", -- AI 🤖
        ["frFR"] = "Regroupe les quêtes éloignées dans une barre cliquable. Désactivez cette option pour les afficher dans la liste habituelle des quêtes.", -- AI 🤖
        ["koKR"] = "먼 퀘스트를 하나로 묶습니다. 막대를 클릭하면 해당 퀘스트가 표시됩니다. 이 옵션을 끄면 일반 퀘스트 목록에 표시됩니다.", -- AI 🤖
        ["ptBR"] = "Agrupa as missões distantes em uma barra clicável. Desative esta opção para exibi-las na lista normal de missões.", -- AI 🤖
        ["ruRU"] = "Объединяет дальние задания в группу. Нажмите на полоску, чтобы раскрыть группу. Отключите эту настройку, чтобы видеть задания в обычном списке.", -- AI 🤖
        ["zhCN"] = "将远处任务归为一组，点击分隔条即可展开。关闭此选项后，远处任务将显示在常规任务列表中。", -- AI 🤖
        ["zhTW"] = "將遠處任務合併為一組，點擊分隔列即可展開。停用此選項後，遠處任務會顯示在一般任務清單中。", -- AI 🤖
    },
    ["By Name"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach Name", -- AI 🤖
        ["esES"] = "Por nombre", -- AI 🤖
        ["esMX"] = "Por nombre", -- AI 🤖
        ["frFR"] = "Par nom", -- AI 🤖
        ["koKR"] = "이름순", -- AI 🤖
        ["ptBR"] = "Por nome", -- AI 🤖
        ["ruRU"] = "По названию", -- AI 🤖
        ["zhCN"] = "按名称", -- AI 🤖
        ["zhTW"] = "依名稱", -- AI 🤖
    },
    ["By %% Complete"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach %% Fertigstellung",
        ["esES"] = "Por %% completada",
        ["esMX"] = "Por %% completada",
        ["frFR"] = "Par %% complet",
        ["koKR"] = "완료된 퍼센트 순",
        ["ptBR"] = "Por %% completo",
        ["ruRU"] = "По %% выполнения",
        ["zhCN"] = "按完成度 %%",
        ["zhTW"] = "依完成度 %%",
    },
    ["By Level"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach Level",
        ["esES"] = "Por nivel",
        ["esMX"] = "Por nivel",
        ["frFR"] = "Par niveau",
        ["koKR"] = "레벨 순서",
        ["ptBR"] = "Por nivel",
        ["ruRU"] = "По уровню",
        ["zhCN"] = "按等级",
        ["zhTW"] = "依等級",
    },
    ["By Latest"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach Aktualität",
        ["esES"] = "Por más reciente",
        ["esMX"] = "Por más reciente",
        ["frFR"] = "Par plus récent",
        ["koKR"] = "최신 순",
        ["ptBR"] = "Por mais recente",
        ["ruRU"] = "По новизне",
        ["zhCN"] = "按最新",
        ["zhTW"] = "依最新",
    },
    ["By Proximity"] = {
        ["enUS"] = true,
        ["deDE"] = "Nach Nähe",
        ["esES"] = "Por proximidad",
        ["esMX"] = "Por proximidad",
        ["frFR"] = "Par proximité",
        ["koKR"] = "근접도 순",
        ["ptBR"] = "Por proximidade",
        ["ruRU"] = "По близости",
        ["zhCN"] = "按远近",
        ["zhTW"] = "依遠近",
    },
    ---------------------------------------------------------
    ["Shortcuts"] = {
        ["enUS"] = true,
        ["deDE"] = "Shortcuts", -- AI 🤖
        ["esES"] = "Atajos", -- AI 🤖
        ["esMX"] = "Atajos", -- AI 🤖
        ["frFR"] = "Raccourcis", -- AI 🤖
        ["koKR"] = "단축키", -- AI 🤖
        ["ptBR"] = "Atalhos", -- AI 🤖
        ["ruRU"] = "Сочетания клавиш", -- AI 🤖
        ["zhCN"] = "捷径", -- AI 🤖
        ["zhTW"] = "捷徑", -- AI 🤖
    },
    ---------------------------------------------------------
    ["Set |cFF54e33bTomTom|r Target"] = {
        ["enUS"] = true,
        ["deDE"] = "|cFF54e33bTomTom|r-Ziel setzen",
        ["esES"] = "Establecer objetivo de |cFF54e33bTomTom|r",
        ["esMX"] = "Establecer objetivo de |cFF54e33bTomTom|r",
        ["frFR"] = "Définir un point |cFF54e33bTomTom|r",
        ["koKR"] = "|cFF54e33bTomTom|r 대상 설정",
        ["ptBR"] = "Definir alvo de |cFF54e33bTomTom|r",
        ["ruRU"] = "Установить точку |cFF54e33bTomTom|r",
        ["zhCN"] = "显示|cFF54e33bTomTom|r箭头",
        ["zhTW"] = "|cFF54e33bTomTom|r 開始導航",
    },
    -- Classic and TBC only --
    ["This shortcut will set the TomTom arrow to point to either an NPC or the first incomplete Quest Objective (if location data is available)."] = {
        ["enUS"] = true,
        ["deDE"] = "Dieser Shortcut setzt den TomTom-Pfeil auf einen NPC oder das erste unvollständige Quest-Ziel (falls Positionsdaten verfügbar sind).",
        ["esES"] = "Este atajo configurará la flecha de TomTom para que apunte a un PNJ o al primer objetivo de misión incompleto (si hay datos de ubicación disponibles).",
        ["esMX"] = "Este atajo configurará la flecha de TomTom para que apunte a un PNJ o al primer objetivo de misión incompleto (si hay datos de ubicación disponibles).",
        ["frFR"] = "Ce raccourci définira la flèche TomTom pour pointer vers un PNJ ou le premier objectif de quête incomplet (si des données de localisation sont disponibles).",
        ["koKR"] = "이 단축키는 TomTom 화살표를 NPC나 첫 번째 미완성 퀘스트 목표로 설정합니다 (위치 데이터가 있는 경우).",
        ["ptBR"] = "Este atalho definirá a seta do TomTom para apontar para um NPC ou o primeiro objetivo de missão incompleto (se houver dados de localização disponíveis).",
        ["ruRU"] = "Сочетание клавиш для установки точки TomTom либо на NPC, либо на первую невыполненную цель задания (если имеются координаты)",
        ["zhCN"] = "此捷径将会设置 TomTom 箭头指向 NPC 或第一个未完成的任务目标（如果位置数据可用）",
        ["zhTW"] = "此捷徑將會設定 TomTom 箭頭指向 NPC 或第一個未完成的任務目標（如果位置資料可用）",
    },
    -- Wrath of the Lich King only --
    ["This shortcut will set the TomTom arrow to point to either an NPC or the first incomplete Quest Objective (if location data is available).\n\nNOTE: This will not work with Achievements."] = {
        ["enUS"] = true,
        ["deDE"] = "Der Tracker-Shortcut, um TomTom zu öffnen The tracker shortcut to open TomTom.",
        ["esES"] = "El atajo del rastreador para abrir TomTom",
        ["esMX"] = "El atajo del rastreador para abrir TomTom",
        ["frFR"] = "Définis le raccourci servant à ouvrir TomTom.",
        ["koKR"] = "추적기에서 TomTom 애드온을 여는 단축키를 설정합니다.",
        ["ptBR"] = "Atalho para abrir TomTom",
        ["ruRU"] = "Сочетание клавиш для установки точки TomTom либо на NPC, либо на первую невыполненную цель задания (если имеются координаты).\n\nПРИМЕЧАНИЕ: Это не работает с достижениями",
        ["zhCN"] = "此捷径将会设置 TomTom 箭头指向 NPC 或第一个未完成的任务目标（如果位置数据可用）\n\n注意：此功能不适用于成就",
        ["zhTW"] = "此捷徑將會設定 TomTom 箭頭指向 NPC 或第一個未完成的任務目標（如果位置資料可用）\n\n注意：此功能不適用於成就",
    },
    ---------------------------------------------------------
    -- Classic and TBC only --
    ["Show in Quest Log"] = {
        ["enUS"] = true,
        ["deDE"] = "Im Quest-Log anzeigen",
        ["esES"] = "Mostrar en el registro de misiones",
        ["esMX"] = "Mostrar en el registro de misiones",
        ["frFR"] = "Afficher dans le journal de quête",
        ["koKR"] = "퀘스트 로그에서 표시",
        ["ptBR"] = "Mostrar no registro de missões",
        ["ruRU"] = "Показать в журнале заданий",
        ["zhCN"] = "显示任务日志",
        ["zhTW"] = "顯示任務日誌",
    },
    -- Classic and TBC only --
    ["This shortcut will open the Quest Log with the clicked Quest selected."] = {
        ["enUS"] = true,
        ["deDE"] = "Dieser Shortcut öffnet das Quest-Log mit der angeklickten Quest.",
        ["esES"] = "Este atajo abrirá el registro de misiones con la misión en la que se hizo clic seleccionada.",
        ["esMX"] = "Este atajo abrirá el registro de misiones con la misión en la que se hizo clic seleccionada.",
        ["frFR"] = "Ce raccourci ouvrira le journal des quêtes avec la quête cliquée sélectionnée.",
        ["koKR"] = "이 단축키는 클릭한 퀘스트가 선택된 상태로 퀘스트 로그를 엽니다.",
        ["ptBR"] = "Este atalho abrirá o registro de missões com a missão clicada selecionada.",
        ["ruRU"] = "Сочетание клавиш для открытия задания в журнале заданий",
        ["zhCN"] = "此功能会打开任务日志并显示选点的任务",
        ["zhTW"] = "此功能會打開任務日誌並顯示選點的任務",
    },
    ---------------------------------------------------------
    -- Wrath of the Lich King only --
    ["Show Quest / Achievement"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest / Erfolg anzeigen",
        ["esES"] = "Mostrar misión/logro",
        ["esMX"] = "Mostrar misión/logro",
        ["frFR"] = "Afficher quête / haut fait",
        ["koKR"] = "퀘스트 / 업적 표시",
        ["ptBR"] = "Mostrar missão/conquista",
        ["ruRU"] = "Задание / Достижение",
        ["zhCN"] = "显示任务 / 成就",
        ["zhTW"] = "顯示任務 / 成就",
    },
    -- Wrath of the Lich King only --
    ["This shortcut will open the Quest Log with the clicked Quest selected or open Achievements with the clicked Achievement selected."] = {
        ["enUS"] = true,
        ["deDE"] = "Dieser Shortcut öffnet das Quest-Log mit der angeklickten Quest oder dem Erfolg.",
        ["esES"] = "Este atajo abrirá el registro de misiones con la misión cliqueada seleccionada o abrirá los logros con el logro cliqueado seleccionado.",
        ["esMX"] = "Este atajo abrirá el registro de misiones con la misión cliqueada seleccionada o abrirá los logros con el logro cliqueado seleccionado.",
        ["frFR"] = "Ce raccourci ouvrira le journal des quêtes avec la quête cliquée sélectionnée ou ouvrira les hauts faits avec le haut hait cliqué sélectionné.",
        ["koKR"] = "이 단축키는 클릭한 퀘스트나 업적을 선택하여 퀘스트 로그나 업적을 엽니다.",
        ["ptBR"] = "Este atalho abrirá o registro de missões com a missão clicada selecionada ou abrirá as conquistas com a conquista clicada selecionada.",
        ["ruRU"] = "Сочетание клавиш для открытия задания в журнале заданий или достижения в окне достижений",
        ["zhCN"] = "此功能会打开任务日志并显示选点的任务，或是打开成就窗口并显示选点的成就",
        ["zhTW"] = "此功能會打開任務日誌並顯示選點的任務，或是打開成就視窗並顯示選點的的成就",
    },
    ---------------------------------------------------------
    ["This shortcut shares a Quest with your group."] = {
        ["enUS"] = true,
        ["deDE"] = "Dieser Shortcut teilt eine Quest mit deiner Gruppe.", -- AI 🤖
        ["esES"] = "Este atajo comparte una misión con tu grupo.", -- AI 🤖
        ["esMX"] = "Este atajo comparte una misión con tu grupo.", -- AI 🤖
        ["frFR"] = "Ce raccourci partage une quête avec votre groupe.", -- AI 🤖
        ["koKR"] = "이 단축키는 퀘스트를 파티와 공유합니다.", -- AI 🤖
        ["ptBR"] = "Este atalho compartilha uma missão com seu grupo.", -- AI 🤖
        ["ruRU"] = "Сочетание клавиш, чтобы поделиться заданием с группой", -- AI 🤖
        ["zhCN"] = "此快捷键会将任务共享给你的队伍", -- AI 🤖
        ["zhTW"] = "此快捷鍵會將任務分享給你的隊伍", -- AI 🤖
    },
    -- Classic and TBC only --
    ["This shortcut removes a Quest from the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Dieser Shortcut entfernt eine Quest aus dem Questie-Tracker.", -- AI 🤖
        ["esES"] = "Este atajo elimina una misión del rastreador.", -- AI 🤖
        ["esMX"] = "Este atajo elimina una misión del rastreador.", -- AI 🤖
        ["frFR"] = "Ce raccourci retire une quête du suivi.", -- AI 🤖
        ["koKR"] = "이 단축키는 Questie 추적기에서 퀘스트를 제거합니다.", -- AI 🤖
        ["ptBR"] = "Este atalho remove uma missão do rastreador.", -- AI 🤖
        ["ruRU"] = "Сочетание клавиш для отмены отслеживания задания в Трекере", -- AI 🤖
        ["zhCN"] = "此快捷键会将任务从Questie追踪器中移除", -- AI 🤖
        ["zhTW"] = "此快捷鍵會將任務從任務清單中移除", -- AI 🤖
    },
    ---------------------------------------------------------
    -- Wrath of the Lich King only --
    ["Untrack"] = {
        ["enUS"] = true,
        ["deDE"] = "Nicht mehr verfolgen", -- AI 🤖
        ["esES"] = "Dejar de rastrear", -- AI 🤖
        ["esMX"] = "Dejar de rastrear", -- AI 🤖
        ["frFR"] = "Ne plus suivre", -- AI 🤖
        ["koKR"] = "추적 취소", -- AI 🤖
        ["ptBR"] = "Remover rastreio", -- AI 🤖
        ["ruRU"] = "Отмена отслеживания", -- AI 🤖
        ["zhCN"] = "取消追踪", -- AI 🤖
        ["zhTW"] = "取消追蹤", -- AI 🤖
    },
    -- Wrath of the Lich King only --
    ["This shortcut removes a Quest or an Achievement from the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Dieser Shortcut entfernt eine Quest oder einen Erfolg aus dem Questie-Tracker.", -- AI 🤖
        ["esES"] = "Este atajo elimina una misión o un logro del rastreador.", -- AI 🤖
        ["esMX"] = "Este atajo elimina una misión o un logro del rastreador.", -- AI 🤖
        ["frFR"] = "Ce raccourci retire une quête ou un haut fait du suivi.", -- AI 🤖
        ["koKR"] = "이 단축키는 Questie 추적기에서 퀘스트나 업적을 제거합니다.", -- AI 🤖
        ["ptBR"] = "Este atalho remove uma missão ou uma conquista do rastreador.", -- AI 🤖
        ["ruRU"] = "Сочетание клавиш для отмены отслеживания задания или достижения в Трекере", -- AI 🤖
        ["zhCN"] = "此快捷键会将任务或成就从Questie追踪器中移除", -- AI 🤖
        ["zhTW"] = "此快捷鍵會將任務或成就從任務清單中移除", -- AI 🤖
    },
    ---------------------------------------------------------
    ["Tracker Growth Direction"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker Wachstumsrichtung",
        ["esES"] = "Dirección de crecimiento",
        ["esMX"] = "Dirección de crecimiento",
        ["frFR"] = "Direction de croissance du suivi",
        ["koKR"] = "추적기 성장 방향",
        ["ptBR"] = "Direção de crescimento",
        ["ruRU"] = "Изменение размера Трекера",
        ["zhCN"] = "追踪器增长方向",
        ["zhTW"] = "清單增長方向",
    },
    ["This determines the direction in which the Questie Tracker grows when you add or remove Quests. For example, if you use the \"Up & Right\" option then the ideal place for the Tracker should be in the lower left-hand corner of your screen. This allows the \"Sizer Mode: Auto\" to push the Tracker Height and Width \"Up & Right\" so the Tracker doesn't inadvertently cover up elements of your UI."] = {
        ["enUS"] = true,
        ["deDE"] = "Dies bestimmt die Richtung, in der der Questie Tracker wächst, wenn Quests hinzugefügt oder entfernt werden. Wenn du beispielsweise die Option \"Oben & Rechts\" verwendest, sollte sich der Tracker idealerweise in der unteren linken Ecke deines Bildschirms befinden. Dies ermöglicht es dem \"Sizer-Modus: Auto\", die Tracker-Höhe und -Breite \"Oben & Rechts\" zu verschieben, damit der Tracker nicht versehentlich Elemente deiner UI verdeckt.",
        ["esES"] = "Esto determina la dirección en la que crece el rastreador cuando agregas o eliminas misiones. Por ejemplo, si usas la opción \"Arriba y derecha\", el lugar ideal para el rastreador debe ser en la esquina inferior izquierda de la pantalla. Esto permite que el \"Modo de medición: Automático\" empuje la altura y el ancho del rastreador hacia arriba y hacia la derecha para que el rastreador no cubra inadvertidamente elementos de su interfaz de usuario.",
        ["esMX"] = "Esto determina la dirección en la que crece el rastreador cuando agregas o eliminas misiones. Por ejemplo, si usas la opción \"Arriba y derecha\", el lugar ideal para el rastreador debe ser en la esquina inferior izquierda de la pantalla. Esto permite que el \"Modo de medición: Automático\" empuje la altura y el ancho del rastreador hacia arriba y hacia la derecha para que el rastreador no cubra inadvertidamente elementos de su interfaz de usuario.",
        ["frFR"] = "Cela détermine la direction dans laquelle le suivi se développe lorsque vous ajoutez ou supprimez des quêtes. Par exemple, si vous utilisez l'option \"Haut et Droite\", alors l'endroit idéal pour le suivi devrait être dans le coin inférieur gauche de votre écran. Cela permet au \"Mode de calibrage : Automatique\" de pousser la hauteur et la largeur du suivi \"Haut et Droite\" afin que le suivi ne recouvre pas involontairement des éléments de votre interface utilisateur.",
        ["koKR"] = "이 설정은 퀘스트를 추가하거나 제거할 때 Questie 추적기가 성장하는 방향을 결정합니다. 예를 들어, \"위쪽 & 오른쪽\" 옵션을 사용하면 추적기의 이상적인 위치는 화면의 왼쪽 하단이어야 합니다. 이를 통해 \"크기 조정 모드: 자동\"이 추적기의 높이와 너비를 \"위쪽 & 오른쪽\"으로 밀어 UI 요소를 덮지 않도록 합니다.",
        ["ptBR"] = "Isso determina a direção na qual o rastreador cresce quando você adiciona ou remove missões. Por exemplo, se você usar a opção \"Para Cima e Para a Direita\", então o local ideal para o rastreador deve ser no canto inferior esquerdo da tela. Isso permite que o \"Modo de medição: Automático\" empurre a Altura e a Largura do rastreador \"Para Cima e Para a Direita\" para que o rastreador não cubra inadvertidamente elementos da sua interface de usuário.",
        ["ruRU"] = "Определяет направление, в котором изменяется размер Трекера при добавлении или удалении заданий. Например, при использовании значения \"Вверх и вправо\" идеальным расположением для Трекера будет нижний левый угол вашего экрана. Это позволяет сайзеру (изменитель размера Трекера) в режиме \"Авто\" выставлять высоту и ширину Трекера \"Вверх и вправо\" так, чтобы Трекер случайно не скрыл элементы вашего интерфейса.",
        ["zhCN"] = "新增或移除任务时，Questie任务追踪器列表的增长方向。例如：列表在界面的左下方时，可以使用 \"上和右\"，让 \"调整大小模式：自动 \" 往 \"上和右\" 调整列表的高度和宽度，列表便不会挡住其他界面元素",
        ["zhTW"] = "新增或移除任務時，任務清單的延伸方向。例如清單位置在畫面的左下方時，可以使用 \"上和右\"，讓 \"調整大小模式：自動\" 往 \"上和右\" 調整清單的高度和寬度，清單便不會擋住其他介面",
    },
    ---------------------------------------------------------
    ["Up & Right"] = {
        ["enUS"] = true,
        ["deDE"] = "Oben & Rechts",
        ["esES"] = "Arriba y derecho",
        ["esMX"] = "Arriba y derecho",
        ["frFR"] = "En haut et à droite",
        ["koKR"] = "위쪽 & 오른쪽",
        ["ptBR"] = "Para cima e para a direita",
        ["ruRU"] = "Вверх и вправо",
        ["zhCN"] = "上和右",
        ["zhTW"] = "上和右",
    },
    ["Up & Left"] = {
        ["enUS"] = true,
        ["deDE"] = "Oben & Links",
        ["esES"] = "Arriba y izquierdo",
        ["esMX"] = "Arriba y izquierdo",
        ["frFR"] = "En haut et à gauche",
        ["koKR"] = "위쪽 & 왼쪽",
        ["ptBR"] = "Para cima e para a esquerda",
        ["ruRU"] = "Вверх и влево",
        ["zhCN"] = "上和左",
        ["zhTW"] = "上和左",
    },
    ["Down & Right"] = {
        ["enUS"] = true,
        ["deDE"] = "Unten & Rechts",
        ["esES"] = "Abajo y derecho",
        ["esMX"] = "Abajo y derecho",
        ["frFR"] = "En bas et à droite",
        ["koKR"] = "아래쪽 & 오른쪽",
        ["ptBR"] = "Para baixo e para a direita",
        ["ruRU"] = "Вниз и вправо",
        ["zhCN"] = "下和右",
        ["zhTW"] = "下和右",
    },
    ["Down & Left"] = {
        ["enUS"] = true,
        ["deDE"] = "Unten & Links",
        ["esES"] = "Abajo y izquierdo",
        ["esMX"] = "Abajo y izquierdo",
        ["frFR"] = "En bas et à gauche",
        ["koKR"] = "아래쪽 & 왼쪽",
        ["ptBR"] = "Para baixo e para a esquerda",
        ["ruRU"] = "Вниз и влево",
        ["zhCN"] = "下和左",
        ["zhTW"] = "下和左",
    },
    ---------------------------------------------------------
    ["Font Size for Active Quests Header"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftgröße für aktive Quests",
        ["esES"] = "Tamaño de fuente para misiones activas",
        ["esMX"] = "Tamaño de fuente para misiones activas",
        ["frFR"] = "Taille de police pour les quêtes actives",
        ["koKR"] = "활성 퀘스트의 글꼴 크기",
        ["ptBR"] = "Tamanho da fonte para missões ativas",
        ["ruRU"] = "Размер шрифта заголовка",
        ["zhCN"] = "当前任务标题字体大小",
        ["zhTW"] = "標題列文字大小",
    },
    ["The font size used for the Active Quests Header."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftgröße die für aktive Quests verwendet wird.",
        ["esES"] = "El tamaño de fuente utilizado para las misiones activas.",
        ["esMX"] = "El tamaño de fuente utilizado para las misiones activas.",
        ["frFR"] = "Taille de police utilisée par quêtes actives.",
        ["koKR"] = "Active Quests에서 사용하는 글꼴 크기입니다.",
        ["ptBR"] = "O tamanho da fonte que o missões ativas usa.",
        ["ruRU"] = "Размер шрифта, используемого в заголовке \"Активные задания\"",
        ["zhCN"] = "当前任务标题使用的字体大小",
        ["zhTW"] = "標題列文字的字體大小",
    },
    ---------------------------------------------------------
    ["Font for Active Quests Header"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftart für aktive Quests",
        ["esES"] = "Fuente para misiones activas",
        ["esMX"] = "Fuente para misiones activas",
        ["frFR"] = "Police pour les quêtes actives",
        ["koKR"] = "활성 퀘스트를위한 글꼴",
        ["ptBR"] = "Fonte para missões ativas",
        ["ruRU"] = "Шрифт заголовка",
        ["zhCN"] = "当前任务标题的字体",
        ["zhTW"] = "標題列字體",
    },
    ["The font used for the Active Quests Header."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftart die für aktive Quests verwendet wird.",
        ["esES"] = "La fuente utilizada para las misiones activas.",
        ["esMX"] = "La fuente utilizada para las misiones activas.",
        ["frFR"] = "La police utilisée par les quêtes en cours.",
        ["koKR"] = "액티브 퀘스트 글꼴이 사용합니다.",
        ["ptBR"] = "A fonte usada para missões ativas.",
        ["ruRU"] = "Шрифт, используемый в заголовке \"Активные задания\"",
        ["zhCN"] = "当前任务标题使用的字体",
        ["zhTW"] = "標題列文字的字體",
    },
    ---------------------------------------------------------
    ["Font Size for Zone Names"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftgröße für Zonennamen",
        ["esES"] = "Tamaño de fuente para nombres de zona",
        ["esMX"] = "Tamaño de fuente para nombres de zona",
        ["frFR"] = "Taille de police pour les noms de zone",
        ["koKR"] = "영역 이름의 글꼴 크기",
        ["ptBR"] = "Tamanho da fonte para nomes de zonas",
        ["ruRU"] = "Размер шрифта названий игровых зон",
        ["zhCN"] = "区域名称字体大小",
        ["zhTW"] = "區域名稱文字大小",
    },
    ["The font size used for zone names."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftgröße die für Zonennamen verwendet wird.",
        ["esES"] = "El tamaño de fuente utilizado para los nombres de zona.",
        ["esMX"] = "El tamaño de fuente utilizado para los nombres de zona.",
        ["frFR"] = "La taille de police utilisée pour les noms de zone.",
        ["koKR"] = "영역 이름에 사용되는 글꼴 크기입니다.",
        ["ptBR"] = "O tamanho da fonte usada para nomes de zonas.",
        ["ruRU"] = "Размер шрифта, используемого в названиях игровых зон",
        ["zhCN"] = "区域名称使用的字体大小",
        ["zhTW"] = "區域名稱文字的字體大小",
    },
    ---------------------------------------------------------
    ["Font for Zone Names"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftart für Zonennamen",
        ["esES"] = "Fuente para nombres de zona",
        ["esMX"] = "Fuente para nombres de zona",
        ["frFR"] = "Police pour les noms de zone",
        ["koKR"] = "영역 이름의 글꼴",
        ["ptBR"] = "Fonte para nomes de zonas",
        ["ruRU"] = "Шрифт названий игровых зон",
        ["zhCN"] = "区域名称字体",
        ["zhTW"] = "區域名稱字體",
    },
    ["The font used for zone names."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftart die für Zonennamen verwendet wird.",
        ["esES"] = "La fuente utilizada para los nombres de zona.",
        ["esMX"] = "La fuente utilizada para los nombres de zona.",
        ["frFR"] = "La police utilisée pour les noms de zone.",
        ["koKR"] = "영역 이름에 사용되는 글꼴입니다.",
        ["ptBR"] = "A fonte usada para nomes de zona.",
        ["ruRU"] = "Шрифт, используемый в названиях игровых зон",
        ["zhCN"] = "区域名称使用的字体",
        ["zhTW"] = "區域名稱文字的字體",
    },
    ---------------------------------------------------------
    ["Font Size for Quest Titles"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftgröße für Quest-Titel",
        ["esES"] = "Tamaño de fuente para títulos de misión",
        ["esMX"] = "Tamaño de fuente para títulos de misión",
        ["frFR"] = "Taille de police pour les titres de quête",
        ["koKR"] = "퀘스트 제목의 글꼴 크기",
        ["ptBR"] = "Tamanho da fonte para títulos de missão",
        ["ruRU"] = "Размер шрифта названий заданий",
        ["zhCN"] = "任务标题字体大小",
        ["zhTW"] = "任務標題文字大小",
    },
    ["The font size used for Quest Titles.\n\nNOTE: Objective font size will auto adjust to less than or equal to Quest font size. This is necessary to avoid any text collisions and formatting abnormalities."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftgröße der Quest-Titel.\n\nHINWEIS: Die Schriftgröße für Quest-Ziele wird automatisch auf weniger als oder gleich der Quest-Titel Schriftgröße angepasst. Dies ist notwendig, um Textkollisionen und Formatierungsfehler zu vermeiden.",
        ["esES"] = "El tamaño de fuente utilizado para los títulos de misión.\n\nNOTA: El tamaño de fuente de los objetivos se ajustará automáticamente a un tamaño menor o igual al del título de la misión. Esto es necesario para evitar colisiones de texto y anormalidades en el formato.",
        ["esMX"] = "El tamaño de fuente utilizado para los títulos de misión.\n\nNOTA: El tamaño de fuente de los objetivos se ajustará automáticamente a un tamaño menor o igual al del título de la misión. Esto es necesario para evitar colisiones de texto y anormalidades en el formato.",
        ["frFR"] = "La taille de police utilisée pour les titres de quête.\n\nREMARQUE : La taille de police des objectifs s'ajustera automatiquement à moins ou égale à la taille de police des quêtes. Cela est nécessaire pour éviter toute collision de texte et toute anomalie de formatage.",
        ["koKR"] = "퀘스트 제목에 사용되는 글꼴 크기입니다.\n\n참고: 목표 글꼴 크기는 퀘스트 글꼴 크기보다 작거나 같게 자동 조정됩니다. 이는 텍스트 충돌 및 형식 오류를 방지하기 위해 필요합니다.",
        ["ptBR"] = "O tamanho da fonte usado para os títulos de missão.\n\nNOTA: O tamanho da fonte do objetivo será ajustado automaticamente para menos ou igual ao tamanho da fonte da missão. Isso é necessário para evitar colisões de texto e anormalidades de formatação.",
        ["ruRU"] = "Размер шрифта, используемого в названиях заданий.\n\nПРИМЕЧАНИЕ: Размер шрифта целей будет автоматически скорректирован до значения меньше или равно \"Размер шрифта названий заданий\". Это необходимо для того, чтобы избежать любых проблем с текстом и форматированием",
        ["zhCN"] = "任务标题所使用的字体大小\n\n注意：任务目标的字体大小会自动调整为小于或等于任务标题的字体大小。这样可以避免文字重叠和格式异常",
        ["zhTW"] = "任務標題所使用的字體大小\n\n注意：任務目標的字體大小會自動調整為小於或等於任務標題的字體大小。這樣可以避免文字重疊和格式異常",
    },
    ---------------------------------------------------------
    ["Font for Quest Titles"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftart für Quest-Titel",
        ["esES"] = "Fuente para títulos de misión",
        ["esMX"] = "Fuente para títulos de misión",
        ["frFR"] = "Police pour les titres de quête",
        ["koKR"] = "퀘스트 타이틀용 글꼴",
        ["ptBR"] = "Fonte para títulos de missão",
        ["ruRU"] = "Шрифт названий заданий",
        ["zhCN"] = "任务标题字体",
        ["zhTW"] = "任務標題字體",
    },
    ["The font used for Quest Titles."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftart die für Quest-Titel verwendet wird.",
        ["esES"] = "La fuente utilizada para los títulos de misión.",
        ["esMX"] = "La fuente utilizada para los títulos de misión.",
        ["frFR"] = "La police utilisée pour les titres de quête.",
        ["koKR"] = "퀘스트 제목에 사용되는 글꼴입니다.",
        ["ptBR"] = "A fonte usada para os títulos de missão.",
        ["ruRU"] = "Шрифт, используемый в названиях заданий",
        ["zhCN"] = "任务标题使用的字体",
        ["zhTW"] = "任務標題文字的字體",
    },
    ---------------------------------------------------------
    ["Font Size for Objectives"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftgröße für Quest-Ziele",
        ["esES"] = "Tamaño de fuente para objetivos",
        ["esMX"] = "Tamaño de fuente para objetivos",
        ["frFR"] = "Taille de police pour les objectifs",
        ["koKR"] = "목표를위한 글꼴 크기",
        ["ptBR"] = "Tamanho da fonte para objetivos",
        ["ruRU"] = "Размер шрифта целей",
        ["zhCN"] = "目标字体大小",
        ["zhTW"] = "目標字體大小",
    },
    ["The font size used for Objectives.\n\nNOTE: Objective font size will auto adjust to less than or equal to Quest font size. This is necessary to avoid any text collisions and formatting abnormalities."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftgröße die für Quest-Ziele verwendet wird.",
        ["esES"] = "El tamaño de fuente utilizado para los objetivos.",
        ["esMX"] = "El tamaño de fuente utilizado para los objetivos.",
        ["frFR"] = "La taille de police utilisée pour les objectifs.",
        ["koKR"] = "목표에 사용되는 글꼴 크기입니다.",
        ["ptBR"] = "O tamanho da fonte usada para os objetivos.",
        ["ruRU"] = "Размер шрифта, используемого в наименованиях целей заданий.\n\nПРИМЕЧАНИЕ: Размер шрифта целей будет автоматически скорректирован до значения меньше или равно \"Размер шрифта названий заданий\". Это необходимо для того, чтобы избежать любых проблем с текстом и форматированием",
        ["zhCN"] = "用于任务目标的字体大小\n\n注意：任务目标的字体大小会自动调整为小于或等于任务标题的字体大小。这样做可以避免文字重叠和格式异常",
        ["zhTW"] = "用於任務目標的字體大小\n\n注意：任務目標的字體大小會自動調整為小於或等於任務標題的字體大小。這樣做可以避免文字重疊和格式異常",
    },
    ---------------------------------------------------------
    ["Font for Objectives"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftart für Quest-Ziele",
        ["esES"] = "Fuente para objetivos",
        ["esMX"] = "Fuente para objetivos",
        ["frFR"] = "Police pour les objectifs",
        ["koKR"] = "목표를위한 글꼴",
        ["ptBR"] = "Fonte para objetivos",
        ["ruRU"] = "Шрифт целей",
        ["zhCN"] = "目标字体",
        ["zhTW"] = "目標字體",
    },
    ["The font used for Objectives."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Schriftart die für Quest-Ziele verwendet wird.",
        ["esES"] = "La fuente utilizada para los objetivos.",
        ["esMX"] = "La fuente utilizada para los objetivos.",
        ["frFR"] = "La police utilisée pour les objectifs.",
        ["koKR"] = "목표에 사용되는 글꼴입니다.",
        ["ptBR"] = "A fonte usada para objetivos.",
        ["ruRU"] = "Шрифт, используемый в наименовании целей",
        ["zhCN"] = "目标的字体",
        ["zhTW"] = "目標的字體",
    },
    ---------------------------------------------------------
    ["Padding Between Quests"] = {
        ["enUS"] = true,
        ["deDE"] = "Abstand zwischen Quests",
        ["esES"] = "Espaciado entre misiones",
        ["esMX"] = "Espaciado entre misiones",
        ["frFR"] = "Espacement entre les quêtes",
        ["koKR"] = "퀘스트간 간격 설정",
        ["ptBR"] = "Espaçamento entre missões",
        ["ruRU"] = "Отступ между заданиями",
        ["zhCN"] = "任务间距",
        ["zhTW"] = "任務間距",
    },
    ["The amount of padding between Quests in the Questie Tracker.\n\nNOTE: Changing this setting while in Sizer Manual Mode will reset the Sizer back to Auto Mode"] = {
        ["enUS"] = true,
        ["deDE"] = "Der Abstand zwischen Quests im Questie-Tracker.\n\nHINWEIS: Wenn Sie diese Einstellung im manuellen Sizer-Modus ändern, wird der Sizer wieder in den automatischen Modus zurückgesetzt",
        ["esES"] = "La cantidad de espacio entre misiones en el rastreador.\n\nNOTA: Cambiar esta configuración mientras está en el modo manual de medición restablecerá el medidor nuevamente al modo automático.",
        ["esMX"] = "La cantidad de espacio entre misiones en el rastreador.\n\nNOTA: Cambiar esta configuración mientras está en el modo manual de medición restablecerá el medidor nuevamente al modo automático.",
        ["frFR"] = "La quantité d'espace entre les quêtes dans le suivi.\n\nREMARQUE : Modifier ce paramètre en mode manuel de calibrage réinitialisera le calibreur en mode automatique.",
        ["koKR"] = "Questie Tracker에서 퀘스트 사이의 패딩 양입니다.\n\n참고: Sizer 수동 모드에서 이 설정을 변경하면 Sizer가 다시 자동 모드로 재설정됩니다.",
        ["ptBR"] = "A quantidade de espaço entre missões no rastreador.\n\nNOTA: Alterar esta configuração no modo manual de medição irá redefinir o medidor de volta para o modo automático.",
        ["ruRU"] = "Установка отступа между заданиями в Трекере.\n\nПРИМЕЧАНИЕ: Если сайзер (изменитель размера Трекера) в ручном режиме, то изменение этой настройки сбросит режим сайзера на автоматический",
        ["zhCN"] = "Questie任务追踪器中任务之间的填充量\n\n注意：在手动缩放模式下更改此设置会将缩放重置为自动模式",
        ["zhTW"] = "清單中每個任務之間的距離\n\n注意：在手動調整大小的模式下更改此設定會重置為自動模式",
    },
    ---------------------------------------------------------
    ["Outline for Zones, Titles, and Objectives"] = {
        ["enUS"] = true,
        ["deDE"] = "Konturen für Zonen, Titel und Ziele",
        ["esES"] = "Contorno para zonas, títulos y objetivos",
        ["esMX"] = "Contorno para zonas, títulos y objetivos",
        ["frFR"] = "Contours pour les zones, les titres et les objectifs",
        ["koKR"] = "지역, 제목 및 목표에 대한 외곽선",
        ["ptBR"] = "Contorno para zonas, títulos e objetivos",
        ["ruRU"] = "Обводка шрифтов",
        ["zhCN"] = "区域、标题和目标的文字外框",
        ["zhTW"] = "區域、標題和目標的文字外框",
    },
    ["Slug Outline"] = {
        ["enUS"] = true,
        ["deDE"] = "Slug-Kontur", -- AI 🤖
        ["esES"] = "Contorno Slug", -- AI 🤖
        ["esMX"] = "Contorno Slug", -- AI 🤖
        ["frFR"] = "Contour Slug", -- AI 🤖
        ["koKR"] = "Slug 외곽선", -- AI 🤖
        ["ptBR"] = "Contorno Slug", -- AI 🤖
        ["ruRU"] = "Обводка Slug", -- AI 🤖
        ["zhCN"] = "Slug 文字外框", -- AI 🤖
        ["zhTW"] = "Slug 文字外框", -- AI 🤖
    },
    ["Slug Thick Outline"] = {
        ["enUS"] = true,
        ["deDE"] = "Dicke Slug-Kontur", -- AI 🤖
        ["esES"] = "Contorno grueso Slug", -- AI 🤖
        ["esMX"] = "Contorno grueso Slug", -- AI 🤖
        ["frFR"] = "Contour épais Slug", -- AI 🤖
        ["koKR"] = "Slug 두꺼운 외곽선", -- AI 🤖
        ["ptBR"] = "Contorno grosso Slug", -- AI 🤖
        ["ruRU"] = "Толстая обводка Slug", -- AI 🤖
        ["zhCN"] = "Slug 粗文字外框", -- AI 🤖
        ["zhTW"] = "Slug 粗文字外框", -- AI 🤖
    },
    ["The outline used for Quest Zones, Titles, and Objectives in the Questie Tracker."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Konturen die für Zonen, Titel und Ziele im Questie-Tracker verwendet werden.",
        ["esES"] = "El contorno utilizado para las zonas, títulos y objetivos en el rastreador.",
        ["esMX"] = "El contorno utilizado para las zonas, títulos y objetivos en el rastreador.",
        ["frFR"] = "Le contour utilisé pour les zones, les titres et les objectifs dans le suivi.",
        ["koKR"] = "Questie 추적기에서 퀘스트 지역, 제목 및 목표에 사용되는 외곽선입니다.",
        ["ptBR"] = "O contorno usado para as zonas, títulos e objetivos no rastreador.",
        ["ruRU"] = "Обводка для шрифтов названий игровых зон, названий заданий и целей",
        ["zhCN"] = "在Questie追踪器中，用于任务区域、标题与目标的文字外框样式",
        ["zhTW"] = "在Questie追蹤器中，用於任務區域、標題與目標的文字外框樣式",
    },
    ["Background Color"] = {
        ["enUS"] = true,
        ["deDE"] = "Hintergrundfarbe",
        ["esES"] = "Color de fondo",
        ["esMX"] = "Color de fondo",
        ["frFR"] = "Couleur d’arrière-plan",
        ["koKR"] = "배경 색상",
        ["ptBR"] = "Cor de fundo",
        ["ruRU"] = "Цвет фона",
        ["zhCN"] = "背景颜色",
        ["zhTW"] = "背景顏色",
    },
    ["Choose the color for the Questie Tracker background."] = {
        ["enUS"] = true,
        ["deDE"] = "Wähle die Farbe für den Questie-Tracker-Hintergrund.",
        ["esES"] = "Elige el color para el fondo del rastreador.",
        ["esMX"] = "Elige el color para el fondo del rastreador.",
        ["frFR"] = "Choisissez la couleur de l’arrière-plan du suivi.",
        ["koKR"] = "Questie 추적기 배경의 색상을 선택하세요.",
        ["ptBR"] = "Escolha a cor do fundo do rastreador.",
        ["ruRU"] = "Выберите цвет фона Трекера",
        ["zhCN"] = "选择Questie追踪器的背景颜色",
        ["zhTW"] = "選擇Questie追蹤器的背景顏色",
    },
    ---------------------------------------------------------
    ["Tracker Height Ratio"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker Höhenverhältnis",
        ["esES"] = "Relación de altura del rastreador",
        ["esMX"] = "Relación de altura del rastreador",
        ["frFR"] = "Ratio de hauteur du suivi",
        ["koKR"] = "추적기 높이 비율",
        ["ptBR"] = "Proporção de altura do rastreador",
        ["ruRU"] = "Соотношение высоты Трекера",
        ["zhCN"] = "追踪器高度比例",
        ["zhTW"] = "清單高度比例",
    },
    ["The height of the Questie Tracker based on percentage of usable screen height. A setting of 100 percent would make the Tracker fill the players entire screen height.\n\nNOTE: This setting only applies while in Sizer Mode: Auto"] = {
        ["enUS"] = true,
        ["deDE"] = "Die Höhe des Questie-Trackers basierend auf dem Prozentsatz der nutzbaren Bildschirmhöhe. Eine Einstellung von 100 Prozent würde den Tracker die gesamte Bildschirmhöhe des Spielers ausfüllen lassen.\n\nHINWEIS: Diese Einstellung gilt nur im Sizer-Modus: Auto",
        ["esES"] = "La altura del rastreador se basa en el porcentaje de la altura utilizable de la pantalla. Una configuración de 100 por ciento haría que el rastreador llenará toda la altura de la pantalla del jugador.\n\nNOTA: Esta configuración solo se aplica en el Modo de medición: Automático.",
        ["esMX"] = "La altura del rastreador se basa en el porcentaje de la altura utilizable de la pantalla. Una configuración de 100 por ciento haría que el rastreador llenará toda la altura de la pantalla del jugador.\n\nNOTA: Esta configuración solo se aplica en el Modo de medición: Automático.",
        ["frFR"] = "La hauteur du suivi en pourcentage de la hauteur d'écran utilisable. Un réglage de 100 pour cent ferait remplir la hauteur de l'écran du joueur.\n\nREMARQUE : Ce réglage ne s'applique que lors du Mode de calibrage : Automatique.",
        ["koKR"] = "Questie 추적기의 높이는 실행 가능한 화면 높이의 백분율을 기준으로 설정됩니다. 100%%로 설정하면 추적기가 화면 전체 높이를 차지하게 됩니다.\n\n참고: 이 설정은 '크기 조정 모드: 자동'에서만 적용됩니다.",
        ["ptBR"] = "A altura do rastreador baseada em percentagem da altura de tela utilizável. Uma configuração de 100 por cento faria com que o rastreador preenchesse toda a altura da tela do jogador.\n\nNOTA: Esta configuração só se aplica enquanto estiver no Modo de mediçao: Automático.",
        ["ruRU"] = "Высота Трекера, основанная на процентах от высоты экрана. Значение 100 заставит Трекер заполнять всю высоту экрана.\n\nПРИМЕЧАНИЕ: Эта настройка работает только тогда, когда сайзер (изменитель размера Трекера) в автоматическом режиме",
        ["zhCN"] = "Questie任务追踪器高度依据可用的界面高度百分比，100%%会让列表和界面一样高\n\n注意：此设定只在调整大小模式为自动时有效",
        ["zhTW"] = "清單高度依據可用的畫面高度百分比，100%%會讓清單和畫面一樣高\n\n注意：此設定只在調整大小模式為自動時有效",
    },
    ["Tracker Width Ratio"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker Breitenverhältnis",
        ["esES"] = "Relación de anchura del rastreador",
        ["esMX"] = "Relación de anchura del rastreador",
        ["frFR"] = "Ratio de largeur du suivi",
        ["koKR"] = "추적기 너비 비율",
        ["ptBR"] = "Proporção de largura do rastreador",
        ["ruRU"] = "Соотношение ширины Трекера",
        ["zhCN"] = "追踪器宽度比例",
        ["zhTW"] = "清單寬度比例",
    },
    ["The width of the Questie Tracker based on percentage of usable screen width. A setting of 100 percent would make the Tracker fill the players entire screen width.\n\nNOTE: This setting only applies while in Sizer Mode: Auto"] = {
        ["enUS"] = true,
        ["deDE"] = "Die Breite des Questie-Trackers basierend auf dem Prozentsatz der nutzbaren Bildschirmbreite. Eine Einstellung von 100 Prozent würde den Tracker die gesamte Bildschirmbreite des Spielers ausfüllen lassen.\n\nHINWEIS: Diese Einstellung gilt nur im Sizer-Modus: Auto",
        ["esES"] = "La anchura del rastreador se basa en el porcentaje de la anchura utilizable de la pantalla. Una configuración de 100 por ciento haría que el rastreador llenará toda la anchura de la pantalla del jugador.\n\nNOTA: Esta configuración solo se aplica en el Modo de medición: Automático.",
        ["esMX"] = "La anchura del rastreador se basa en el porcentaje de la anchura utilizable de la pantalla. Una configuración de 100 por ciento haría que el rastreador llenará toda la anchura de la pantalla del jugador.\n\nNOTA: Esta configuración solo se aplica en el Modo de medición: Automático.",
        ["frFR"] = "La largeur du suivi en pourcentage de la largeur d'écran utilisable. Un réglage de 100 pour cent ferait remplir la largeur de l'écran du joueur.\n\nREMARQUE : Ce réglage ne s'applique que lors du Mode de calibrage : Automatique.",
        ["koKR"] = "Questie 추적기의 너비는 실행 가능한 화면 너비의 백분율을 기준으로 설정됩니다. 100%%로 설정하면 추적기가 화면 전체 너비를 차지하게 됩니다.\n\n참고: 이 설정은 '크기 조정 모드: 자동'에서만 적용됩니다.",
        ["ptBR"] = "A largura do rastreador baseada em percentagem da largura de tela utilizável. Uma configuração de 100 por cento faria com que o rastreador preenchesse toda a largura da tela do jogador.\n\nNOTA: Esta configuração só se aplica enquanto estiver no Modo de mediçao: Automático.",
        ["ruRU"] = "Ширина Трекера, основанная на процентах от ширины экрана. Значение 100 заставит Трекер заполнять всю ширину экрана.\n\nПРИМЕЧАНИЕ: Эта настройка работает только тогда, когда сайзер (изменитель размера Трекера) в автоматическом режиме",
        ["zhCN"] = "Questie任务追踪器宽度依据可用的界面宽度百分比，100%% 会让列表和界面一样宽。\n\n注意：此设定只在调整大小模式为自动时有效",
        ["zhTW"] = "清單寬度依據可用的畫面寬度百分比，100%% 會讓清單和畫面一樣寬。\n\n注意：此設定只在調整大小模式為自動時有效",
    },
    ["Font Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Schriftarten",
        ["esES"] = "Opciones de fuente",
        ["esMX"] = "Opciones de fuente",
        ["frFR"] = "Options de police",
        ["koKR"] = "글꼴 옵션",
        ["ptBR"] = "Opções de fonte",
        ["ruRU"] = "Настройки шрифтов",
        ["zhCN"] = "字体选项",
        ["zhTW"] = "字體選項",
    },
    ["Quest Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest-Einstellungen",
        ["esES"] = "Opciones de misión",
        ["esMX"] = "Opciones de misión",
        ["frFR"] = "Options de quête",
        ["koKR"] = "퀘스트 옵션",
        ["ptBR"] = "Opções de missão",
        ["ruRU"] = "Настройки заданий",
        ["zhCN"] = "任务选项",
        ["zhTW"] = "任務選項",
    },
    ["Quest and Achievement Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Quest- und Erfolg-Einstellungen",
        ["esES"] = "Opciones de misión y logro",
        ["esMX"] = "Opciones de misión y logro",
        ["frFR"] = "Options des quêtes et des hauts faits",
        ["koKR"] = "퀘스트 및 업적 옵션",
        ["ptBR"] = "Opções de missões e conquistas",
        ["ruRU"] = "Настройки заданий и достижений",
        ["zhCN"] = "任务和成就选项",
        ["zhTW"] = "任務和成就選項",
    },
    ["Tracker Window Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Fenster-Einstellungen",
        ["esES"] = "Opciones de la ventana del rastreador",
        ["esMX"] = "Opciones de la ventana del rastreador",
        ["frFR"] = "Options de la fenêtre de suivi",
        ["koKR"] = "추적기 창 옵션",
        ["ptBR"] = "Opções da janela do rastreador",
        ["ruRU"] = "Настройки окна Трекера",
        ["zhCN"] = "追踪器窗口选项",
        ["zhTW"] = "任務清單視窗選項",
    },
    ["Tracker Background"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Hintergrund",
        ["esES"] = "Fondo del rastreador",
        ["esMX"] = "Fondo del rastreador",
        ["frFR"] = "Arrière-plan du suivi",
        ["koKR"] = "추적기 배경",
        ["ptBR"] = "Fundo do rastreador",
        ["ruRU"] = "Фон Трекера",
        ["zhCN"] = "追踪器背景",
        ["zhTW"] = "任務清單背景",
    },
    ["Tracker Header"] = {
        ["enUS"] = true,
        ["deDE"] = "Tracker-Kopfzeile",
        ["esES"] = "Encabezado del rastreador",
        ["esMX"] = "Encabezado del rastreador",
        ["frFR"] = "En-tête du suivi",
        ["koKR"] = "추적기 헤더",
        ["ptBR"] = "Cabeçalho do rastreador",
        ["ruRU"] = "Заголовок Трекера",
        ["zhCN"] = "追踪器标题",
        ["zhTW"] = "任務清單標題列",
    },
}

for k, v in pairs(trackerOptionsLocales) do
    l10n.translations[k] = v
end
