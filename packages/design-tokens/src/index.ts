export const themeNames = ["dark", "light", "sepia"] as const;

export type ThemeName = (typeof themeNames)[number];

export const themeLabels: Record<ThemeName, string> = {
  dark: "Escuro",
  light: "Claro",
  sepia: "Sépia",
};

export type Palette = {
  bg: string;
  surface: string;
  surfaceAlt: string;
  border: string;
  field: string;
  text: string;
  muted: string;
  primary: string;
  onPrimary: string;
  accent: string;
};

export const themes: Record<ThemeName, Palette> = {
  dark: {
    bg: "#08070b",
    surface: "#121016",
    surfaceAlt: "#1c1924",
    border: "#2e2a3a",
    field: "#746c8c",
    text: "#f2eff8",
    muted: "#aaa4ba",
    primary: "#c084fc",
    onPrimary: "#17052a",
    accent: "#f0abfc",
  },
  light: {
    bg: "#f7f6fa",
    surface: "#ffffff",
    surfaceAlt: "#eeebf4",
    border: "#d8d3e3",
    field: "#7d7591",
    text: "#17141f",
    muted: "#554f66",
    primary: "#6b21a8",
    onPrimary: "#ffffff",
    accent: "#86198f",
  },
  sepia: {
    bg: "#f4ecd8",
    surface: "#fbf5e6",
    surfaceAlt: "#e9dfc6",
    border: "#d3c6a5",
    field: "#857450",
    text: "#35291a",
    muted: "#62543c",
    primary: "#6b2d86",
    onPrimary: "#ffffff",
    accent: "#7c2d6b",
  },
};

const cssName = (key: string) => key.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);

export function themeCss(): string {
  return themeNames
    .map((name) => {
      const vars = Object.entries(themes[name])
        .map(([key, value]) => `--${cssName(key)}:${value};`)
        .join("");
      const selector = name === "dark" ? `:root,[data-theme="dark"]` : `[data-theme="${name}"]`;
      return `${selector}{${vars}color-scheme:${name === "dark" ? "dark" : "light"};}`;
    })
    .join("");
}
