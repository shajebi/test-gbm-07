import Link from "next/link";

export default function Navbar() {
  return (
    <header className="border-b border-border-default bg-bg-base">
      <nav
        className="mx-auto flex max-w-screen-xl items-center justify-between px-6 py-4 md:px-12"
        aria-label="Main navigation"
      >
        <Link
          href="/"
          className="font-mono text-sm font-semibold uppercase tracking-widest text-text-primary transition-colors duration-150 hover:text-accent-signal"
        >
          Vanguard AI
        </Link>
        <ul className="flex items-center gap-8">
          <li>
            <Link
              href="/"
              className="font-mono text-xs uppercase tracking-widest text-text-secondary transition-colors duration-150 hover:text-text-primary"
            >
              Home
            </Link>
          </li>
          <li>
            <Link
              href="/blog"
              className="font-mono text-xs uppercase tracking-widest text-text-secondary transition-colors duration-150 hover:text-text-primary"
            >
              Blog
            </Link>
          </li>
        </ul>
      </nav>
    </header>
  );
}
