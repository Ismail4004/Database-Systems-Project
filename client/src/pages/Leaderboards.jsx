// S9 Leaderboards. Owner: C (Ismail). SQL and CRUD: PROJECT_GUIDE.md section 4 (S9).
// Top 10 players per tournament and stat type, from v_top_performers.
import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import ErrorBox from '../components/ErrorBox.jsx';
import { useApi } from '../useApi.js';

export default function Leaderboards() {
  const [params, setParams] = useSearchParams();
  const tid = params.get('t') || '';
  const stat = params.get('stat') || '';
  const { data: lookups } = useApi('/lookups');
  const { data: types } = useApi(tid ? `/tournaments/${tid}/stat-types` : null);
  const { data: board, error } = useApi(tid && stat ? `/tournaments/${tid}/leaderboard?stat=${stat}` : null);

  // pick the first stat type once a tournament is chosen
  useEffect(() => {
    if (tid && types?.length && !types.includes(stat)) setParams({ t: tid, stat: types[0] }, { replace: true });
  }, [tid, types, stat, setParams]);

  return (
    <>
      <h2>Leaderboards</h2>
      <div className="grid">
        <label>Tournament
          <select value={tid} onChange={(e) => setParams(e.target.value ? { t: e.target.value } : {})}>
            <option value="">choose a tournament...</option>
            {lookups?.tournaments.map((t) => <option key={t.tournament_id} value={t.tournament_id}>{t.name}</option>)}
          </select>
        </label>
        <label>Stat
          <select value={stat} onChange={(e) => setParams({ t: tid, stat: e.target.value })} disabled={!types?.length}>
            {types?.map((s) => <option key={s} value={s}>{s.replace('_', ' ')}</option>)}
          </select>
        </label>
      </div>
      <ErrorBox error={error} />
      {tid && types?.length === 0 && <p>No stats recorded in this tournament yet.</p>}

      {board && types?.includes(stat) && (
        <table className="striped">
          <thead><tr><th>Rank</th><th>Player</th><th>Entry</th><th>Total {stat.replace('_', ' ')}</th></tr></thead>
          <tbody>
            {board.map((r) => (
              <tr key={r.player_id}><td>{r.rank}</td><td>{r.player}</td><td>{r.team}</td><td><strong>{r.total}</strong></td></tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  );
}
