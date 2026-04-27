export default function About() {
  return (
    <section className="border-b border-border-default px-6 py-24 md:px-12">
      <div className="mx-auto max-w-screen-xl">
        <div className="grid gap-16 lg:grid-cols-2 lg:gap-24">
          <div>
            <p className="mb-2 font-mono text-xs uppercase tracking-widest text-accent-signal">
              About
            </p>
            <h2 className="font-mono text-3xl font-semibold tracking-tight text-text-primary md:text-4xl">
              Built by engineers,
              <br />
              for engineers.
            </h2>
          </div>
          <div className="space-y-6">
            <p className="font-sans text-base text-text-secondary">
              Vanguard AI is a specialized consulting firm founded on a single thesis: the
              organizations that will win the next decade are the ones that treat AI as a core
              engineering discipline, not a procurement decision.
            </p>
            <p className="font-sans text-base text-text-secondary">
              We embed with your team, understand your stack, and ship working systems. No
              slideware, no pilots that never reach production, no vendor lock-in by design.
            </p>
            <p className="font-sans text-base text-text-secondary">
              Our team has shipped AI systems in production at scale — from autonomous agents
              managing complex workflows to real-time inference pipelines serving millions of
              predictions per day.
            </p>
          </div>
        </div>
      </div>
    </section>
  );
}
