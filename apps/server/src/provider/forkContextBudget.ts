export const FORK_ALWAYS_LOAD_TOOLS: ReadonlyArray<
  readonly [string, { readonly "anthropic/alwaysLoad": true }]
> = [["suggest_next_steps", { "anthropic/alwaysLoad": true }]];

// Byte delta added by fork-only orchestration instructions and suggest_next_steps MCP tool.
// Keeping this separate lets agentContextBudget.json stay identical to upstream.
export const FORK_CONTEXT_BUDGET_DELTA = {
  claudeSystemAppendBytes: 430,
  codexAdditionalContextBytes: 428,
  mcpToolListJsonBytes: 908,
} as const;

export function withForkContextBudget<
  T extends {
    readonly claudeSystemAppendBytes: number;
    readonly codexAdditionalContextBytes: number;
    readonly mcpToolListJsonBytes: number;
  },
>(
  upstreamBudget: T,
): {
  claudeSystemAppendBytes: number;
  codexAdditionalContextBytes: number;
  mcpToolListJsonBytes: number;
} {
  return {
    claudeSystemAppendBytes:
      upstreamBudget.claudeSystemAppendBytes + FORK_CONTEXT_BUDGET_DELTA.claudeSystemAppendBytes,
    codexAdditionalContextBytes:
      upstreamBudget.codexAdditionalContextBytes +
      FORK_CONTEXT_BUDGET_DELTA.codexAdditionalContextBytes,
    mcpToolListJsonBytes:
      upstreamBudget.mcpToolListJsonBytes + FORK_CONTEXT_BUDGET_DELTA.mcpToolListJsonBytes,
  };
}
