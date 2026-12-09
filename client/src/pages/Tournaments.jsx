// S6 Tournaments and tournament detail. Owner: C (Ismail). SQL and CRUD: PROJECT_GUIDE.md section 4 (S6).
// List, create, edit (before the start), cancel, complete (sp_complete_tournament)
// and delete tournaments; register and withdraw entries (sp_register_team,
// sp_withdraw_team); the points table (v_points_table) or the knockout bracket.
import { useState } from 'react';
import { Link, Route, Routes, useNavigate, useParams } from 'react-router-dom';
import { api } from '../api.js';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

const EMPTY = { sport_id: '', name: '', start_date: '', end_date: '', format: 'round_robin',
                sponsorship_budget: '', prize_money: '' };
const fmt = (f) => f.replace('_', ' ');
const money = (n) => Number(n).toLocaleString('en-PK');

function TournamentList() {
  const { role } = useRole();
  const isAdmin = role.kind === 'admin';
  const { data, error: loadError, reload } = useApi('/tournaments');
  const { data: lookups } = useApi('/lookups');
  const [form, setForm] = useState(EMPTY);
  const [editing, setEditing] = useState(null);
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  const reset = () => { setForm(EMPTY); setEditing(null); };

  const save = async (e) => {
    e.preventDefault(); setError(null); setNotice(null);
    try {
      if (editing) await api.put(`/tournaments/${editing}`, form);
      else await api.post('/tournaments', form);
      setNotice(editing ? `Saved ${form.name}.` : `Created ${form.name}.`);
      reset(); reload();
    } catch (err) { setError(err); }
  };

  const edit = (t) => {
    setEditing(t.tournament_id); setError(null); setNotice(null);
    setForm({ sport_id: String(t.sport_id), name: t.name, start_date: t.start_date, end_date: t.end_date,
              format: t.format, sponsorship_budget: t.sponsorship_budget, prize_money: t.prize_money });
  };

  return (
    <>
      <h2>Tournaments</h2>
      <ErrorBox error={loadError || error} />
      {notice && <div className="success-box">{notice}</div>}

      {isAdmin && (
        <form onSubmit={save}>
          <fieldset className="grid">
            <label>Discipline
              <select value={form.sport_id} onChange={set('sport_id')} required disabled={!!editing}>
                <option value="">choose...</option>
                {lookups?.sports.map((s) => <option key={s.sport_id} value={s.sport_id}>{s.name}</option>)}
              </select>
            </label>
            <label>Name<input value={form.name} onChange={set('name')} required /></label>
            <label>Format
              <select value={form.format} onChange={set('format')}>
                <option value="round_robin">round robin</option>
                <option value="knockout">knockout</option>
              </select>
            </label>
          </fieldset>
          <fieldset className="grid">
            <label>Starts<input type="date" value={form.start_date} onChange={set('start_date')} required /></label>
            <label>Ends<input type="date" value={form.end_date} onChange={set('end_date')} required /></label>
            <label>Sponsorship budget (PKR)<input type="number" min="0" value={form.sponsorship_budget} onChange={set('sponsorship_budget')} /></label>
            <label>Prize money (PKR)<input type="number" min="0" value={form.prize_money} onChange={set('prize_money')} /></label>
          </fieldset>
          <div className="actions">
            <button type="submit">{editing ? 'Save changes' : 'Create tournament'}</button>
            {editing && <button type="button" className="secondary" onClick={reset}>Cancel</button>}
          </div>
        </form>
      )}

      <table className="striped">
        <thead>
          <tr><th>Tournament</th><th>Discipline</th><th>Format</th><th>Dates</th><th>Status</th><th>Entries</th><th>Prize / budget</th><th></th></tr>
        </thead>
        <tbody>
          {data?.map((t) => (
            <tr key={t.tournament_id}>
              <td><Link to={`/tournaments/${t.tournament_id}`}>{t.name}</Link></td>
              <td>{t.discipline}</td><td>{fmt(t.format)}</td>
              <td>{t.start_date} to {t.end_date}</td>
              <td><span className={`status ${t.status}`}>{t.status}</span></td>
              <td>{t.entries}</td>
              <td>{money(t.prize_money)} / {money(t.sponsorship_budget)}</td>
              <td className="row-actions">
                {isAdmin && t.status === 'upcoming' && <button className="outline small" onClick={() => edit(t)}>Edit</button>}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  );
}

function PointsTable({ rows, canWithdraw, onWithdraw }) {
  return (
    <table className="striped">
      <thead><tr><th>Pos</th><th>Entry</th><th>P</th><th>W</th><th>D</th><th>L</th><th>Pts</th><th></th></tr></thead>
      <tbody>
        {rows.map((r) => (
          <tr key={r.team_id}>
            <td>{r.position}</td><td>{r.team}</td><td>{r.played}</td><td>{r.won}</td><td>{r.drawn}</td>
            <td>{r.lost}</td><td><strong>{r.points}</strong></td>
            <td className="row-actions">
              {canWithdraw(r) && <button className="outline secondary small" onClick={() => onWithdraw(r)}>Withdraw</button>}
            </td>
          </tr>
        ))}
        {rows.length === 0 && <tr><td colSpan="8">No entries yet.</td></tr>}
      </tbody>
    </table>
  );
}

function Bracket({ matches, entries, canWithdraw, onWithdraw }) {
  const rounds = {};
  matches.forEach((m) => { (rounds[m.round_no] ||= []).push(m); });
  const last = Math.max(0, ...Object.keys(rounds).map(Number));
  const name = (r) => {
    const fromEnd = last - r;
    return fromEnd === 0 && rounds[r].length === 1 ? 'Final' : fromEnd === 1 && rounds[r].length === 2 ? 'Semi-finals'
      : fromEnd === 2 && rounds[r].length === 4 ? 'Quarter-finals' : `Round ${r}`;
  };
  const side = (entry, seed, score, won) => (
    <div className={won ? 'won' : ''}>
      {seed && <small>[{seed}] </small>}{entry} <span className="score">{score ?? ''}</span>
    </div>
  );

  return (
    <>
      {matches.length === 0 && (
        <>
          <p>The draw hasn't been made yet. Entries (seeds appear after seeding):</p>
          <ul>
            {entries.map((e) => (
              <li key={e.team_id}>
                {e.seed && `[${e.seed}] `}{e.team}{' '}
                {canWithdraw(e) && <button className="outline secondary small" onClick={() => onWithdraw(e)}>Withdraw</button>}
              </li>
            ))}
          </ul>
        </>
      )}
      <div className="bracket">
        {Object.keys(rounds).map((r) => (
          <div key={r} className="round">
            <h4>{name(Number(r))}</h4>
            {rounds[r].map((m) => {
              const done = m.status === 'completed';
              return (
                <article key={m.match_id} className="tie">
                  {side(m.home_entry, m.home_seed, m.home_score, done && m.home_score > m.away_score)}
                  {side(m.away_entry, m.away_seed, m.away_score, done && m.away_score > m.home_score)}
                  {!done && <small>{m.match_datetime.slice(0, 16)}, court {m.court_no}</small>}
                </article>
              );
            })}
          </div>
        ))}
      </div>
    </>
  );
}

function TournamentDetail() {
  const { id } = useParams();
  const navigate = useNavigate();
  const { role } = useRole();
  const isAdmin = role.kind === 'admin';
  const { data: t, error: loadError, reload } = useApi(`/tournaments/${id}`);
  const [teamId, setTeamId] = useState('');
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);

  const run = async (fn, ok) => {
    setError(null); setNotice(null);
    try { await fn(); setNotice(ok); reload(); return true; }
    catch (err) { setError(err); return false; }
  };

  if (!t) return <ErrorBox error={loadError} />;

  // a contact may register or withdraw only their own entry
  const eligible = isAdmin ? t.eligible : t.eligible.filter((e) => e.team_id === role.teamId);
  const canWithdraw = (e) => t.status === 'upcoming' && (isAdmin || e.team_id === role.teamId);
  const withdraw = (e) => window.confirm(`Withdraw ${e.team}?`)
    && run(() => api.post(`/tournaments/${id}/withdraw`, { team_id: e.team_id }), `${e.team} withdrawn.`);

  const register = async (e) => {
    e.preventDefault();
    const name = t.eligible.find((x) => String(x.team_id) === teamId)?.name;
    if (await run(() => api.post(`/tournaments/${id}/register`, { team_id: teamId }), `${name} registered.`)) setTeamId('');
  };

  const remove = async () => {
    if (!window.confirm(`Delete ${t.name}? This removes its entries list and matches.`)) return;
    setError(null);
    try { await api.del(`/tournaments/${id}`); navigate('/tournaments'); }
    catch (err) { setError(err); }
  };

  return (
    <>
      <p><Link to="/tournaments">&larr; All tournaments</Link></p>
      <h2>{t.name}</h2>
      <p>
        {t.discipline}, {fmt(t.format)}, {t.start_date} to {t.end_date}.{' '}
        <span className={`status ${t.status}`}>{t.status}</span>{' '}
        Prize money PKR {money(t.prize_money)} of a PKR {money(t.sponsorship_budget)} budget.
      </p>
      <ErrorBox error={error} />
      {notice && <div className="success-box">{notice}</div>}

      <div className="actions wrap">
        {isAdmin && <Link role="button" className="outline" to={`/fixtures?t=${id}`}>Fixtures and draw</Link>}
        <Link role="button" className="outline" to={`/leaderboards?t=${id}`}>Leaderboard</Link>
        {isAdmin && t.status === 'ongoing' && (
          <button className="outline" onClick={() => run(() => api.post(`/tournaments/${id}/complete`), 'Tournament completed.')}>Mark completed</button>
        )}
        {isAdmin && ['upcoming', 'ongoing'].includes(t.status) && (
          <button className="outline secondary" onClick={() => window.confirm('Cancel this tournament?')
            && run(() => api.post(`/tournaments/${id}/cancel`), 'Tournament cancelled.')}>Cancel tournament</button>
        )}
        {isAdmin && <button className="outline secondary" onClick={remove}>Delete</button>}
      </div>

      {t.status === 'upcoming' && eligible.length > 0 && (
        <form onSubmit={register} className="register">
          <select value={teamId} onChange={(e) => setTeamId(e.target.value)} required aria-label="Entry to register">
            <option value="">register an entry...</option>
            {eligible.map((e) => <option key={e.team_id} value={e.team_id}>{e.name}</option>)}
          </select>
          <button type="submit">Register</button>
        </form>
      )}

      <h3>{t.format === 'knockout' ? 'Draw' : 'Points table'}</h3>
      {t.format === 'knockout'
        ? <Bracket matches={t.bracket} entries={t.table} canWithdraw={canWithdraw} onWithdraw={withdraw} />
        : <PointsTable rows={t.table} canWithdraw={canWithdraw} onWithdraw={withdraw} />}
    </>
  );
}

export default function Tournaments() {
  return (
    <Routes>
      <Route index element={<TournamentList />} />
      <Route path=":id" element={<TournamentDetail />} />
    </Routes>
  );
}
