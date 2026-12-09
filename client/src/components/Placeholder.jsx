// Temporary body for a screen that hasn't been built yet. Replace it.
export default function Placeholder({ id, title, owner, children }) {
  return (
    <article>
      <header>
        <strong>{id} {title}</strong> <span className="owner">owner {owner}</span>
      </header>
      {children}
      <footer><small>Not built yet. The SQL for this screen is in PROJECT_GUIDE.md section 4 ({id}).</small></footer>
    </article>
  );
}
