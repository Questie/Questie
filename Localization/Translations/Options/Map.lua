local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local mapOptionsLocales = {
    ["Map"] = {
        ["enUS"] = true,
        ["deDE"] = "Weltkarte",
        ["esES"] = "Mapa",
        ["esMX"] = "Mapa",
        ["frFR"] = "Carte",
        ["koKR"] = "지도",
        ["ptBR"] = "Mapa",
        ["ruRU"] = "Карта мира",
        ["zhCN"] = "大地图",
        ["zhTW"] = "大地圖",
    },
    ["Map Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Weltkarten-Einstellungen",
        ["esES"] = "Opciones del mapa",
        ["esMX"] = "Opciones del mapa",
        ["frFR"] = "Options de la carte",
        ["koKR"] = "지도 옵션",
        ["ptBR"] = "Opções do mapa",
        ["ruRU"] = "Настройки карты мира",
        ["zhCN"] = "大地图选项",
        ["zhTW"] = "大地圖選項",
    },
    ["Show Questie Map Button"] = {
        ["enUS"] = true,
        ["deDE"] = "Zeige Questie-Button an der Weltkarte",
        ["esES"] = "Mostrar botón de Questie en el mapa",
        ["esMX"] = "Mostrar botón de Questie en el mapa",
        ["frFR"] = "Afficher le bouton Questie sur la carte",
        ["koKR"] = "Questie 지도 버튼 표시",
        ["ptBR"] = "Mostrar o botão de Questie no mapa",
        ["ruRU"] = "Кнопка Questie",
        ["zhCN"] = "大地图显示Questie按钮",
        ["zhTW"] = "顯示大地圖的任務圖示按鈕",
    },
    ["Hide Map Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Kartensymbole verstecken", -- AI 🤖
        ["esES"] = "Ocultar iconos del mapa", -- AI 🤖
        ["esMX"] = "Ocultar iconos del mapa", -- AI 🤖
        ["frFR"] = "Cacher les icônes de la carte", -- AI 🤖
        ["koKR"] = "지도 아이콘 숨기기", -- AI 🤖
        ["ptBR"] = "Ocultar ícones do mapa", -- AI 🤖
        ["ruRU"] = "Скрыть значки на карте", -- AI 🤖
        ["zhCN"] = "隐藏地图图标", -- AI 🤖
        ["zhTW"] = "隱藏地圖圖示", -- AI 🤖
    },
    ["Show Map Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Kartensymbole anzeigen", -- AI 🤖
        ["esES"] = "Mostrar iconos del mapa", -- AI 🤖
        ["esMX"] = "Mostrar iconos del mapa", -- AI 🤖
        ["frFR"] = "Afficher les icônes de la carte", -- AI 🤖
        ["koKR"] = "지도 아이콘 표시", -- AI 🤖
        ["ptBR"] = "Mostrar ícones do mapa", -- AI 🤖
        ["ruRU"] = "Показать значки на карте", -- AI 🤖
        ["zhCN"] = "显示地图图标", -- AI 🤖
        ["zhTW"] = "顯示地圖圖示", -- AI 🤖
    },
    ["Enable or disable the Show/Hide Questie Button on Map (May fix some Map Addon interactions)."] = {
        ["enUS"] = true,
        ["deDE"] = "Aktiviert/Deaktiviert den Zeigen/Verstecken-Button an der Weltkarte (repariert möglicherweise Karten-Addon Interaktionen).",
        ["esES"] = "Activa o desactiva el botón de Questie en el mapa (puede solucionar algunas interacciones con los addons de mapas).",
        ["esMX"] = "Activa o desactiva el botón de Questie en el mapa (puede solucionar algunas interacciones con los addons de mapas).",
        ["frFR"] = "Active l'affichage du bouton de Questie sur la carte (peut corriger certaines interactions avec des add-ons modifiant la carte).",
        ["koKR"] = "지도에 Questie 버튼을 표시합니다 (따로 지도 애드온을 사용할 경우 충돌할 수 있습니다)",
        ["ptBR"] = "Ativa ou desativa o botão de Questie no mapa (pode corrigir algumas interações com os addons de mapas).",
        ["ruRU"] = "Показать/скрыть кнопку Questie на карте (может исправить некоторые проблемы с аддонами карт)",
        ["zhCN"] = "启用或停用大地图上的Questie切换按钮（可以解决某些地图插件的冲突）",
        ["zhTW"] = "啟用或停用大地圖上的顯示/隱藏任務圖示按鈕 (可以修正某些地圖插件的互動問題)",
    },
    ["Map Note Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Weltkarten-Notiz-Einstellungen",
        ["esES"] = "Opciones de las notas de mapa",
        ["esMX"] = "Opciones de las notas de mapa",
        ["frFR"] = "Options des notes sur la carte",
        ["koKR"] = "지도 아이콘 설정",
        ["ptBR"] = "Opções de anotação de mapa",
        ["ruRU"] = "Настройки размеров значков",
        ["zhCN"] = "大地图标记",
        ["zhTW"] = "大地圖圖示選項",
    },
    ["Scale for Available/Complete Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Skalierung der Icons für verfügbare/abgeschlossene Quests",
        ["esES"] = "Tamaño de iconos de misión disponible y completada",
        ["esMX"] = "Tamaño de iconos de misión disponible y completada",
        ["frFR"] = "Échelle des icônes de quête disponible/terminée",
        ["koKR"] = "수행가능/완료 퀘스트 아이콘 크기",
        ["ptBR"] = "Escala para ícones disponíveis/completos",
        ["ruRU"] = "Размер значков заданий",
        ["zhCN"] = "可取得与可完成的图标大小",
        ["zhTW"] = "可接/完成圖示縮放大小",
    },
    ["Scale for Event Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Skalierung der Event-Icons",
        ["esES"] = "Tamaño de iconos de evento",
        ["esMX"] = "Tamaño de iconos de evento",
        ["frFR"] = "Échelle des icônes d'évènement",
        ["koKR"] = "이벤트 아이콘 크기",
        ["ptBR"] = "Escala de ícones de eventos",
        ["ruRU"] = "Размер значков игровых событий",
        ["zhCN"] = "缩放事件图标大小",
        ["zhTW"] = "事件圖示縮放大小",
    },
    ["Scale for Loot Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Skalierung der Beute-Icons",
        ["esES"] = "Tamaño de iconos de botín",
        ["esMX"] = "Tamaño de iconos de botín",
        ["frFR"] = "Échelle des icônes de butin",
        ["koKR"] = "수집 아이콘 크기",
        ["ptBR"] = "Escala para ícones de saque",
        ["ruRU"] = "Размер значков добычи",
        ["zhCN"] = "缩放拾取物品图标大小",
        ["zhTW"] = "撿東西圖示縮放大小",
    },
    ["Scale for Slay Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Skalierung der Töten-Icons",
        ["esES"] = "Tamaño de iconos de matanza",
        ["esMX"] = "Tamaño de iconos de matanza",
        ["frFR"] = "Échelle des icônes de tuerie",
        ["koKR"] = "처치 아이콘 크기",
        ["ptBR"] = "Escala para ícones de matança",
        ["ruRU"] = "Размер значков убийств",
        ["zhCN"] = "缩放击杀图标大小",
        ["zhTW"] = "殺怪圖示縮放大小",
    },
    ["Scale for Object Icons"] = {
        ["enUS"] = true,
        ["deDE"] = "Skalierung der Objekt-Icons",
        ["esES"] = "Tamaño de iconos de objeto",
        ["esMX"] = "Tamaño de iconos de objeto",
        ["frFR"] = "Échelle des icônes d'objet",
        ["koKR"] = "오브젝트 아이콘 크기",
        ["ptBR"] = "Escala para ícones de objetos",
        ["ruRU"] = "Размер значков объектов",
        ["zhCN"] = "物体图标比例",
        ["zhTW"] = "物體圖示比例",
    },
    ["Show Map Coordinates"] = {
        ["enUS"] = true,
        ["deDE"] = "Karten- und Zeiger-Koordinaten",
        ["esES"] = "Coordenadas de mapa y ratón",
        ["esMX"] = "Coordenadas de mapa y ratón",
        ["frFR"] = "Coordonnées",
        ["koKR"] = "지도 및 커서 좌표",
        ["ptBR"] = "Coordenadas de mapa e cursor",
        ["ruRU"] = "Координаты (карта)",
        ["zhCN"] = "显示大地图坐标",
        ["zhTW"] = "大地圖和滑鼠坐標",
    },
    ["Place the Player's coordinates and Cursor's coordinates on the Map's title."] = {
        ["enUS"] = true,
        ["deDE"] = "Koordinaten von Spieler- und Mauszeiger-Koordinaten an der Weltkarte.",
        ["esES"] = "Muestra las coordenadas del jugador y del ratón en el título del mapa.",
        ["esMX"] = "Muestra las coordenadas del jugador y del ratón en el título del mapa.",
        ["frFR"] = "Affiche les coordonnées du joueur et celles du curseur dans le titre de la carte.",
        ["koKR"] = "지도 제목 영역에 플레이어 및 커서의 좌표를 표시합니다.",
        ["ptBR"] = "Mostra as coordenadas do jogador e do cursor no título do mapa.",
        ["ruRU"] = "Показать/скрыть координаты игрока и курсора в заголовке карты мира",
        ["zhCN"] = "在大地图标题上显示玩家与鼠标指向位置的坐标",
        ["zhTW"] = "在大地圖的標題中顯示玩家和滑鼠游標的坐標",
    },
    ["Map Coordinates Decimal Precision"] = {
        ["enUS"] = true,
        ["deDE"] = "Dezimalpunkt-Genauigkeit der Koordinaten",
        ["esES"] = "Precisión de coordenadas en el mapa",
        ["esMX"] = "Precisión de coordenadas en el mapa",
        ["frFR"] = "Précision des coordonnées sur la carte",
        ["koKR"] = "지도 좌표 소수점 표시 설정",
        ["ptBR"] = "Precisão de coordenadas no mapa",
        ["ruRU"] = "Количество знаков после запятой",
        ["zhCN"] = "坐标数值精确度",
        ["zhTW"] = "地圖坐標小數點精確度",
    },
    ["How many decimals to include in the precision on the Map for Player and Cursor coordinates.\n(Default: %s)"] = {
        ["enUS"] = true,
        ["deDE"] = "Wie viele Nachkommastellen in die Genauigkeit für Spieler- und Mauszeiger-Koordinanten einfließen sollen.\n(Standard: %s)",
        ["esES"] = "Cuántos decimales de precisión tienen que tener las coordenadas en el mapa para el jugador y el ratón.\n(Predeterminado: %s)",
        ["esMX"] = "Cuántos decimales de precisión tienen que tener las coordenadas en el mapa para el jugador y el ratón.\n(Predeterminado: %s)",
        ["frFR"] = "Définis combien de décimales sont à inclure dans les coordonnées du joueur et du curseur.\n(Par défaut : %s)",
        ["koKR"] = "지도 좌표에 소수점 몇자리까지 표시할지 설정합니다.\n(기본값: %s)",
        ["ptBR"] = "Número de casas decimais a serem incluídas na precisão do mapa para as coordenadas do jogador e do cursor.\n(Padrão: %s)",
        ["ruRU"] = "Допустимое количество знаков после запятой при отображении координат\n(по умолчанию: %s)",
        ["zhCN"] = "大地图的坐标要显示到小数点后几位\n（默认：%s）",
        ["zhTW"] = "大地圖的玩家和滑鼠游標坐標要顯示幾位小數。\n（預設值：%s）",
    },
    ["Waypoints"] = {
        ["enUS"] = true,
        ["deDE"] = "Wegpunkte", -- AI 🤖
        ["esES"] = "Puntos de ruta", -- AI 🤖
        ["esMX"] = "Puntos de ruta", -- AI 🤖
        ["frFR"] = "Points de route", -- AI 🤖
        ["koKR"] = "웨이포인트", -- AI 🤖
        ["ptBR"] = "Pontos de rota", -- AI 🤖
        ["ruRU"] = "Линии маршрутов",
        ["zhCN"] = "航点", -- AI 🤖
        ["zhTW"] = "航點", -- AI 🤖
    },
    ["Highlight patrol paths on hover"] = {
        ["enUS"] = true,
        ["deDE"] = "Patrouillenwege bei Mouseover hervorheben", -- AI 🤖
        ["esES"] = "Resaltar rutas de patrulla al pasar el cursor", -- AI 🤖
        ["esMX"] = "Resaltar rutas de patrulla al pasar el cursor", -- AI 🤖
        ["frFR"] = "Surligner les trajets de patrouille au survol", -- AI 🤖
        ["koKR"] = "마우스를 올리면 순찰 경로 강조", -- AI 🤖
        ["ptBR"] = "Destacar rotas de patrulha ao passar o cursor", -- AI 🤖
        ["ruRU"] = "Подсветка линий маршрутов при наведении",
        ["zhCN"] = "鼠标悬停时高亮巡逻路线", -- AI 🤖
        ["zhTW"] = "滑鼠懸停時醒目提示巡邏路線", -- AI 🤖
    },
    ["Hovering an NPC's icon or one of its patrol paths draws all of its paths in the highlight color."] = {
        ["enUS"] = true,
        ["deDE"] = "Steht der Mauszeiger über dem Icon eines NPCs oder einem seiner Patrouillenwege, werden alle seine Wege in der Hervorhebungsfarbe gezeichnet.", -- AI 🤖
        ["esES"] = "Al pasar el cursor sobre el icono de un PNJ o una de sus rutas de patrulla, todas sus rutas se dibujan en el color de resaltado.", -- AI 🤖
        ["esMX"] = "Al pasar el cursor sobre el icono de un PNJ o una de sus rutas de patrulla, todas sus rutas se dibujan en el color de resaltado.", -- AI 🤖
        ["frFR"] = "Survoler l'icône d'un PNJ ou l'un de ses trajets de patrouille affiche tous ses trajets dans la couleur de surbrillance.", -- AI 🤖
        ["koKR"] = "NPC의 아이콘이나 순찰 경로 중 하나에 마우스를 올리면 해당 NPC의 모든 경로를 강조 색상으로 그립니다.", -- AI 🤖
        ["ptBR"] = "Passar o cursor sobre o ícone de um NPC ou uma de suas rotas de patrulha desenha todas as suas rotas na cor de destaque.", -- AI 🤖
        ["ruRU"] = "При наведении на значок NPC или на один из его маршрутов все его маршруты рисуются цветом подсветки",
        ["zhCN"] = "鼠标悬停在NPC的图标或其任意巡逻路线上时，以高亮颜色绘制其所有路线。", -- AI 🤖
        ["zhTW"] = "滑鼠懸停在NPC的圖示或其任一巡邏路線上時，以醒目提示顏色繪製其所有路線。", -- AI 🤖
    },
    ["Line width"] = {
        ["enUS"] = true,
        ["deDE"] = "Linienbreite", -- AI 🤖
        ["esES"] = "Grosor de línea", -- AI 🤖
        ["esMX"] = "Grosor de línea", -- AI 🤖
        ["frFR"] = "Épaisseur des lignes", -- AI 🤖
        ["koKR"] = "선 두께", -- AI 🤖
        ["ptBR"] = "Espessura da linha", -- AI 🤖
        ["ruRU"] = "Толщина линий", -- AI 🤖
        ["zhCN"] = "线条宽度", -- AI 🤖
        ["zhTW"] = "線條寬度", -- AI 🤖
    },
    ["How wide patrol paths are drawn. (Default: %s)"] = {
        ["enUS"] = true,
        ["deDE"] = "Wie breit Patrouillenwege gezeichnet werden. (Standard: %s)", -- AI 🤖
        ["esES"] = "Grosor con el que se dibujan las rutas de patrulla. (Predeterminado: %s)", -- AI 🤖
        ["esMX"] = "Grosor con el que se dibujan las rutas de patrulla. (Predeterminado: %s)", -- AI 🤖
        ["frFR"] = "Épaisseur des trajets de patrouille. (Par défaut : %s)", -- AI 🤖
        ["koKR"] = "순찰 경로를 그리는 두께입니다. (기본값: %s)", -- AI 🤖
        ["ptBR"] = "Espessura com que as rotas de patrulha são desenhadas. (Padrão: %s)", -- AI 🤖
        ["ruRU"] = "Толщина линий маршрутов (по умолчанию: %s)",
        ["zhCN"] = "巡逻路线的绘制宽度（默认：%s）", -- AI 🤖
        ["zhTW"] = "巡邏路線的繪製寬度（預設值：%s）", -- AI 🤖
    },
    ["Line opacity"] = {
        ["enUS"] = true,
        ["deDE"] = "Linien-Deckkraft", -- AI 🤖
        ["esES"] = "Opacidad de línea", -- AI 🤖
        ["esMX"] = "Opacidad de línea", -- AI 🤖
        ["frFR"] = "Opacité des lignes", -- AI 🤖
        ["koKR"] = "선 불투명도", -- AI 🤖
        ["ptBR"] = "Opacidade da linha", -- AI 🤖
        ["ruRU"] = "Непрозрачность линий", -- AI 🤖
        ["zhCN"] = "线条不透明度", -- AI 🤖
        ["zhTW"] = "線條不透明度", -- AI 🤖
    },
    ["Scales the opacity of every patrol path, on top of the opacity of its color. (Default: %s)"] = {
        ["enUS"] = true,
        ["deDE"] = "Skaliert die Deckkraft aller Patrouillenwege, zusätzlich zur Deckkraft ihrer Farbe. (Standard: %s)", -- AI 🤖
        ["esES"] = "Escala la opacidad de todas las rutas de patrulla, además de la opacidad de su color. (Predeterminado: %s)", -- AI 🤖
        ["esMX"] = "Escala la opacidad de todas las rutas de patrulla, además de la opacidad de su color. (Predeterminado: %s)", -- AI 🤖
        ["frFR"] = "Ajuste l'opacité de tous les trajets de patrouille, en plus de l'opacité de leur couleur. (Par défaut : %s)", -- AI 🤖
        ["koKR"] = "색상 자체의 불투명도에 더해 모든 순찰 경로의 불투명도를 조절합니다. (기본값: %s)", -- AI 🤖
        ["ptBR"] = "Ajusta a opacidade de todas as rotas de patrulha, além da opacidade da sua cor. (Padrão: %s)", -- AI 🤖
        ["ruRU"] = "Масштабирует непрозрачность всех линий маршрутов поверх непрозрачности их цвета (по умолчанию: %s)",
        ["zhCN"] = "在颜色本身不透明度的基础上缩放所有巡逻路线的不透明度（默认：%s）", -- AI 🤖
        ["zhTW"] = "在顏色本身不透明度的基礎上縮放所有巡邏路線的不透明度（預設值：%s）", -- AI 🤖
    },
    ["Patrol color"] = {
        ["enUS"] = true,
        ["deDE"] = "Patrouillenfarbe", -- AI 🤖
        ["esES"] = "Color de patrulla", -- AI 🤖
        ["esMX"] = "Color de patrulla", -- AI 🤖
        ["frFR"] = "Couleur des patrouilles", -- AI 🤖
        ["koKR"] = "순찰 색상", -- AI 🤖
        ["ptBR"] = "Cor de patrulha", -- AI 🤖
        ["ruRU"] = "Цвет линий",
        ["zhCN"] = "巡逻颜色", -- AI 🤖
        ["zhTW"] = "巡邏顏色", -- AI 🤖
    },
    ["Color of patrol paths."] = {
        ["enUS"] = true,
        ["deDE"] = "Farbe der Patrouillenwege.", -- AI 🤖
        ["esES"] = "Color de las rutas de patrulla.", -- AI 🤖
        ["esMX"] = "Color de las rutas de patrulla.", -- AI 🤖
        ["frFR"] = "Couleur des trajets de patrouille.", -- AI 🤖
        ["koKR"] = "순찰 경로의 색상입니다.", -- AI 🤖
        ["ptBR"] = "Cor das rotas de patrulha.", -- AI 🤖
        ["ruRU"] = "Цвет линий маршрутов",
        ["zhCN"] = "巡逻路线的颜色。", -- AI 🤖
        ["zhTW"] = "巡邏路線的顏色。", -- AI 🤖
    },
    ["Hostile patrol color"] = {
        ["enUS"] = true,
        ["deDE"] = "Farbe feindlicher Patrouillen", -- AI 🤖
        ["esES"] = "Color de patrulla hostil", -- AI 🤖
        ["esMX"] = "Color de patrulla hostil", -- AI 🤖
        ["frFR"] = "Couleur des patrouilles hostiles", -- AI 🤖
        ["koKR"] = "적대적 순찰 색상", -- AI 🤖
        ["ptBR"] = "Cor de patrulha hostil", -- AI 🤖
        ["ruRU"] = "Цвет враждебных",
        ["zhCN"] = "敌对巡逻颜色", -- AI 🤖
        ["zhTW"] = "敵對巡邏顏色", -- AI 🤖
    },
    ["Color of the patrol paths of NPCs you fight, such as quest objectives."] = {
        ["enUS"] = true,
        ["deDE"] = "Farbe der Patrouillenwege von NPCs, die du bekämpfst, etwa Questziele.", -- AI 🤖
        ["esES"] = "Color de las rutas de patrulla de los PNJ contra los que luchas, como los objetivos de misión.", -- AI 🤖
        ["esMX"] = "Color de las rutas de patrulla de los PNJ contra los que luchas, como los objetivos de misión.", -- AI 🤖
        ["frFR"] = "Couleur des trajets de patrouille des PNJ que vous combattez, comme les objectifs de quête.", -- AI 🤖
        ["koKR"] = "퀘스트 목표처럼 싸워야 하는 NPC의 순찰 경로 색상입니다.", -- AI 🤖
        ["ptBR"] = "Cor das rotas de patrulha dos NPCs que você enfrenta, como objetivos de missão.", -- AI 🤖
        ["ruRU"] = "Цвет линий маршрутов NPC, с которыми вы сражаетесь, например, целей заданий",
        ["zhCN"] = "你需要与之战斗的NPC（例如任务目标）的巡逻路线颜色。", -- AI 🤖
        ["zhTW"] = "你需要與之戰鬥的NPC（例如任務目標）的巡邏路線顏色。", -- AI 🤖
    },
    ["Highlight color"] = {
        ["enUS"] = true,
        ["deDE"] = "Hervorhebungsfarbe", -- AI 🤖
        ["esES"] = "Color de resaltado", -- AI 🤖
        ["esMX"] = "Color de resaltado", -- AI 🤖
        ["frFR"] = "Couleur de surbrillance", -- AI 🤖
        ["koKR"] = "강조 색상", -- AI 🤖
        ["ptBR"] = "Cor de destaque", -- AI 🤖
        ["ruRU"] = "Цвет подсветки", -- AI 🤖
        ["zhCN"] = "高亮颜色", -- AI 🤖
        ["zhTW"] = "醒目提示顏色", -- AI 🤖
    },
    ["Color of an NPC's patrol paths while its icon or one of its paths is hovered."] = {
        ["enUS"] = true,
        ["deDE"] = "Farbe der Patrouillenwege eines NPCs, solange der Mauszeiger über seinem Icon oder einem seiner Wege steht.", -- AI 🤖
        ["esES"] = "Color de las rutas de patrulla de un PNJ mientras el cursor está sobre su icono o una de sus rutas.", -- AI 🤖
        ["esMX"] = "Color de las rutas de patrulla de un PNJ mientras el cursor está sobre su icono o una de sus rutas.", -- AI 🤖
        ["frFR"] = "Couleur des trajets de patrouille d'un PNJ pendant le survol de son icône ou de l'un de ses trajets.", -- AI 🤖
        ["koKR"] = "NPC의 아이콘이나 경로 중 하나에 마우스를 올린 동안의 순찰 경로 색상입니다.", -- AI 🤖
        ["ptBR"] = "Cor das rotas de patrulha de um NPC enquanto o cursor está sobre seu ícone ou uma de suas rotas.", -- AI 🤖
        ["ruRU"] = "Цвет линии маршрутов NPC при наведении на его значок или на один из его маршрутов",
        ["zhCN"] = "鼠标悬停在NPC的图标或其任意路线上时，其巡逻路线的颜色。", -- AI 🤖
        ["zhTW"] = "滑鼠懸停在NPC的圖示或其任一路線上時，其巡邏路線的顏色。", -- AI 🤖
    },
    ["Waypoint smoothing"] = {
        ["enUS"] = true,
        ["deDE"] = "Wegpunkt-Glättung", -- AI 🤖
        ["esES"] = "Suavizado de puntos de ruta", -- AI 🤖
        ["esMX"] = "Suavizado de puntos de ruta", -- AI 🤖
        ["frFR"] = "Lissage des points de route", -- AI 🤖
        ["koKR"] = "웨이포인트 부드럽게 하기", -- AI 🤖
        ["ptBR"] = "Suavização de pontos de rota", -- AI 🤖
        ["ruRU"] = "Сглаживание линий",
        ["zhCN"] = "航点平滑", -- AI 🤖
        ["zhTW"] = "航點平滑", -- AI 🤖
    },
    ["Rounds the corners of NPC patrol lines. Higher values round them more; 0 draws sharp corners. (Default: %s)"] = {
        ["enUS"] = true,
        ["deDE"] = "Rundet die Ecken der Patrouillenlinien von NPCs ab. Höhere Werte runden stärker ab; 0 zeichnet spitze Ecken. (Standard: %s)", -- AI 🤖
        ["esES"] = "Redondea las esquinas de las líneas de patrulla de los PNJ. Los valores más altos las redondean más; 0 dibuja esquinas sin redondear. (Predeterminado: %s)", -- AI 🤖
        ["esMX"] = "Redondea las esquinas de las líneas de patrulla de los PNJ. Los valores más altos las redondean más; 0 dibuja esquinas sin redondear. (Predeterminado: %s)", -- AI 🤖
        ["frFR"] = "Arrondit les angles des lignes de patrouille des PNJ. Plus la valeur est élevée, plus ils sont arrondis ; 0 dessine des angles vifs. (Par défaut : %s)", -- AI 🤖
        ["koKR"] = "NPC 순찰 선의 모서리를 둥글게 합니다. 값이 클수록 더 둥글어지며, 0이면 뾰족한 모서리를 그립니다. (기본값: %s)", -- AI 🤖
        ["ptBR"] = "Arredonda os cantos das linhas de patrulha dos NPCs. Valores maiores arredondam mais; 0 desenha cantos vivos. (Padrão: %s)", -- AI 🤖
        ["ruRU"] = "Скругляет углы линий маршрутов NPC. Чем больше значение, тем сильнее скругление; 0 - острые углы (по умолчанию: %s)",
        ["zhCN"] = "使NPC巡逻线条的拐角变圆滑。数值越高越圆滑；0为尖角（默认：%s）", -- AI 🤖
        ["zhTW"] = "使NPC巡邏線條的轉角變圓滑。數值越高越圓滑；0為尖角（預設值：%s）", -- AI 🤖
    },
    ["Enable Map Waypoints"] = {
        ["enUS"] = true,
        ["deDE"] = "Karten-Wegpunkte anzeigen", -- AI 🤖
        ["esES"] = "Activar puntos de ruta en el mapa", -- AI 🤖
        ["esMX"] = "Activar puntos de ruta en el mapa", -- AI 🤖
        ["frFR"] = "Activer les points de route sur la carte", -- AI 🤖
        ["koKR"] = "지도 웨이포인트 활성화", -- AI 🤖
        ["ptBR"] = "Ativar pontos de rota no mapa", -- AI 🤖
        ["ruRU"] = "Линии маршрутов на карте",
        ["zhCN"] = "启用大地图航点", -- AI 🤖
        ["zhTW"] = "啟用大地圖航點", -- AI 🤖
    },
    ["Draws the patrol paths of the NPCs Questie shows on the world map."] = {
        ["enUS"] = true,
        ["deDE"] = "Zeichnet die Patrouillenwege der NPCs, die Questie auf der Weltkarte anzeigt.", -- AI 🤖
        ["esES"] = "Dibuja las rutas de patrulla de los PNJ que Questie muestra en el mapa del mundo.", -- AI 🤖
        ["esMX"] = "Dibuja las rutas de patrulla de los PNJ que Questie muestra en el mapa del mundo.", -- AI 🤖
        ["frFR"] = "Dessine les trajets de patrouille des PNJ que Questie affiche sur la carte du monde.", -- AI 🤖
        ["koKR"] = "Questie가 세계 지도에 표시하는 NPC의 순찰 경로를 그립니다.", -- AI 🤖
        ["ptBR"] = "Desenha as rotas de patrulha dos NPCs que o Questie mostra no mapa-múndi.", -- AI 🤖
        ["ruRU"] = "Рисует линии маршрутов NPC, которых Questie показывает на карте мира",
        ["zhCN"] = "绘制Questie在大地图上显示的NPC巡逻路线。", -- AI 🤖
        ["zhTW"] = "繪製Questie在大地圖上顯示的NPC巡邏路線。", -- AI 🤖
    },
    ["Enable Minimap Waypoints"] = {
        ["enUS"] = true,
        ["deDE"] = "Minimap-Wegpunkte anzeigen", -- AI 🤖
        ["esES"] = "Activar puntos de ruta en el minimapa", -- AI 🤖
        ["esMX"] = "Activar puntos de ruta en el minimapa", -- AI 🤖
        ["frFR"] = "Activer les points de route sur la minicarte", -- AI 🤖
        ["koKR"] = "미니맵 웨이포인트 활성화", -- AI 🤖
        ["ptBR"] = "Ativar pontos de rota no minimapa", -- AI 🤖
        ["ruRU"] = "Линии маршрутов на миникарте",
        ["zhCN"] = "启用小地图航点", -- AI 🤖
        ["zhTW"] = "啟用小地圖航點", -- AI 🤖
    },
    ["Draws the patrol paths of the NPCs Questie shows on the minimap. Minimap icons must be enabled too."] = {
        ["enUS"] = true,
        ["deDE"] = "Zeichnet die Patrouillenwege der NPCs, die Questie auf der Minimap anzeigt. Dafür müssen auch die Minimap-Icons aktiviert sein.", -- AI 🤖
        ["esES"] = "Dibuja las rutas de patrulla de los PNJ que Questie muestra en el minimapa. Los iconos del minimapa también deben estar activados.", -- AI 🤖
        ["esMX"] = "Dibuja las rutas de patrulla de los PNJ que Questie muestra en el minimapa. Los iconos del minimapa también deben estar activados.", -- AI 🤖
        ["frFR"] = "Dessine les trajets de patrouille des PNJ que Questie affiche sur la minicarte. Les icônes de la minicarte doivent aussi être activées.", -- AI 🤖
        ["koKR"] = "Questie가 미니맵에 표시하는 NPC의 순찰 경로를 그립니다. 미니맵 아이콘도 활성화되어 있어야 합니다.", -- AI 🤖
        ["ptBR"] = "Desenha as rotas de patrulha dos NPCs que o Questie mostra no minimapa. Os ícones do minimapa também precisam estar ativados.", -- AI 🤖
        ["ruRU"] = "Рисует линии маршрутов NPC, которых Questie показывает на миникарте. Значки на миникарте тоже должны быть включены",
        ["zhCN"] = "绘制Questie在小地图上显示的NPC巡逻路线。小地图图标也必须启用。", -- AI 🤖
        ["zhTW"] = "繪製Questie在小地圖上顯示的NPC巡邏路線。小地圖圖示也必須啟用。", -- AI 🤖
    },
    ["Appearance"] = {
        ["enUS"] = true,
        ["deDE"] = "Darstellung", -- AI 🤖
        ["esES"] = "Apariencia", -- AI 🤖
        ["esMX"] = "Apariencia", -- AI 🤖
        ["frFR"] = "Apparence", -- AI 🤖
        ["koKR"] = "외형", -- AI 🤖
        ["ptBR"] = "Aparência", -- AI 🤖
        ["ruRU"] = "Внешний вид", -- AI 🤖
        ["zhCN"] = "外观", -- AI 🤖
        ["zhTW"] = "外觀", -- AI 🤖
    },
    ["Advanced Options"] = {
        ["enUS"] = true,
        ["deDE"] = "Erweiterte Optionen", -- AI 🤖
        ["esES"] = "Opciones avanzadas", -- AI 🤖
        ["esMX"] = "Opciones avanzadas", -- AI 🤖
        ["frFR"] = "Options avancées", -- AI 🤖
        ["koKR"] = "고급 옵션", -- AI 🤖
        ["ptBR"] = "Opções avançadas", -- AI 🤖
        ["ruRU"] = "Дополнительные настройки", -- AI 🤖
        ["zhCN"] = "高级选项", -- AI 🤖
        ["zhTW"] = "進階選項", -- AI 🤖
    },
}

for k, v in pairs(mapOptionsLocales) do
    l10n.translations[k] = v
end
