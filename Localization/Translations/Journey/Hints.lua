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
    ["Here you find the quests of your current zone."] = {
        ["enUS"] = true,
        ["deDE"] = "Hier findest du die Quests deiner aktuellen Zone.", -- AI 🤖
        ["esES"] = "Aquí encuentras las misiones de tu zona actual.", -- AI 🤖
        ["esMX"] = "Aquí encuentras las misiones de tu zona actual.", -- AI 🤖
        ["frFR"] = "Ici, tu trouves les quêtes de ta zone actuelle.", -- AI 🤖
        ["koKR"] = "여기에서 현재 지역의 퀘스트를 확인할 수 있습니다.", -- AI 🤖
        ["ptBR"] = "Aqui você encontra as missões da sua zona atual.", -- AI 🤖
        ["ruRU"] = "Здесь вы найдёте задания текущей зоны.", -- AI 🤖
        ["zhCN"] = "在这里可以找到当前区域的任务。", -- AI 🤖
        ["zhTW"] = "在這裡可以找到目前區域的任務。", -- AI 🤖
    },
    ["Click + to start a new tab and browse all quest categories."] = {
        ["enUS"] = true,
        ["deDE"] = "Klicke auf +, um einen neuen Tab zu öffnen und alle Quest-Kategorien zu durchsuchen.", -- AI 🤖
        ["esES"] = "Haz clic en + para abrir una pestaña nueva y explorar todas las categorías de misiones.", -- AI 🤖
        ["esMX"] = "Haz clic en + para abrir una pestaña nueva y explorar todas las categorías de misiones.", -- AI 🤖
        ["frFR"] = "Clique sur + pour ouvrir un nouvel onglet et parcourir toutes les catégories de quêtes.", -- AI 🤖
        ["koKR"] = "+를 클릭해 새 탭을 열고 모든 퀘스트 분류를 둘러보세요.", -- AI 🤖
        ["ptBR"] = "Clique em + para abrir uma nova aba e explorar todas as categorias de missões.", -- AI 🤖
        ["ruRU"] = "Нажмите +, чтобы открыть новую вкладку и просмотреть все категории заданий.", -- AI 🤖
        ["zhCN"] = "点击 + 新建标签页，浏览所有任务分类。", -- AI 🤖
        ["zhTW"] = "點擊 + 開啟新分頁，瀏覽所有任務分類。", -- AI 🤖
    },
    ["The Journey has been rebuilt! Click this button to take a look."] = {
        ["enUS"] = true,
        ["deDE"] = "Die Reise wurde komplett neu gebaut! Klicke auf diesen Button, um sie dir anzusehen.", -- AI 🤖
        ["esES"] = "¡El Viaje se ha reconstruido! Haz clic en este botón para echarle un vistazo.", -- AI 🤖
        ["esMX"] = "¡El Viaje se ha reconstruido! Haz clic en este botón para echarle un vistazo.", -- AI 🤖
        ["frFR"] = "Le Voyage a été entièrement refait ! Clique sur ce bouton pour y jeter un œil.", -- AI 🤖
        ["koKR"] = "여정이 새롭게 바뀌었습니다! 이 버튼을 클릭해 확인해 보세요.", -- AI 🤖
        ["ptBR"] = "A Viagem foi reconstruída! Clique neste botão para dar uma olhada.", -- AI 🤖
        ["ruRU"] = "Путешествие полностью переработано! Нажмите на эту кнопку, чтобы посмотреть.", -- AI 🤖
        ["zhCN"] = "旅程已全面重做！点击此按钮来看看吧。", -- AI 🤖
        ["zhTW"] = "冒險日記已全面重製！點擊此按鈕來看看吧。", -- AI 🤖
    },
    ["Pick a category, like Dungeons, to list the places in it."] = {
        ["enUS"] = true,
        ["deDE"] = "Wähle eine Kategorie, z. B. Dungeons, um die Orte darin aufzulisten.", -- AI 🤖
        ["esES"] = "Elige una categoría, como Mazmorras, para ver los lugares que contiene.", -- AI 🤖
        ["esMX"] = "Elige una categoría, como Calabozos, para ver los lugares que contiene.", -- AI 🤖
        ["frFR"] = "Choisis une catégorie, comme Donjons, pour lister les lieux qu'elle contient.", -- AI 🤖
        ["koKR"] = "던전 같은 분류를 고르면 그 안의 장소가 목록으로 표시됩니다.", -- AI 🤖
        ["ptBR"] = "Escolha uma categoria, como Masmorras, para listar os lugares dela.", -- AI 🤖
        ["ruRU"] = "Выберите категорию, например «Подземелья», чтобы увидеть список её мест.", -- AI 🤖
        ["zhCN"] = "选择一个分类（如地下城），即可列出其中的地点。", -- AI 🤖
        ["zhTW"] = "選擇一個分類（如地城），即可列出其中的地點。", -- AI 🤖
    },
    ["Choose a dungeon to see its quests. The numbers show quests that suit your level and those in your log."] = {
        ["enUS"] = true,
        ["deDE"] = "Wähle einen Dungeon, um seine Quests zu sehen. Die Zahlen zeigen Quests, die zu deiner Stufe passen, und die in deinem Questlog.", -- AI 🤖
        ["esES"] = "Elige una mazmorra para ver sus misiones. Los números muestran las misiones adecuadas para tu nivel y las de tu registro.", -- AI 🤖
        ["esMX"] = "Elige una mazmorra para ver sus misiones. Los números muestran las misiones adecuadas para tu nivel y las de tu registro.", -- AI 🤖
        ["frFR"] = "Choisis un donjon pour voir ses quêtes. Les nombres indiquent les quêtes adaptées à ton niveau et celles de ton journal.", -- AI 🤖
        ["koKR"] = "던전을 선택하면 해당 퀘스트를 볼 수 있습니다. 숫자는 내 레벨에 맞는 퀘스트와 퀘스트 목록에 있는 퀘스트를 나타냅니다.", -- AI 🤖
        ["ptBR"] = "Escolha uma masmorra para ver suas missões. Os números mostram as missões adequadas ao seu nível e as do seu diário.", -- AI 🤖
        ["ruRU"] = "Выберите подземелье, чтобы увидеть его задания. Числа показывают задания, подходящие вашему уровню, и задания в журнале.", -- AI 🤖
        ["zhCN"] = "选择一个地下城即可查看其任务。数字表示适合你等级的任务和任务日志中的任务。", -- AI 🤖
        ["zhTW"] = "選擇一個地城即可查看其任務。數字代表適合你等級的任務和任務日誌中的任務。", -- AI 🤖
    },
    ["Search quests, NPCs, objects and items by name or ID."] = {
        ["enUS"] = true,
        ["deDE"] = "Suche Quests, NPCs, Objekte und Gegenstände nach Name oder ID.", -- AI 🤖
        ["esES"] = "Busca misiones, PNJ, objetos y artículos por nombre o ID.", -- AI 🤖
        ["esMX"] = "Busca misiones, PNJ, objetos y artículos por nombre o ID.", -- AI 🤖
        ["frFR"] = "Recherche des quêtes, PNJ, objets et articles par nom ou ID.", -- AI 🤖
        ["koKR"] = "이름이나 ID로 퀘스트, NPC, 오브젝트, 아이템을 검색하세요.", -- AI 🤖
        ["ptBR"] = "Procure missões, NPCs, objetos e itens por nome ou ID.", -- AI 🤖
        ["ruRU"] = "Ищите задания, NPC, объекты и предметы по названию или ID.", -- AI 🤖
        ["zhCN"] = "按名称或 ID 搜索任务、NPC、物体和物品。", -- AI 🤖
        ["zhTW"] = "依名稱或 ID 搜尋任務、NPC、物件和物品。", -- AI 🤖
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
    ["Open Questie's options from here."] = {
        ["enUS"] = true,
        ["deDE"] = "Öffne von hier aus die Questie-Einstellungen.", -- AI 🤖
        ["esES"] = "Abre las opciones de Questie desde aquí.", -- AI 🤖
        ["esMX"] = "Abre las opciones de Questie desde aquí.", -- AI 🤖
        ["frFR"] = "Ouvre les options de Questie depuis ici.", -- AI 🤖
        ["koKR"] = "여기에서 Questie 설정을 열 수 있습니다.", -- AI 🤖
        ["ptBR"] = "Abra as opções do Questie por aqui.", -- AI 🤖
        ["ruRU"] = "Отсюда можно открыть настройки Questie.", -- AI 🤖
        ["zhCN"] = "从这里打开 Questie 设置。", -- AI 🤖
        ["zhTW"] = "從這裡開啟 Questie 設定。", -- AI 🤖
    },
}

for k, v in pairs(hintsLocales) do
    l10n.translations[k] = v
end
