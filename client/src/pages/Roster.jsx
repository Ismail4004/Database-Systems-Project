// S5 Roster. Owner: A (Omer). SQL and CRUD: PROJECT_GUIDE.md section 4 (S5).
// C R U D on player. trg_roster_limit rejects a player beyond the discipline's
// squad size (e.g. a 3rd player in a doubles pair); FK RESTRICT stops deleting
// a player who has match stats.
import { useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { api } from '../api.js';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

const EMPTY = { name: '', dob: '', position: '', jersey_no: '', ranking: '' };

export default function Roster() {
  const { role } = useRole();
  const [params, setParams] = useSearchParams();
  const teamId = params.get('team') || (role.kind === 'entry' ? String(role.teamId) : '');
  const { data: entries } = useApi('/entries');
  const { data: players, error: loadError, reload } = useApi(teamId ? `/entries/${teamId}/players` : null);
  const [form, setForm] = useState(EMPTY);
  const [editing, setEditing] = useState(null);
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  const entry = entries?.find((t) => String(t.team_id) === teamId);
  const canEdit = role.kind === 'admin' || String(role.teamId) === teamId;
  const reset = () => { setForm(EMPTY); setEditing(null); };

  const pick = (e) => { reset(); setError(null); setNotice(null); setParams(e.target.value ? { team: e.target.value } : {}); };

  const save = async (e) => {
    e.preventDefault(); setError(null); setNotice(null);
    try {
      if (editing) await api.put(`/players/${editing}`, form);
      else await api.post(`/entries/${teamId}/players`, form);
      setNotice(editing ? `Saved ${form.name}.` : `Added ${form.name}.`);
      reset(); reload();
    } catch (err) { setError(err); }
  };

  const edit = (p) => {
    setEditing(p.player_id); setError(null); setNotice(null);
    setForm({ name: p.name, dob: p.dob, position: p.position || '',
              jersey_no: p.jersey_no ?? '', ranking: p.ranking ?? '' });
  };

  const remove = async (p) => {
    if (!window.confirm(`Remove ${p.name}?`)) return;
    setError(null); setNotice(null);
    try { await api.del(`/players/${p.player_id}`); setNotice(`Removed ${p.name}.`); reload(); }
    catch (err) { setError(err); }
  };

  return (
    <>
      <h2>Roster</h2>
      <label>Entry
        <select value={teamId} onChange={pick}>
          <option value="">choose an entry...</option>
          {entries?.map((t) => (
            <option key={t.team_id} value={t.team_id}>{t.name} ({t.discipline})</option>
          ))}
        </select>
      </label>
      <ErrorBox error={loadError || error} />
      {notice && <div className="success-box">{notice}</div>}

      {entry && (
        <>
          <p>
            <strong>{entry.name}</strong>, {entry.discipline}: {players?.length ?? entry.players} of {entry.max_roster} players.
          </p>

          {canEdit && (
            <form onSubmit={save}>
              <fieldset className="grid">
                <label>Name<input value={form.name} onChange={set('name')} required /></label>
                <label>Date of birth<input type="date" value={form.dob} onChange={set('dob')} required /></label>
                <label>Position<input value={form.position} onChange={set('position')} placeholder="optional" /></label>
                <label>Jersey no.<input type="number" value={form.jersey_no} onChange={set('jersey_no')} placeholder="none for tennis" /></label>
                <label>Ranking<input type="number" value={form.ranking} onChange={set('ranking')} placeholder="unranked" /></label>
              </fieldset>
              <div className="actions">
                <button type="submit">{editing ? 'Save changes' : 'Add player'}</button>
                {editing && <button type="button" className="secondary" onClick={reset}>Cancel</button>}
              </div>
            </form>
          )}

          <figure>
            <table className="striped">
              <thead>
                <tr><th>Ranking</th><th>Name</th><th>Position</th><th>Jersey</th><th>Age</th><th></th></tr>
              </thead>
              <tbody>
                {players?.map((p) => (
                  <tr key={p.player_id}>
                    <td>{p.ranking ?? '-'}</td><td>{p.name}</td><td>{p.position || '-'}</td>
                    <td>{p.jersey_no ?? '-'}</td><td>{p.age}</td>
                    <td className="row-actions">
                      {canEdit && <button className="outline small" onClick={() => edit(p)}>Edit</button>}
                      {canEdit && <button className="outline secondary small" onClick={() => remove(p)}>Remove</button>}
                    </td>
                  </tr>
                ))}
                {players?.length === 0 && <tr><td colSpan="6">No players yet.</td></tr>}
              </tbody>
            </table>
          </figure>
        </>
      )}
    </>
  );
}
