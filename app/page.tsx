import Hero from "@/components/landing/Hero";
import Services from "@/components/landing/Services";
import About from "@/components/landing/About";
import LeadForm from "@/components/landing/LeadForm";
import Waitlist from "@/components/landing/Waitlist";

export default function HomePage() {
  return (
    <>
      <Hero />
      <Services />
      <About />
      <LeadForm />
      <Waitlist />
    </>
  );
}
