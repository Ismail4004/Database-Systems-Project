// S2 Dashboard. Owner: C (Ismail). SQL and CRUD: PROJECT_GUIDE.md section 4 (S2).
// The connection check below is part of the skeleton; replace it with the
// upcoming fixtures (v_upcoming_fixtures) and the latest results.
import Placeholder from '../components/Placeholder.jsx';
import ErrorBox from '../components/ErrorBox.jsx';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';

export default function Dashboard() {
  const { role } = useRole();
  const { data, error, loading } = useApi('/health');
  return (
    <>
      <h2>Dashboard</h2>
      <p>Acting as <strong>{role.kind === 'admin' ? 'Admin' : `contact of ${role.teamName}`}</strong>.</p>
      <ErrorBox error={error} />
      {loading && <p aria-busy="true">Connecting to the database...</p>}
      {data && <div className="success-box">Connected to <strong>{data.db}</strong>.</div>}
      <Placeholder id="S2" title="Dashboard" owner="C (Ismail)">
        <p>Upcoming fixtures and the latest results.</p>
      </Placeholder>
    </>
  );
}
