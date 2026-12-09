// Shows an error from the API. Put one on every form:
//   const [error, setError] = useState(null);
//   try { await api.post(...) } catch (e) { setError(e) }
//   <ErrorBox error={error} />
export default function ErrorBox({ error }) {
  if (!error) return null;
  return (
    <div className="error-box" role="alert">
      <strong>Rejected by the database:</strong> {error.message}
      {error.detail && <small>{error.detail}</small>}
    </div>
  );
}
