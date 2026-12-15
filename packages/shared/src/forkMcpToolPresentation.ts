export type ForkMcpToolSummaryAction = "suggest-next-steps";

export const FORK_MCP_TOOL_DEFINITIONS = {
  suggest_next_steps: {
    displayName: "Suggest next steps",
    labels: ["Suggest", "Suggesting", "Suggested", "next steps"] as const,
    icon: "t3-code" as const,
    summaryAction: "suggest-next-steps" as const,
  },
};
