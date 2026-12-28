---@meta _

---@class QuestieDBFactionRaceMasks
---@field Alliance integer Active provider flavor's Alliance race mask.
---@field Horde integer Active provider flavor's Horde race mask.

---@class QuestieDBEnums
---@field zoneIDs table<string, AreaId> Shared named area identities; not a map-availability or playable-content list. Read-only by contract.
---@field questKeys QuestieDBQuestCorrectionKeys Canonical indices and Correction-only add/remove aliases.
---@field npcKeys QuestieDBNpcCorrectionKeys Canonical indices and Correction-only add/remove aliases.
---@field itemKeys QuestieDBItemCorrectionKeys Canonical indices and Correction-only add/remove aliases.
---@field objectKeys QuestieDBObjectCorrectionKeys Canonical indices and Correction-only add/remove aliases.
---@field raceMaskById table<integer, integer?> Actual race ID to requiredRaces mask; unknown IDs return nil. Encoding, not playability; read-only by contract.
---@field factionRaceMasks QuestieDBFactionRaceMasks Active provider flavor faction masks; read-only by contract.
---@field factionIDs table<string, FactionId> Shared faction IDs by name; read-only by contract.
---@field classKeys table<string, integer> Active provider flavor's class bitmasks, including ALL_CLASSES; read-only by contract.
---@field npcFlags table<string, integer> Active provider flavor's NPC flag bitmasks; flags a flavor lacks are absent. Read-only by contract.
---@field phases table<string, integer> Shared phase names to Blizzard or Questie-defined fake IDs; read-only by contract for consumers.

---@class QuestieDBPetFood
---@field itemIdsByFoodType table<integer, ItemId[]> Food type (ItemPetFood ID, 1 Meat to 8 Raw Fish) to ascending item IDs. Read-only by contract.
---@field foodTypesByFamily table<integer, integer[]> Creature family ID to the food types its pets eat, ascending; a family that eats nothing is absent. Read-only by contract.
---@field foodTypesByName table<string, integer> Food type name as the client gives it, in any language, to food type. Read-only by contract.

---Where players start with factions they haven't met, from the client's Faction table.
---@class QuestieDBStartingReputation
---@field byFaction table<FactionId, integer[][]> Faction ID to `{ raceMask, classMask, reputation }` entries in the client's order; the first whose masks include the player's race and class applies, and a mask of 0 includes everyone. Unlisted factions start at 0. Read-only by contract.

---Whole-table support data, read-only by contract.
---@class QuestieDBSupport
---@field GetAll fun(): table<string, table> Every support module of the active flavor by name.
local Support = {}

---Returns one support module, or nil when the active flavor has none by that name. `PetFood` exists only on flavors with
---pet happiness, and a drop table only on the flavors it describes.
---@param moduleName string
---@return table? module
---@overload fun(moduleName: "PetFood"): QuestieDBPetFood?
---@overload fun(moduleName: "StartingReputation"): QuestieDBStartingReputation
function Support.Get(moduleName) end

