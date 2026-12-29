import type { NextConfig } from "next";

const securityHeaders = [
  { key: "x-content-type-options", value: "nosniff" },
  { key: "x-frame-options", value: "DENY" },
  { key: "content-security-policy", value: "frame-ancestors 'none'; object-src 'none'; base-uri 'self'" },
  { key: "referrer-policy", value: "strict-origin-when-cross-origin" },
  { key: "strict-transport-security", value: "max-age=31536000" },
];

const config: NextConfig = {
  async headers() {
    return [{ source: "/:path*", headers: securityHeaders }];
  },
  experimental: { serverActions: { bodySizeLimit: "6mb" } },
  transpilePackages: ["@mfw/design-tokens", "@mfw/contracts"],
};

export default config;
