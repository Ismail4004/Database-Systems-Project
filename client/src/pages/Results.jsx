// S8 Record result (admin). Owner: B (Junaid). SQL and CRUD: PROJECT_GUIDE.md section 4 (S8).
// The score, the umpire and the player stats are saved in ONE transaction
// (sp_record_result + INSERT match_stat): if anything is rejected, nothing is
// saved. trg_update_standings then updates the points table. Stats of a
// completed match can be added, corrected or deleted afterwards.
import { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { api } from '../api.js';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

// stat types that make sense for each kind of score (the CHECK on match_stat lists them all)
const STAT_TYPES = {
  goals: ['goals', 'assists'],
  runs: ['runs', 'wickets', 'catches'],
  points: ['points', 'rebounds'],
  sets: ['aces', 'double_faults', 'sets_won'],
  rubbers: ['aces', 'double_faults', 'sets_won', 'rubbers_won'],
};
const NEW_STAT = { player_id: '', stat_type: '', stat_value: '' };

// Without ?match=: pick a tournament, then a match
function MatchPicker({ setParams }) {
  const [tid, setTid] = useState('');
  const { data: lookups } = useApi('/lookups');
  const { data: matches } = useApi(tid ? `/tournaments/${tid}/matches` : null);
  return (
    <>
      <label>Tournament
        <select value={tid} onChange={(e) => setTid(e.target.value)}>
          <option value="">choose a tournament...</option>
          {lookups?.tournaments.map((t) => <option key={t.tournament_id} value={t.tournament_id}>{t.name}</option>)}
        </select>
      </label>
      {tid && (
        <table className="striped">
          <thead><tr><th>When</th><th>Match</th><th>Status</th><th></th></tr></thead>
          <tbody>
            {matches?.filter((m) => m.status !== 'cancelled').map((m) => (
              <tr key={m.match_id}>
                <td>{m.match_datetime.slice(0, 16)}</td><td>{m.home_entry} v {m.away_entry}</td>
                <td>{m.status === 'completed' ? `${m.home_score} - ${m.away_score}` : m.status}</td>
                <td className="row-actions">
                  <button className="outline small" onClick={() => setParams({ match: m.match_id })}>
                    {m.status === 'completed' ? 'Stats' : 'Record result'}
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  );
}

function StatRow({ stat, players, types, onChange, onRemove }) {
  const set = (k) => (e) => onChange({ ...stat, [k]: e.target.value });
  return (
    <div className="grid stat-row">
      <select value={stat.player_id} onChange={set('player_id')} required aria-label="Player">
        <option value="">player...</option>
        {players.map((p) => <option key={p.player_id} value={p.player_id}>{p.name} ({p.entry})</option>)}
      </select>
      <select value={stat.stat_type} onChange={set('stat_type')} required aria-label="Stat">
        <option value="">stat...</option>
        {types.map((t) => <option key={t}>{t}</option>)}
      </select>
      <input type="number" min="0" value={stat.stat_value} onChange={set('stat_value')} placeholder="value" required aria-label="Value" />
      {onRemove && <button type="button" className="outline secondary" onClick={onRemove}>Remove</button>}
    </div>
  );
}

export default function Results() {
  const { role } = useRole();
  const [params, setParams] = useSearchParams();
  const matchId = params.get('match');
  const { data: m, error: loadError, reload } = useApi(matchId ? `/matches/${matchId}` : null);
  const [result, setResult] = useState({ home_score: '', away_score: '', umpire: '' });
  const [stats, setStats] = useState([]);
  const [extra, setExtra] = useState(NEW_STAT);
  const [values, setValues] = useState({});          // edited values of existing stats
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);

  if (role.kind !== 'admin') return <p>Results are recorded by the admin.</p>;

  const run = async (fn, ok) => {
    setError(null); setNotice(null);
    try { await fn(); setNotice(ok); reload(); return true; }
    catch (err) { setError(err); return false; }
  };

  const save = async (e) => {
    e.preventDefault();
    if (await run(() => api.post(`/matches/${matchId}/result`, { ...result, stats }),
                  'Result saved. The standings and leaderboards are updated.')) setStats([]);
  };

  const key = (s) => `${s.player_id}/${s.stat_type}`;
  const types = m ? STAT_TYPES[m.score_unit] : [];

  return (
    <>
      <h2>Record result</h2>
      {!matchId && <MatchPicker setParams={setParams} />}
      <ErrorBox error={loadError || error} />
      {notice && <div className="success-box">{notice}</div>}

      {m && (
        <>
          <p>
            <Link to={`/fixtures?t=${m.tournament_id}`}>&larr; {m.tournament}</Link>
          </p>
          <article>
            <header>
              <strong>{m.home_entry} v {m.away_entry}</strong>
              <br /><small>{m.sport}, round {m.round_no}, {m.match_datetime.slice(0, 16)}, {m.venue} court {m.court_no}</small>
            </header>

            {m.status === 'scheduled' && (
              <form onSubmit={save}>
                <div className="grid">
                  <label>{m.home_entry} ({m.score_unit})
                    <input type="number" min="0" value={result.home_score} onChange={(e) => setResult({ ...result, home_score: e.target.value })} required />
                  </label>
                  <label>{m.away_entry} ({m.score_unit})
                    <input type="number" min="0" value={result.away_score} onChange={(e) => setResult({ ...result, away_score: e.target.value })} required />
                  </label>
                  <label>Umpire
                    <input value={result.umpire} onChange={(e) => setResult({ ...result, umpire: e.target.value })} required />
                  </label>
                </div>
                {(!m.allows_draw || m.format === 'knockout') && <small>No draws in this match: one side must win.</small>}

                <h4>Player stats</h4>
                {stats.map((s, i) => (
                  <StatRow key={i} stat={s} players={m.players} types={types}
                    onChange={(ns) => setStats(stats.map((x, j) => (j === i ? ns : x)))}
                    onRemove={() => setStats(stats.filter((_, j) => j !== i))} />
                ))}
                <div className="actions">
                  <button type="button" className="outline" onClick={() => setStats([...stats, NEW_STAT])}>Add a stat</button>
                  <button type="submit">Save result and stats</button>
                </div>
              </form>
            )}

            {m.status === 'completed' && (
              <>
                <h3>{m.home_score} - {m.away_score} <small>({m.score_unit}, umpire {m.umpire_name})</small></h3>
                <p><small>A completed result is locked by trg_a_lock_completed_match. Its stats can still be corrected.</small></p>
                <table className="striped">
                  <thead><tr><th>Player</th><th>Stat</th><th>Value</th><th></th></tr></thead>
                  <tbody>
                    {m.stats.map((s) => (
                      <tr key={key(s)}>
                        <td>{s.player}</td><td>{s.stat_type}</td>
                        <td><input type="number" min="0" value={values[key(s)] ?? s.stat_value}
                                   onChange={(e) => setValues({ ...values, [key(s)]: e.target.value })} /></td>
                        <td className="row-actions">
                          <button className="outline small" onClick={() => run(
                            () => api.put(`/matches/${matchId}/stats/${s.player_id}/${s.stat_type}`, { stat_value: values[key(s)] ?? s.stat_value }),
                            'Stat corrected.')}>Save</button>
                          <button className="outline secondary small" onClick={() => run(
                            () => api.del(`/matches/${matchId}/stats/${s.player_id}/${s.stat_type}`), 'Stat deleted.')}>Delete</button>
                        </td>
                      </tr>
                    ))}
                    {m.stats.length === 0 && <tr><td colSpan="4">No stats recorded.</td></tr>}
                  </tbody>
                </table>
                <form onSubmit={async (e) => {
                  e.preventDefault();
                  if (await run(() => api.post(`/matches/${matchId}/stats`, extra), 'Stat added.')) setExtra(NEW_STAT);
                }}>
                  <StatRow stat={extra} players={m.players} types={types} onChange={setExtra} />
                  <button type="submit" className="outline">Add stat</button>
                </form>
              </>
            )}

            {m.status === 'cancelled' && <p>This match was cancelled.</p>}
          </article>
        </>
      )}
    </>
  );
}
