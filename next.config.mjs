/** @type {import('next').NextConfig} */

const devOrigins = ["localhost:6700"];
const prodOrigin = process.env.NEXT_PUBLIC_BASE_URL
  ? process.env.NEXT_PUBLIC_BASE_URL.replace(/^https?:\/\//, "")
  : null;
const allowedOrigins = prodOrigin ? [prodOrigin, ...devOrigins] : devOrigins;

const nextConfig = {
  experimental: {
    serverActions: {
      allowedOrigins,
    },
  },
  async redirects() {
    return [];
  },
  async headers() {
    return [
      {
        source: "/(.*)",
        headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
        ],
      },
      {
        source: "/studio",
        headers: [{ key: "X-Robots-Tag", value: "noindex" }],
      },
      {
        source: "/studio/:path*",
        headers: [{ key: "X-Robots-Tag", value: "noindex" }],
      },
    ];
  },
};

export default nextConfig;
