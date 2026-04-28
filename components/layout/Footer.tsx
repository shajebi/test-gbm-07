export default function Footer() {
  return (
    <footer className="border-t border-border-default bg-bg-base">
      <div className="mx-auto flex max-w-screen-xl flex-col items-center justify-between gap-4 px-6 py-8 md:flex-row md:px-12">
        <span className="font-mono text-xs uppercase tracking-widest text-text-muted">
          Vanguard AI
        </span>
        <span className="font-mono text-xs text-text-muted">
          &copy; {new Date().getFullYear()} Vanguard AI. All rights reserved.
        </span>
      </div>
    </footer>
  );
}
