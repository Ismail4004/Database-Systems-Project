// S1 Role select (start screen). Owner: C (Ismail). SQL and CRUD: PROJECT_GUIDE.md section 4 (S1).
// Choose Admin, or the contact of one entry. There are no passwords and no
// user table on purpose (the design stays at 8 tables); see the report's limitations.
import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

export default function RoleSelect() {
  const { setRole } = useRole();
  const navigate = useNavigate();
  const { data, error } = useApi('/roles');
  const [teamId, setTeamId] = useState('');

  const asAdmin = () => { setRole({ kind: 'admin' }); navigate('/'); };
  const asContact = (e) => {
    e.preventDefault();
    const t = data.find((x) => String(x.team_id) === teamId);
    setRole({ kind: 'entry', teamId: t.team_id, teamName: t.name });
    navigate('/');
  };

  // group the entries by discipline for the dropdown
  const groups = {};
  data?.forEach((t) => { (groups[t.discipline] ||= []).push(t); });

  return (
    <>
      <h2>Who are you?</h2>
      <ErrorBox error={error} />
      <div className="grid">
        <article>
          <header><strong>Admin</strong></header>
          <p>Runs the tournaments: venues, entries, fixtures, the knockout draw and results.</p>
          <button onClick={asAdmin}>Continue as admin</button>
        </article>
        <article>
          <header><strong>Entry contact</strong></header>
          <p>The contact of a team, doubles pair or singles player: edit your entry and its players, register for tournaments.</p>
          <form onSubmit={asContact}>
            <select value={teamId} onChange={(e) => setTeamId(e.target.value)} required aria-label="Your entry">
              <option value="">choose your entry...</option>
              {Object.entries(groups).map(([discipline, teams]) => (
                <optgroup key={discipline} label={discipline}>
                  {teams.map((t) => <option key={t.team_id} value={t.team_id}>{t.name} (contact: {t.manager_name})</option>)}
                </optgroup>
              ))}
            </select>
            <button type="submit">Continue as contact</button>
          </form>
        </article>
      </div>
    </>
  );
}
