"use client";

interface SocialShareProps {
  title: string;
  slug: string;
}

export default function SocialShare({ title, slug }: SocialShareProps) {
  const base = process.env.NEXT_PUBLIC_BASE_URL ?? "";
  const url = `${base}/blog/${slug}`;
  const encodedUrl = encodeURIComponent(url);
  const encodedTitle = encodeURIComponent(title);

  const twitterHref = `https://twitter.com/intent/tweet?text=${encodedTitle}&url=${encodedUrl}`;
  const linkedinHref = `https://www.linkedin.com/sharing/share-offsite/?url=${encodedUrl}`;

  return (
    <div className="flex items-center gap-4">
      <span className="font-mono text-xs uppercase tracking-widest text-text-muted">Share</span>
      <a
        href={twitterHref}
        target="_blank"
        rel="noopener noreferrer"
        className="font-mono text-xs uppercase tracking-widest text-text-secondary transition-colors duration-150 hover:text-text-primary"
        aria-label="Share on Twitter / X"
      >
        X
      </a>
      <a
        href={linkedinHref}
        target="_blank"
        rel="noopener noreferrer"
        className="font-mono text-xs uppercase tracking-widest text-text-secondary transition-colors duration-150 hover:text-text-primary"
        aria-label="Share on LinkedIn"
      >
        LinkedIn
      </a>
    </div>
  );
}
