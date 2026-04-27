"use server";

import { db } from "@/lib/db/client";
import { waitlist } from "@/lib/db/schema";
import { sql } from "drizzle-orm";

export async function joinWaitlist(email: string): Promise<{ success: boolean; error?: string }> {
  const trimmed = email?.trim().toLowerCase();

  if (!trimmed || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(trimmed)) {
    return { success: false, error: "Valid email is required" };
  }

  await db
    .insert(waitlist)
    .values({ email: trimmed })
    .onConflictDoUpdate({
      target: waitlist.email,
      set: { email: sql`excluded.email` },
    });

  return { success: true };
}
