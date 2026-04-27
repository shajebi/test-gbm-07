"use client";

import { useState } from "react";
import { submitLead } from "@/lib/actions/leads";

export default function LeadForm() {
  const [status, setStatus] = useState<"idle" | "loading" | "success" | "error">("idle");
  const [errorMsg, setErrorMsg] = useState("");
  const [fieldErrors, setFieldErrors] = useState<Record<string, string>>({});

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setFieldErrors({});
    setErrorMsg("");

    const form = e.currentTarget;
    const data = new FormData(form);
    const name = String(data.get("name") ?? "").trim();
    const email = String(data.get("email") ?? "").trim();
    const message = String(data.get("message") ?? "").trim();

    const errors: Record<string, string> = {};
    if (!name) errors.name = "Name is required";
    if (!email) errors.email = "Email is required";
    if (Object.keys(errors).length > 0) {
      setFieldErrors(errors);
      return;
    }

    setStatus("loading");
    const result = await submitLead({ name, email, message });

    if (result.success) {
      setStatus("success");
      form.reset();
    } else {
      setStatus("error");
      setErrorMsg(result.error ?? "Something went wrong");
    }
  }

  return (
    <section id="contact" className="border-b border-border-default px-6 py-24 md:px-12">
      <div className="mx-auto max-w-screen-xl">
        <p className="mb-2 font-mono text-xs uppercase tracking-widest text-accent-signal">
          Contact
        </p>
        <h2 className="mb-12 font-mono text-3xl font-semibold tracking-tight text-text-primary md:text-4xl">
          Start a project.
        </h2>

        {status === "success" ? (
          <p className="font-mono text-sm text-state-success" aria-live="polite">
            MESSAGE RECEIVED — WE WILL BE IN TOUCH.
          </p>
        ) : (
          <form onSubmit={handleSubmit} className="grid gap-6 lg:max-w-2xl" noValidate>
            <div>
              <label
                htmlFor="name"
                className="mb-2 block font-mono text-xs uppercase tracking-widest text-text-secondary"
              >
                Name
              </label>
              <input
                id="name"
                name="name"
                type="text"
                required
                className={`w-full bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal ${
                  fieldErrors.name ? "border border-state-error" : "border border-border-default"
                }`}
                placeholder="Jane Smith"
              />
              {fieldErrors.name && (
                <p className="mt-1 font-mono text-xs text-state-error" aria-live="polite">
                  {fieldErrors.name}
                </p>
              )}
            </div>

            <div>
              <label
                htmlFor="email"
                className="mb-2 block font-mono text-xs uppercase tracking-widest text-text-secondary"
              >
                Email
              </label>
              <input
                id="email"
                name="email"
                type="email"
                required
                className={`w-full bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal ${
                  fieldErrors.email ? "border border-state-error" : "border border-border-default"
                }`}
                placeholder="jane@company.com"
              />
              {fieldErrors.email && (
                <p className="mt-1 font-mono text-xs text-state-error" aria-live="polite">
                  {fieldErrors.email}
                </p>
              )}
            </div>

            <div>
              <label
                htmlFor="message"
                className="mb-2 block font-mono text-xs uppercase tracking-widest text-text-secondary"
              >
                Message
              </label>
              <textarea
                id="message"
                name="message"
                rows={5}
                className="w-full border border-border-default bg-bg-subtle px-4 py-3 font-sans text-sm text-text-primary placeholder:text-text-muted focus:outline-2 focus:outline-accent-signal"
                placeholder="Tell us about your project..."
              />
            </div>

            {status === "error" && (
              <p className="font-mono text-xs text-state-error" aria-live="polite">
                {errorMsg}
              </p>
            )}

            <button
              type="submit"
              disabled={status === "loading"}
              className="w-fit bg-accent-signal px-6 py-3 font-mono text-xs font-semibold uppercase tracking-widest text-white transition-colors duration-150 hover:bg-accent-signal-hover disabled:opacity-50"
            >
              {status === "loading" ? "SENDING_" : "Send Message"}
            </button>
          </form>
        )}
      </div>
    </section>
  );
}
