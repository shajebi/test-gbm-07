import StudioForm from "@/components/studio/StudioForm";

export default function StudioPage() {
  return (
    <div className="min-h-screen px-6 py-24 md:px-12">
      <div className="mx-auto max-w-screen-xl">
        <p className="mb-2 font-mono text-xs uppercase tracking-widest text-accent-signal">
          Studio
        </p>
        <h1 className="mb-4 font-mono text-4xl font-semibold tracking-tight text-text-primary">
          Post Generator.
        </h1>
        <p className="mb-12 max-w-xl font-sans text-base text-text-secondary">
          Paste a URL or YouTube video link. The studio will fetch the content, generate a draft
          blog post, and save it to the database.
        </p>
        <StudioForm />
      </div>
    </div>
  );
}
