export interface Post {
  id: number;
  slug: string;
  title: string;
  body: string;
  excerpt: string | null;
  publishedAt: Date | null;
  createdAt: Date;
}

export interface Comment {
  id: number;
  postId: number;
  authorName: string;
  body: string;
  createdAt: Date;
}

export interface Reaction {
  id: number;
  postId: number;
  visitorId: string;
  emoji: string;
  createdAt: Date;
}

export interface ReactionCount {
  emoji: string;
  count: number;
  active: boolean;
}

export interface Lead {
  id: number;
  name: string;
  email: string;
  message: string | null;
  createdAt: Date;
}

export interface WaitlistEntry {
  id: number;
  email: string;
  createdAt: Date;
}
