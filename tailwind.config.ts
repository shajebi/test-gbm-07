import type { Config } from "tailwindcss";

const config: Config = {
  content: [
    "./pages/**/*.{js,ts,jsx,tsx,mdx}",
    "./components/**/*.{js,ts,jsx,tsx,mdx}",
    "./app/**/*.{js,ts,jsx,tsx,mdx}",
  ],
  theme: {
    extend: {
      colors: {
        bg: {
          base: "#0A0A0A",
          elevated: "#141414",
          subtle: "#1F1F1F",
          invert: "#FAFAFA",
        },
        border: {
          default: "#2A2A2A",
        },
        text: {
          primary: "#FFFFFF",
          secondary: "#A3A3A3",
          muted: "#6B6B6B",
          "invert-primary": "#0A0A0A",
          "invert-secondary": "#525252",
        },
        accent: {
          signal: "#FF1D1D",
          "signal-hover": "#E60000",
        },
        state: {
          success: "#22C55E",
          error: "#EF4444",
        },
      },
      fontFamily: {
        mono: ["var(--font-geist-mono)", "monospace"],
        sans: ["var(--font-geist-sans)", "sans-serif"],
      },
    },
  },
  plugins: [],
};

export default config;
