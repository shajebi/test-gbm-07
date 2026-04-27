import dns from "dns/promises";

const PRIVATE_RANGES = [
  // 10.0.0.0/8
  { start: 0x0a000000, end: 0x0affffff },
  // 172.16.0.0/12
  { start: 0xac100000, end: 0xac1fffff },
  // 192.168.0.0/16
  { start: 0xc0a80000, end: 0xc0a8ffff },
  // 127.0.0.0/8
  { start: 0x7f000000, end: 0x7fffffff },
  // 169.254.0.0/16 (link-local)
  { start: 0xa9fe0000, end: 0xa9feffff },
];

function ipToInt(ip: string): number {
  const parts = ip.split(".").map(Number);
  return (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3];
}

function isPrivateIp(ip: string): boolean {
  const ipInt = ipToInt(ip) >>> 0;
  return PRIVATE_RANGES.some(
    ({ start, end }) => ipInt >= (start >>> 0) && ipInt <= (end >>> 0)
  );
}

export async function validateUrl(rawUrl: string): Promise<void> {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    throw new Error("Invalid URL");
  }

  if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
    throw new Error("URL not allowed");
  }

  const hostname = parsed.hostname;

  if (hostname === "localhost" || hostname === "127.0.0.1" || hostname === "::1") {
    throw new Error("URL not allowed");
  }

  const addresses = await dns.lookup(hostname, { all: true }).catch(() => {
    throw new Error("URL not allowed");
  });

  for (const { address, family } of addresses) {
    if (family === 4 && isPrivateIp(address)) {
      throw new Error("URL not allowed");
    }
    // Block IPv6 loopback
    if (family === 6 && (address === "::1" || address === "0:0:0:0:0:0:0:1")) {
      throw new Error("URL not allowed");
    }
  }
}
