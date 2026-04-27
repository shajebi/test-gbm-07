"use server";

import { db } from "@/lib/db/client";
import { leads } from "@/lib/db/schema";

interface LeadInput {
  name: string;
  email: string;
  message?: string;
}

export async function submitLead(input: LeadInput): Promise<{ success: boolean; error?: string }> {
  const name = input.name?.trim();
  const email = input.email?.trim().toLowerCase();
  const message = input.message?.trim() || null;

  if (!name || name.length < 1) return { success: false, error: "Name is required" };
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return { success: false, error: "Valid email is required" };
  }

  await db.insert(leads).values({ name, email, message });
  return { success: true };
}
