import type { SystemSettingsPane } from "@t3tools/contracts";
import * as Effect from "effect/Effect";
import * as FileSystem from "effect/FileSystem";
import * as Electron from "electron";
import { msg } from "gt-i18n";

import * as DesktopEnvironment from "../app/DesktopEnvironment.ts";
import * as ElectronDialog from "../electron/ElectronDialog.ts";
import * as ElectronShell from "../electron/ElectronShell.ts";
import { m } from "../i18n/messages.ts";
import { safariPermissionCheck } from "../preview/BrowserImport/SafariPermission.ts";
import * as MacPermissions from "./MacPermissions.ts";

/** Opens the System Settings pane with the drag-the-app helper beside it. */
export const openSystemSettingsWithHelper = Effect.fn("desktop.permissions.openSystemSettings")(
  function* (pane: SystemSettingsPane, owner: Electron.BrowserWindow | null) {
    const shell = yield* ElectronShell.ElectronShell;
    const environment = yield* DesktopEnvironment.DesktopEnvironment;
    if (environment.platform !== "darwin") return false;
    const opened = yield* shell.openSystemSettings(pane);
    if (opened && environment.isPackaged) {
      const permissions = yield* MacPermissions.MacPermissions;
      yield* permissions.showHelper(pane, owner, yield* safariPermissionCheck);
    }
    return opened;
  },
);

/** Asks once, on the first launch of a packaged Mac app, for Full Disk Access. */
export const askForFullDiskAccessOnFirstLaunch = Effect.gen(function* () {
  const environment = yield* DesktopEnvironment.DesktopEnvironment;
  if (environment.platform !== "darwin" || !environment.isPackaged) return;
  const fs = yield* FileSystem.FileSystem;
  const marker = environment.path.join(environment.stateDir, "full-disk-access-first-launch");
  if (yield* fs.exists(marker)) return;
  // Mark first so it never asks again; Settings > Integrations stays the way to grant it later.
  yield* fs.writeFileString(marker, "");
  const isGranted = yield* safariPermissionCheck;
  if (yield* Effect.promise(isGranted)) return;
  const owner = Electron.BrowserWindow.getFocusedWindow();
  const { response } = yield* (yield* ElectronDialog.ElectronDialog).showMessageBox(
    {
      type: "info",
      message: m(msg("Allow Full Disk Access?")),
      detail: m(
        msg(
          "Agents in T3 Code can then read and edit files in protected folders such as Desktop, Documents, and Downloads. You can change this later in System Settings.",
        ),
      ),
      buttons: [m(msg("Open System Settings")), m(msg("Not now"))],
      defaultId: 0,
      cancelId: 1,
    },
    owner ?? undefined,
  );
  if (response === 0) yield* openSystemSettingsWithHelper("full-disk-access", owner);
}).pipe(
  Effect.catchCause((cause) => Effect.logWarning("Could not ask for Full Disk Access", cause)),
  Effect.withSpan("desktop.permissions.askForFullDiskAccessOnFirstLaunch"),
);
