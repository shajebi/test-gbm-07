const services = [
  {
    number: "01",
    title: "AI Strategy",
    description:
      "We assess your operations and identify where AI creates the highest-leverage impact. You get a prioritized roadmap, not a slide deck.",
  },
  {
    number: "02",
    title: "Custom Model Development",
    description:
      "Fine-tuning, RAG pipelines, and agentic systems built on your data. Production-grade, observable, and maintainable.",
  },
  {
    number: "03",
    title: "Integration & Automation",
    description:
      "Connect AI to your existing systems — CRM, ERP, data warehouse, or internal tooling. We handle the full stack from API to UI.",
  },
  {
    number: "04",
    title: "AI Safety & Evaluation",
    description:
      "Systematic evaluation frameworks that catch regressions before production. Red-teaming, adversarial testing, and continuous monitoring.",
  },
];

export default function Services() {
  return (
    <section className="border-b border-border-default px-6 py-24 md:px-12">
      <div className="mx-auto max-w-screen-xl">
        <p className="mb-2 font-mono text-xs uppercase tracking-widest text-accent-signal">
          Services
        </p>
        <h2 className="mb-16 font-mono text-3xl font-semibold tracking-tight text-text-primary md:text-4xl">
          What we build.
        </h2>
        <div className="grid gap-px border border-border-default bg-border-default md:grid-cols-2 lg:grid-cols-4">
          {services.map((service) => (
            <div
              key={service.number}
              className="bg-bg-elevated p-8 transition-colors duration-150 hover:border-text-primary"
            >
              <p className="mb-4 font-mono text-xs text-text-muted">{service.number}</p>
              <h3 className="mb-3 font-mono text-base font-semibold text-text-primary">
                {service.title}
              </h3>
              <p className="font-sans text-sm text-text-secondary">{service.description}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
