// S7 Fixtures and draw (admin). Owner: B (Junaid). SQL and CRUD: PROJECT_GUIDE.md section 4 (S7).
// Seed entries and make the knockout draw (sp_seed_entries, sp_make_knockout_draw),
// schedule (sp_schedule_match), reschedule or cancel matches. Court clashes, a
// second match on the same day and rest periods are rejected by trg_validate_match.
import { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { api } from '../api.js';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

const toInput = (ts) => (ts ? ts.replace(' ', 'T').slice(0, 16) : '');   // '2026-12-11 16:00:00' -> datetime-local
const show = (ts) => ts?.slice(0, 16);
const EMPTY = { home: '', away: '', venue_id: '', court_no: '1', datetime: '', round_no: '1' };

export default function Fixtures() {
  const { role } = useRole();
  const [params, setParams] = useSearchParams();
  const tid = params.get('t') || '';
  const { data: lookups } = useApi('/lookups');
  const { data: matches, error: loadError, reload } = useApi(tid ? `/tournaments/${tid}/matches` : null);
  const { data: entrants, reload: reloadEntrants } = useApi(tid ? `/tournaments/${tid}/entrants` : null);
  const [form, setForm] = useState(EMPTY);
  const [draw, setDraw] = useState({ venue_id: '', start: '' });
  const [edit, setEdit] = useState(null);           // { match_id, match_datetime, venue_id, court_no }
  const [freeCourts, setFreeCourts] = useState(null);
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);

  if (role.kind !== 'admin') return <p>Fixtures are managed by the admin.</p>;

  const tournament = lookups?.tournaments.find((t) => String(t.tournament_id) === tid);
  const set = (k) => (e) => { setForm({ ...form, [k]: e.target.value }); setFreeCourts(null); };

  // run an action, show the database's answer, then refresh the lists
  const run = async (fn, ok) => {
    setError(null); setNotice(null);
    try { await fn(); setNotice(ok); reload(); reloadEntrants(); return true; }
    catch (err) { setError(err); return false; }
  };

  const schedule = async (e) => {
    e.preventDefault();
    if (await run(() => api.post(`/tournaments/${tid}/matches`, form), 'Match scheduled.')) setForm(EMPTY);
  };

  const checkCourts = async () => {
    setError(null);
    try {
      setFreeCourts(await api.get(`/venues/${form.venue_id}/free-courts?start=${form.datetime}&tournament=${tid}`));
    } catch (err) { setError(err); }
  };

  const saveEdit = async () => {
    if (await run(() => api.put(`/matches/${edit.match_id}`, edit), `Match ${edit.match_id} rescheduled.`)) setEdit(null);
  };

  const cancel = (m) => window.confirm(`Cancel ${m.home_entry} v ${m.away_entry}?`)
    && run(() => api.post(`/matches/${m.match_id}/cancel`), `Match ${m.match_id} cancelled.`);

  const venues = lookups?.venues || [];

  return (
    <>
      <h2>Fixtures and draw</h2>
      <label>Tournament
        <select value={tid} onChange={(e) => { setParams(e.target.value ? { t: e.target.value } : {}); setError(null); setNotice(null); }}>
          <option value="">choose a tournament...</option>
          {lookups?.tournaments.map((t) => (
            <option key={t.tournament_id} value={t.tournament_id}>{t.name} ({t.format.replace('_', ' ')}, {t.status})</option>
          ))}
        </select>
      </label>
      <ErrorBox error={loadError || error} />
      {notice && <div className="success-box">{notice}</div>}

      {tournament && (
        <>
          {tournament.format === 'knockout' && tournament.status === 'upcoming' && (
            <article>
              <header><strong>Knockout draw</strong></header>
              <p>
                Seeds follow each entry's best player ranking. Round 1 pairs seed 1 v last, 2 v second-last, and so on,
                filling the venue's courts first.
              </p>
              <p>Entries: {entrants?.map((e) => `${e.seed ? `[${e.seed}] ` : ''}${e.name}`).join(', ') || 'none yet'}</p>
              <div className="grid">
                <label>Venue
                  <select value={draw.venue_id} onChange={(e) => setDraw({ ...draw, venue_id: e.target.value })}>
                    <option value="">choose...</option>
                    {venues.map((v) => <option key={v.venue_id} value={v.venue_id}>{v.name} ({v.courts} courts)</option>)}
                  </select>
                </label>
                <label>First match
                  <input type="datetime-local" value={draw.start} onChange={(e) => setDraw({ ...draw, start: e.target.value })} />
                </label>
              </div>
              <div className="actions">
                <button className="secondary" onClick={() => run(() => api.post(`/tournaments/${tid}/seed`), 'Entries seeded.')}>Seed entries</button>
                <button onClick={() => run(() => api.post(`/tournaments/${tid}/draw`, draw), 'Draw made: round 1 is scheduled.')}>Make the draw</button>
              </div>
            </article>
          )}

          <article>
            <header><strong>Schedule a match</strong></header>
            <form onSubmit={schedule}>
              <div className="grid">
                <label>Home
                  <select value={form.home} onChange={set('home')} required>
                    <option value="">choose...</option>
                    {entrants?.map((e) => <option key={e.team_id} value={e.team_id}>{e.name}</option>)}
                  </select>
                </label>
                <label>Away
                  <select value={form.away} onChange={set('away')} required>
                    <option value="">choose...</option>
                    {entrants?.map((e) => <option key={e.team_id} value={e.team_id}>{e.name}</option>)}
                  </select>
                </label>
                <label>Round<input type="number" min="1" value={form.round_no} onChange={set('round_no')} /></label>
              </div>
              <div className="grid">
                <label>Venue
                  <select value={form.venue_id} onChange={set('venue_id')} required>
                    <option value="">choose...</option>
                    {venues.map((v) => <option key={v.venue_id} value={v.venue_id}>{v.name} ({v.courts} courts)</option>)}
                  </select>
                </label>
                <label>Court<input type="number" min="1" value={form.court_no} onChange={set('court_no')} /></label>
                <label>Date and time<input type="datetime-local" value={form.datetime} onChange={set('datetime')} required /></label>
              </div>
              <div className="actions">
                <button type="submit">Schedule</button>
                <button type="button" className="outline" disabled={!form.venue_id || !form.datetime} onClick={checkCourts}>
                  Which courts are free?
                </button>
              </div>
              {freeCourts && <p>Free courts at that time: {freeCourts.length ? freeCourts.join(', ') : 'none'}</p>}
            </form>
          </article>

          <figure>
            <table className="striped">
              <thead>
                <tr><th>#</th><th>Round</th><th>When</th><th>Match</th><th>Venue / court</th><th>Status</th><th></th></tr>
              </thead>
              <tbody>
                {matches?.map((m) => edit?.match_id === m.match_id ? (
                  <tr key={m.match_id}>
                    <td>{m.match_id}</td><td>{m.round_no}</td>
                    <td><input type="datetime-local" value={toInput(edit.match_datetime)}
                               onChange={(e) => setEdit({ ...edit, match_datetime: e.target.value })} /></td>
                    <td>{m.home_entry} v {m.away_entry}</td>
                    <td>
                      <select value={edit.venue_id} onChange={(e) => setEdit({ ...edit, venue_id: e.target.value })}>
                        {venues.map((v) => <option key={v.venue_id} value={v.venue_id}>{v.name}</option>)}
                      </select>
                      <input type="number" min="1" value={edit.court_no} onChange={(e) => setEdit({ ...edit, court_no: e.target.value })} />
                    </td>
                    <td>{m.status}</td>
                    <td className="row-actions">
                      <button className="small" onClick={saveEdit}>Save</button>
                      <button className="outline secondary small" onClick={() => setEdit(null)}>Back</button>
                    </td>
                  </tr>
                ) : (
                  <tr key={m.match_id}>
                    <td>{m.match_id}</td><td>{m.round_no}</td><td>{show(m.match_datetime)}</td>
                    <td>{m.home_entry} v {m.away_entry}</td>
                    <td>{m.venue}, court {m.court_no}</td>
                    <td>{m.status === 'completed' ? <strong>{m.home_score} - {m.away_score}</strong> : m.status}</td>
                    <td className="row-actions">
                      {m.status === 'scheduled' && <>
                        <Link to={`/results?match=${m.match_id}`}>Result</Link>
                        <button className="outline small" onClick={() => setEdit({ match_id: m.match_id, match_datetime: m.match_datetime, venue_id: m.venue_id, court_no: m.court_no })}>Reschedule</button>
                        <button className="outline secondary small" onClick={() => cancel(m)}>Cancel</button>
                      </>}
                      {m.status === 'completed' && <Link to={`/results?match=${m.match_id}`}>Stats</Link>}
                    </td>
                  </tr>
                ))}
                {matches?.length === 0 && <tr><td colSpan="7">No matches yet.</td></tr>}
              </tbody>
            </table>
          </figure>
        </>
      )}
    </>
  );
}
