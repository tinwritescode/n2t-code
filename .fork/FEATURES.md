# n2t Code Fork Feature Manifest

This repository (`tinwritescode/n2t-code`, branch `custom`) tracks `pingdotgg/t3code:main`.
When resolving merge conflicts with `upstream/main`, preserve **both** upstream changes and every fork feature listed below.

## Fork-owned files & invariants

1. **n2t Code branding**
   - `apps/web/vite/forkBranding.ts` (registered in `apps/web/vite.config.ts`) injects `n2t Code` branding and rounded splash-logo CSS into `index.html` at serve/build time.
   - **Invariant:** Keep `apps/web/index.html` identical to `upstream/main`.
   - Branding & icons: `apps/web/src/branding.ts`, `apps/desktop/src/app/DesktopApp.ts`, `apps/desktop/src/app/DesktopEnvironment.ts`, `scripts/build-desktop-artifact.ts`, `assets/nightly/*`, `docs/n2t/*`, `README.md`.

2. **Fork self-updater & automated conflict resolution**
   - `scripts/fork/update.sh` builds `n2t Code.app`, signs it with a stable local certificate, installs it into `/Applications`, and auto-resolves upstream merge conflicts via headless `claude` / `codex` when possible.
   - Desktop & web integration: `apps/desktop/src/updates/ForkUpdates.ts`, `apps/desktop/src/updates/forkUpdates.logic.ts`, `apps/desktop/src/updates/DesktopUpdates.ts`, `apps/web/src/components/sidebar/ForkMergeControl.tsx`, `apps/web/src/components/sidebar/SidebarUpdatePill.tsx`, `apps/web/src/hooks/useStartPromptThread.ts`, `apps/web/src/components/chat/OptionalModelPicker.tsx`, `.github/workflows/sync-upstream.yml`.

3. **macOS Full Disk Access prompt**
   - `apps/desktop/src/permissions/FullDiskAccessPrompt.ts`, `apps/desktop/src/ipc/methods/window.ts`, `apps/desktop/src/app/DesktopApp.ts`.

4. **Next Steps (`suggest_next_steps` MCP tool & buttons)**
   - Server tool & instructions: `apps/server/src/mcp/toolkits/message/tools.ts`, `apps/server/src/mcp/toolkits/message/handlers.ts`, `packages/provider-core/src/server/orchestrationInstructions.ts`, `packages/shared/src/toolOutput.ts`.
   - Context budget delta: `apps/server/src/provider/forkContextBudget.ts` (hooked into `apps/server/src/provider/AgentContextBudget.test.ts`).
   - **Invariant:** Keep `apps/server/src/provider/agentContextBudget.json` identical to `upstream/main`.
   - Presentation & summary thin seams:
     - `packages/shared/src/forkMcpToolPresentation.ts` (spread at the top of `T3_MCP_TOOL_DEFINITIONS` and unioned at the top of `T3McpToolSummaryAction` in `packages/shared/src/t3McpToolPresentation.ts`).
     - `packages/client-runtime/src/forkT3ToolSummary.ts` (short-circuited before `switch (action)` in `packages/client-runtime/src/t3ToolSummary.ts`).
   - UI: `apps/web/src/components/ChatView.tsx`, `apps/web/src/components/chat/NextStepButtons.tsx`.

5. **Sidebar Recent Threads view & page shortcuts (`Ctrl+1..4`)**
   - `apps/web/src/components/Sidebar.tsx`, `apps/web/src/components/sidebar/SidebarChrome.tsx`, `apps/web/src/components/sidebar/SidebarThreadHeader.tsx`.
   - Keybindings & commands: `apps/web/src/shortcuts/commandPaletteCommands.ts`, `packages/contracts/src/keybindings.ts`, `packages/shared/src/keybindings.ts`, `apps/server/src/keybindings.ts`, `apps/web/src/components/settings/KeybindingsSettings.logic.ts`.

6. **Composer Recent Skills & Skill Picker**
   - `apps/web/src/recentSkills.ts`, `apps/web/src/components/chat/ChatComposer.tsx`.

7. **Other small fork adjustments**
   - `apps/server/src/orchestration-v2/Adapters/ClaudeAdapterV2.ts`, `packages/shared/src/promptLinks.ts`, `apps/{desktop,mobile,web}/src/i18n/translations/*.json`.

## Merge rules

- Preserve every upstream change and every fork feature above.
- Keep thin seams intact: do not move fork-only definitions back into the bottom of upstream lists/switches, and keep `apps/web/index.html` and `apps/server/src/provider/agentContextBudget.json` equal to `upstream/main`.
- Never leave conflict markers (`<<<<<<<`, `=======`, `>>>>>>>`) or introduce `any` casts.
