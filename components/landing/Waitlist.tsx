"use client";

import { useState } from "react";
import { joinWaitlist } from "@/lib/actions/waitlist";

export default function Waitlist() {
  const [status, setStatus] = useState<"idle" | "loading" | "success" | "error">("idle");
  const [errorMsg, setErrorMsg] = useState("");

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setErrorMsg("");

    const form = e.currentTarget;
    const email = String(new FormData(form).get("email") ?? "").trim();

    if (!email) {
      setErrorMsg("Email is required");
      return;
    }

    setStatus("loading");
    const result = await joinWaitlist(email);

    if (result.success) {
      setStatus("success");
      form.reset();
    } else {
      setStatus("error");
      setErrorMsg(result.error ?? "Something went wrong");
    }
  }

  return (
    <section className="border-b border-border-default px-6 py-24 md:px-12">
      <div className="mx-auto max-w-screen-xl">
        <p className="mb-2 font-mono text-xs uppercase tracking-widest text-accent-signal">
          Early Access
        </p>
        <h2 className="mb-4 font-mono text-3xl font-semibold tracking-tight text-text-primary md:text-4xl">
          Join the waitlist.
        </h2>
        <p className="mb-10 font-sans text-base text-text-secondary">
          Be first to know when we open new client engagements.
        </p>

        {status === "success" ? (
          <p className="font-mono text-sm text-state-success" aria-live="polite">
            YOU ARE ON THE LIST.
          </p>
        ) : (
          <form
            onSubmit={handleSubmit}
            className="flex flex-col gap-4 sm:flex-row sm:items-start lg:max-w-lg"
            noValidate
          >
            <div className="flex-1">
              <label htmlFor="waitlist-email" className="sr-only">
                Waitlist signup
              </label>
              <input
                id="waitlist-email"
                name="email"
                type="email"
                required
                className={`w-full border bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal ${
                  errorMsg ? "border-state-error" : "border-border-default"
                }`}
                placeholder="your@email.com"
              />
              {errorMsg && (
                <p className="mt-1 font-mono text-xs text-state-error" aria-live="polite">
                  {errorMsg}
                </p>
              )}
            </div>
            <button
              type="submit"
              disabled={status === "loading"}
              className="shrink-0 bg-accent-signal px-6 py-3 font-mono text-xs font-semibold uppercase tracking-widest text-white transition-colors duration-150 hover:bg-accent-signal-hover disabled:opacity-50"
            >
              {status === "loading" ? "JOINING_" : "Join"}
            </button>
          </form>
        )}
      </div>
    </section>
  );
}
