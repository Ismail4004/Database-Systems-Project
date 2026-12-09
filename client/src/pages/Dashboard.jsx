// S2 Dashboard. Owner: C (Ismail). SQL and CRUD: PROJECT_GUIDE.md section 4 (S2).
// Upcoming fixtures (v_upcoming_fixtures) and the latest results.
import { Link } from 'react-router-dom';
import ErrorBox from '../components/ErrorBox.jsx';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';

const show = (ts) => ts?.slice(0, 16);

export default function Dashboard() {
  const { role } = useRole();
  const { data, error, loading } = useApi('/dashboard');
  const c = data?.counts;

  return (
    <>
      <h2>Dashboard</h2>
      <p>
        Acting as <strong>{role.kind === 'admin' ? 'Admin' : `contact of ${role.teamName}`}</strong>.{' '}
        <Link to="/start">Change</Link>
      </p>
      <ErrorBox error={error} />
      {loading && <p aria-busy="true">Loading...</p>}

      {c && (
        <div className="grid counts">
          <article><strong>{c.active_tournaments}</strong><br />active tournaments</article>
          <article><strong>{c.entries}</strong><br />entries</article>
          <article><strong>{c.players}</strong><br />players</article>
          <article><strong>{c.results}</strong><br />results recorded</article>
        </div>
      )}

      {data && (
        <>
          <h3>Upcoming fixtures</h3>
          <table className="striped">
            <thead><tr><th>When</th><th>Tournament</th><th>Match</th><th>Where</th></tr></thead>
            <tbody>
              {data.upcoming.map((m) => (
                <tr key={m.match_id}>
                  <td>{show(m.match_datetime)}</td>
                  <td><Link to={`/tournaments/${m.tournament_id}`}>{m.tournament}</Link></td>
                  <td>{m.home_entry} v {m.away_entry}</td>
                  <td>{m.venue}, court {m.court_no}{m.surface ? ` (${m.surface})` : ''}</td>
                </tr>
              ))}
              {data.upcoming.length === 0 && <tr><td colSpan="4">No upcoming fixtures.</td></tr>}
            </tbody>
          </table>

          <h3>Latest results</h3>
          <table className="striped">
            <thead><tr><th>When</th><th>Tournament</th><th>Result</th><th>Umpire</th></tr></thead>
            <tbody>
              {data.recent.map((m) => (
                <tr key={m.match_id}>
                  <td>{show(m.match_datetime)}</td>
                  <td><Link to={`/tournaments/${m.tournament_id}`}>{m.tournament}</Link></td>
                  <td>{m.home_entry} <strong>{m.home_score} - {m.away_score}</strong> {m.away_entry} <small>({m.score_unit})</small></td>
                  <td>{m.umpire_name}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <p><Link to="/tournaments">All tournaments</Link> · <Link to="/leaderboards">Leaderboards</Link></p>
        </>
      )}
    </>
  );
}
