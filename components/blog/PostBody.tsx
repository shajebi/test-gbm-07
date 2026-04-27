import ReactMarkdown from "react-markdown";
import rehypeSanitize from "rehype-sanitize";

interface PostBodyProps {
  body: string;
}

export default function PostBody({ body }: PostBodyProps) {
  return (
    <div className="bg-bg-invert px-8 py-12 font-sans text-text-invert-primary">
      <div className="prose prose-neutral mx-auto max-w-[65ch]">
        <ReactMarkdown
          rehypePlugins={[rehypeSanitize]}
          components={{ h1: ({ children }) => <h2>{children}</h2> }}
        >
          {body}
        </ReactMarkdown>
      </div>
    </div>
  );
}
