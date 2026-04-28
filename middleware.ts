import { NextRequest, NextResponse } from "next/server";

export function middleware(request: NextRequest) {
  const { pathname } = request.nextUrl;
  if (pathname === "/Blog" || pathname === "/Blogs" || pathname === "/blogs") {
    return NextResponse.redirect(new URL("/blog", request.url));
  }
  return NextResponse.next();
}

export const config = {
  matcher: ["/Blog", "/Blogs", "/blogs"],
};
