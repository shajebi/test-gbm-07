import Link from "next/link";

export default function Hero() {
  return (
    <section className="flex min-h-screen flex-col items-start justify-center border-b border-border-default px-6 py-24 md:px-12 md:py-32">
      <div className="max-w-screen-xl w-full mx-auto">
        <p className="mb-4 font-mono text-xs uppercase tracking-widest text-accent-signal">
          AI Consulting
        </p>
        <h1 className="font-mono text-4xl font-semibold leading-tight tracking-tight text-text-primary md:text-6xl lg:text-7xl">
          Vanguard AI
          <br />
          <span className="text-text-secondary">moves faster.</span>
        </h1>
        <p className="mt-6 max-w-2xl font-sans text-lg text-text-secondary">
          We design, build, and deploy AI systems that create durable competitive advantages for
          organizations ready to lead.
        </p>
        <div className="mt-10">
          <Link
            href="#contact"
            className="inline-block bg-accent-signal px-6 py-3 font-mono text-xs font-semibold uppercase tracking-widest text-white transition-colors duration-150 hover:bg-accent-signal-hover"
          >
            Start a Project
          </Link>
        </div>
      </div>
    </section>
  );
}
