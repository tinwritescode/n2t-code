import type { ServerProviderSkill } from "@t3tools/contracts";
import { afterEach, describe, expect, it } from "vite-plus/test";

import { removeLocalStorageItem } from "./hooks/useLocalStorage";
import {
  readRecentSkillNames,
  RECENT_SKILLS_STORAGE_KEY,
  recordRecentSkills,
  suggestRecentSkills,
} from "./recentSkills";

const skill = (name: string, extra: Partial<ServerProviderSkill> = {}): ServerProviderSkill => ({
  name,
  path: `/skills/${name}/SKILL.md`,
  enabled: true,
  ...extra,
});

const skills = ["a", "b", "c", "d", "e", "f"].map((name) => skill(name));

afterEach(() => removeLocalStorageItem(RECENT_SKILLS_STORAGE_KEY));

describe("recordRecentSkills", () => {
  it("keeps the skills of each sent prompt, newest first, without repeats, up to five", () => {
    recordRecentSkills("$a $b do it", skills);
    recordRecentSkills("$c $d $e", skills);
    recordRecentSkills("$f then $a again", skills);

    expect(readRecentSkillNames()).toEqual(["f", "a", "c", "d", "e"]);
  });

  it("ignores prompts without a known skill", () => {
    recordRecentSkills("$a", skills);
    recordRecentSkills("costs $5, $unknown", skills);

    expect(readRecentSkillNames()).toEqual(["a"]);
  });
});

describe("suggestRecentSkills", () => {
  const recent = ["c", "gone", "a", "b"];

  it("offers recent skills the provider still has, in recent order", () => {
    expect(suggestRecentSkills(recent, skills, "").map((s) => s.name)).toEqual(["c", "a", "b"]);
  });

  it("drops skills already in the prompt and keeps offering while it holds only skills", () => {
    expect(suggestRecentSkills(recent, skills, "$c ").map((s) => s.name)).toEqual(["a", "b"]);
  });

  it("keeps offering while the user writes text", () => {
    expect(suggestRecentSkills(recent, skills, "$c fix the bug").map((s) => s.name)).toEqual([
      "a",
      "b",
    ]);
  });

  it("offers the pinned skills first, then recent ones, up to five", () => {
    const withPinned = [...skills, ...["full-stop", "grill-me", "full-send"].map((n) => skill(n))];
    expect(
      suggestRecentSkills(["c", "full-send", "a", "b", "d"], withPinned, "").map((s) => s.name),
    ).toEqual(["grill-me", "full-send", "full-stop", "c", "a"]);
  });

  it("skips skills the user cannot invoke", () => {
    const hidden = [
      skill("a", { enabled: false }),
      skill("b", { userInvocable: false }),
      skill("c"),
    ];
    expect(suggestRecentSkills(recent, hidden, "").map((s) => s.name)).toEqual(["c"]);
  });
});
