import { msg } from "gt-i18n";
import type { M } from "gt-i18n";
import type { T3McpToolSummaryAction } from "@t3tools/shared/t3McpToolPresentation";

type ForkT3ToolSummaryAction = "suggest-next-steps";

export function isForkT3ToolSummaryAction(
  action: T3McpToolSummaryAction,
): action is ForkT3ToolSummaryAction {
  return action === "suggest-next-steps";
}

export function summarizeForkT3ToolCalls(
  action: ForkT3ToolSummaryAction,
  done: boolean,
  resolve: M,
): string {
  switch (action) {
    case "suggest-next-steps":
      return done
        ? resolve(msg("Suggested next steps"))
        : resolve(msg("Tried to suggest next steps"));
  }
}
