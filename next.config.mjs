/** @type {import('next').NextConfig} */
const nextConfig = {
  experimental: {
    serverActions: {
      allowedOrigins: ["localhost:6700"],
    },
  },
  async headers() {
    return [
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
