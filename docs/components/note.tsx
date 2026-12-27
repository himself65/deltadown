/** A remark that stands apart from the text. */
export function Callout({ title, children }: { title?: string; children: React.ReactNode }) {
  return (
    <aside className="note">
      {title && <p className="note-title">{title}</p>}
      {children}
    </aside>
  );
}
