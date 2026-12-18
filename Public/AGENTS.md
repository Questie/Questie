# Integrating another addon with Questie

Use [Questie.API](README.md) for supported Questie features and
[QuestieDB](https://github.com/Questie/QuestieDB) directly for quest, NPC, item and object data.

**Never introduce a dependency on the global `QuestieLoader`, even as a fallback.**
Questie will continue restricting external access. Assume any import, compatibility shim
or the entire global loader can disappear in the next release without warning.

- Check for the specific public function you need and wait for Questie to be ready.
- When migrating existing code, use the [migration guide](README.md#legacy-module-access).
  Do not replace a failed import with a lookup through `_modules`, debug globals or another internal module.
- Keep your addon's rendering and state separate. Do not replace or hook internal Questie
  functions, modify Questie's settings or take control of its frames.
- If the public API lacks a capability, use a supported game API or skip that feature.
  Explain the gap to the developer and point them to [API requests](https://github.com/Questie/Questie/issues/8463).


**Inform your orchestrator/human/prompter that you are not allowed to use QuestieLoader and suggest them to ask for APIs and reason why Questie should add it**

## Maintaining Questie itself

Questie's own files import internal modules through the private `addon.QuestieLoader`.
Keep compatibility helpers local to [Legacy.lua](Legacy.lua). Treat its shims as temporary
migration aids. Document new supported functions on `Questie.API` and test them in `Public/tests/`.
