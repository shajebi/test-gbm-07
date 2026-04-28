import dns from "dns/promises";

const PRIVATE_RANGES_V4 = [
  { start: 0x0a000000, end: 0x0affffff }, // 10.0.0.0/8
  { start: 0xac100000, end: 0xac1fffff }, // 172.16.0.0/12
  { start: 0xc0a80000, end: 0xc0a8ffff }, // 192.168.0.0/16
  { start: 0x7f000000, end: 0x7fffffff }, // 127.0.0.0/8
  { start: 0xa9fe0000, end: 0xa9feffff }, // 169.254.0.0/16 link-local
];

function ipv4ToInt(ip: string): number {
  const parts = ip.split(".").map(Number);
  return (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3];
}

function isPrivateIpv4(ip: string): boolean {
  const n = ipv4ToInt(ip) >>> 0;
  return PRIVATE_RANGES_V4.some(({ start, end }) => n >= (start >>> 0) && n <= (end >>> 0));
}

// Expand a full 128-bit IPv6 address from its canonical form and check private ranges.
function isPrivateIpv6(address: string): boolean {
  // Strip zone ID suffix (e.g. fe80::1%en0)
  const addr = address.split("%")[0].toLowerCase();

  // Loopback ::1 and unspecified ::
  if (addr === "::1" || addr === "0:0:0:0:0:0:0:1" || addr === "::" || addr === "0:0:0:0:0:0:0:0") return true;

  // IPv4-mapped: ::ffff:a.b.c.d
  const v4Mapped = addr.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/);
  if (v4Mapped) return isPrivateIpv4(v4Mapped[1]);

  // IPv4-mapped hex form ::ffff:AABB:CCDD
  const v4MappedHex = addr.match(/^::ffff:([0-9a-f]{1,4}):([0-9a-f]{1,4})$/);
  if (v4MappedHex) {
    const hi = parseInt(v4MappedHex[1], 16);
    const lo = parseInt(v4MappedHex[2], 16);
    const dotted = `${hi >> 8}.${hi & 0xff}.${lo >> 8}.${lo & 0xff}`;
    return isPrivateIpv4(dotted);
  }

  const expanded = expandIpv6(addr);
  if (!expanded) return false;
  const groups = expanded.split(":");
  const firstGroup = parseInt(groups[0], 16);
  const firstByte = (firstGroup >> 8) & 0xff;

  // ULA: fc00::/7 — first byte & 0xfe === 0xfc (covers fc00:: and fd00::)
  if ((firstByte & 0xfe) === 0xfc) return true;
  // Link-local: fe80::/10 — first 10 bits = 1111111010
  if ((firstGroup & 0xffc0) === 0xfe80) return true;
  // Site-local deprecated fec0::/10 (first 10 bits = 1111111011)
  if ((firstGroup & 0xffc0) === 0xfec0) return true;
  // Multicast: ff00::/8
  if (firstByte === 0xff) return true;
  // 6to4: 2002::/16 — first group = 0x2002; embeds an IPv4 in groups[1:2]
  if (firstGroup === 0x2002) {
    const hi = parseInt(groups[1], 16);
    const lo = parseInt(groups[2], 16);
    const dotted = `${hi >> 8}.${hi & 0xff}.${lo >> 8}.${lo & 0xff}`;
    return isPrivateIpv4(dotted);
  }
  // NAT64 well-known prefix 64:ff9b::/96
  if (firstGroup === 0x0064 && parseInt(groups[1], 16) === 0xff9b) {
    const hi = parseInt(groups[6], 16);
    const lo = parseInt(groups[7], 16);
    const dotted = `${hi >> 8}.${hi & 0xff}.${lo >> 8}.${lo & 0xff}`;
    return isPrivateIpv4(dotted);
  }
  // Teredo: 2001::/32
  if (firstGroup === 0x2001 && parseInt(groups[1], 16) === 0x0000) return true;
  // Discard: 100::/64
  if (firstGroup === 0x0100 && parseInt(groups[1], 16) === 0x0000 &&
      parseInt(groups[2], 16) === 0x0000 && parseInt(groups[3], 16) === 0x0000) return true;

  return false;
}

function expandIpv6(address: string): string | null {
  try {
    // Handle :: expansion
    const halves = address.split("::");
    if (halves.length > 2) return null;
    const left = halves[0] ? halves[0].split(":") : [];
    const right = halves[1] ? halves[1].split(":") : [];
    const missing = 8 - left.length - right.length;
    const groups = [...left, ...Array(missing).fill("0"), ...right];
    if (groups.length !== 8) return null;
    return groups.map((g) => g.padStart(4, "0")).join(":");
  } catch {
    return null;
  }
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
    if (family === 4 && isPrivateIpv4(address)) {
      throw new Error("URL not allowed");
    }
    if (family === 6 && isPrivateIpv6(address)) {
      throw new Error("URL not allowed");
    }
  }
}