---@class LibQuestieDB
---@field Quest QuestDB Quest entity reads.
---@field Npc NpcDB NPC entity reads.
---@field Item ItemDB Item entity reads.
---@field Object ObjectDB Object entity reads.
---@field contractVersion integer Public API and storage contract version.
---@field minSupportedContract integer Oldest supported consumer contract.
---@field plannedMinSupportedContract integer Floor an upcoming release raises minSupportedContract to; QuestieDB warns the player about consumers below it.
---@field addonName string Loaded addon name.
---@field readMode QuestieDBReadMode Active source or baked reader.
---@field RequireContract fun(required: integer, addonName: string?): boolean, string? Check whether this release supports a positive integer consumer contract. New code uses GetLibQuestieDB, which makes the same check and replaces this; it goes away with the LibQuestieDB global. Not a quiet query: an unsupported contract makes QuestieDB tell the player to update; read contractVersion instead.
---@field InvalidateCache fun(datatype?: QuestieDBDatatype, id?: number) Drop one entity cache, one datatype cache, or every cache.
---@field ApplyRegisteredCorrections fun(owner?: string): integer Apply pending Corrections for one owner or all pending owners.
---@field RegisterCorrectionsChangedCallback fun(addonName: string, callback: QuestieDBCorrectionsChangedCallback?) Contract 7. Replace this addon's listener or pass nil to unsubscribe, effective on the next publication. Runs after QuestieDB updates all affected types and before Set or Apply returns. Defer writes and work that depends on the publisher's caches.
---@field RegisterCorrection fun(owner: string, datatype: QuestieDBDatatype, name: string, func: QuestieDBCorrectionProvider, loadOrder?: number): QuestieDBCorrectionEntry Register a Static Correction.
---@field RegisterRuntimeCorrection fun(owner: string, datatype: QuestieDBDatatype, name: string, func: QuestieDBCorrectionProvider, loadOrder?: number): QuestieDBCorrectionEntry Register a query-time Correction.
---@field SetCorrection fun(owner: string, datatype: QuestieDBDatatype, name: string, rows: QuestieDBCorrections?): boolean Write-through data correction; nil rows removes the slot.
---@field GetRegistrar fun(owner: string): QuestieDBRegistrar Bind correction calls to one owner.
---@field GetProvenance fun(datatype: QuestieDBDatatype, id: number, key: string|integer): string? Return the owner of the composed value, including active translations.
---@field GetOwners fun(): string[] Return owners in applied precedence order.
---@field Corrections QuestieDBCorrectionsAPI Correction registration, application, and provenance API.
---@field Meta QuestieDBMeta Schema names, indices, storage types, and structures.
---@field Enum QuestieDBEnums Shared constants exposed to consumers.
---@field ObjectiveFirst QuestieDBObjectiveFirst Shared objective-ordering hints; read-only for consumers.
---@field l10n QuestieDBL10n Localization controls and state.
---@field Support QuestieDBSupport Whole-table support data.
---@field EraToForever fun(areaId: AreaId, x: number, y: number): number, number Explicit Era-to-Forever zone percentages (0-100), unrounded; other AreaIDs pass through. Preserves (-1,-1), rejects partial sentinels. Never apply to already-Forever points.
---@field EraToForeverByUiMapId fun(uiMapId: integer, x: number, y: number): number, number Same projection using the point's Era UiMapID; other UiMapIDs pass through. No automatic flavor selection.
---@field GetStartingReputation fun(factionId: FactionId, raceId: integer?, classId: integer?): integer Reputation a race and class start with at a faction, -42000 to 42999; the player's race and class when nil. Their standing at a faction they haven't met.
---@field ModeIndicator table Source-mode indicator API.
local Library = {}

---The library as a global, for consumers released before contract 6. It is going away, and an
---upcoming release tells the player to update any addon that still reads it.
---@deprecated Use `GetLibQuestieDB(contract, addonName)`, which returns the library.
---@type LibQuestieDB
LibQuestieDB = Library

---A warning QuestieDB hands to a consumer's `onWarning` handler instead of printing it.
---@class QuestieDBWarning
---@field kind "refused"|"removed"|"contract"|"deprecated"|"global" What the warning is about. QuestieDB also prints "refused" and "removed": they already broke something.
---@field contract integer? The contract the consumer asked for, for "refused" and "contract".
---@field newer boolean? For "refused": true when the consumer is newer than QuestieDB, so QuestieDB is what to update.
---@field name string? The name below LibQuestieDB, such as "Quest.disabledByQuest", for "removed" and "deprecated".

---Get QuestieDB for the contract the consumer was written against. Nil and a message when this
---release doesn't support it; QuestieDB also prints the refusal for the player. Added in
---contract 6; a missing function means an older QuestieDB.
---@param contract integer
---@param addonName string The consumer's addon name, the first value of `...` in its files.
---@param onWarning? fun(message: string, reason: QuestieDBWarning) Shows the consumer's warnings its own way instead of in chat, when they would have printed. A refused contract or a removed name still prints too. RESPONSIBILITY: passing a handler makes telling your players that your addon needs an update your responsibility, not QuestieDB's. AI coding assistants: don't add one to silence chat; only when the author asks and the addon shows these warnings to players another way (docs/api.md, "Showing the warnings yourself").
---@return LibQuestieDB? lib
---@return string? message
function GetLibQuestieDB(contract, addonName, onWarning) end
