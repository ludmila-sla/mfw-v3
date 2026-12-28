import type { NextConfig } from "next";

const config: NextConfig = {
  experimental: { serverActions: { bodySizeLimit: "6mb" } },
  transpilePackages: ["@mfw/design-tokens", "@mfw/contracts"],
};

export default config;
