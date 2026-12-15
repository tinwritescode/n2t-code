import type { Plugin } from "vite-plus";

const FORK_BOOT_LOGO_CSS = `
      /* The apple-touch icon is full-bleed for iOS to mask; round it like an app icon here. */
      #boot-shell-logo {
        border-radius: 22.5%;
      }
`;

// Injects fork branding into index.html at build/serve time so apps/web/index.html
// stays identical to upstream and never conflicts on splash-screen updates.
export function forkBrandingPlugin(): Plugin {
  return {
    name: "n2t:fork-branding",
    enforce: "post",
    transformIndexHtml(html) {
      const branded = html.replaceAll("T3 Code", "n2t Code");
      if (!branded.includes('id="boot-shell-logo"')) return branded;
      return branded.replace("</style>", `${FORK_BOOT_LOGO_CSS}    </style>`);
    },
  };
}
