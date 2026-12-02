import { isProviderSkillUserInvocable } from "@t3tools/client-runtime/providerSkills";
import type { ServerProviderSkill } from "@t3tools/contracts";
import { matchInlineSkills } from "@t3tools/shared/inlineSkills";
import * as Schema from "effect/Schema";

import {
  readLocalStorageValue,
  useLocalStorage,
  writeLocalStorageValue,
} from "./hooks/useLocalStorage";

export const RECENT_SKILLS_STORAGE_KEY = "t3code:recent-skills:v1";
const RecentSkillNames = Schema.Array(Schema.String);
const MAX_RECENT_SKILLS = 5;
const NO_RECENT_SKILLS: readonly string[] = [];
const PINNED_SKILLS = ["grill-me", "full-send", "full-stop"];

export function recordRecentSkills(prompt: string, skills: readonly ServerProviderSkill[]) {
  const used = [...matchInlineSkills(prompt, skills)].map((match) => match.skill.name);
  if (used.length === 0) return;
  writeLocalStorageValue(
    RECENT_SKILLS_STORAGE_KEY,
    (recent) => [...new Set([...used, ...recent])].slice(0, MAX_RECENT_SKILLS),
    NO_RECENT_SKILLS,
    RecentSkillNames,
  );
}

export const readRecentSkillNames = () =>
  readLocalStorageValue(RECENT_SKILLS_STORAGE_KEY, NO_RECENT_SKILLS, RecentSkillNames);

export const useRecentSkillNames = () =>
  useLocalStorage(RECENT_SKILLS_STORAGE_KEY, NO_RECENT_SKILLS, RecentSkillNames)[0];

/** Pinned skills, then recent ones, to offer as one-click chips above the composer. */
export function suggestRecentSkills(
  recentNames: readonly string[],
  skills: readonly ServerProviderSkill[],
  prompt: string,
): ServerProviderSkill[] {
  const inPrompt = new Set([...matchInlineSkills(prompt, skills)].map((match) => match.skill.name));
  return [...new Set([...PINNED_SKILLS, ...recentNames])]
    .flatMap((name) => {
      const skill = skills.find((candidate) => candidate.name === name);
      return skill && isProviderSkillUserInvocable(skill) && !inPrompt.has(name) ? [skill] : [];
    })
    .slice(0, MAX_RECENT_SKILLS);
}
