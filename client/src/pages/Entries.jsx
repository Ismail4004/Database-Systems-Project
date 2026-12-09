// S4 Entries. Owner: A (Omer). SQL and CRUD: PROJECT_GUIDE.md section 4 (S4).
// An entry is a team, a doubles pair or a singles player. The admin adds and
// deletes entries; an entry's contact can edit only their own entry.
import { useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api.js';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

const EMPTY = { sport_id: '', name: '', city: '', manager_name: '', manager_email: '' };

export default function Entries() {
  const { role } = useRole();
  const isAdmin = role.kind === 'admin';
  const { data, error: loadError, reload } = useApi('/entries');
  const { data: lookups } = useApi('/lookups');
  const [form, setForm] = useState(EMPTY);
  const [editing, setEditing] = useState(null);
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);
  const [sportFilter, setSportFilter] = useState('');
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  const canEdit = (t) => isAdmin || t.team_id === role.teamId;
  const reset = () => { setForm(EMPTY); setEditing(null); };

  const save = async (e) => {
    e.preventDefault(); setError(null); setNotice(null);
    try {
      if (editing) await api.put(`/entries/${editing}`, form);
      else await api.post('/entries', form);
      setNotice(editing ? `Saved ${form.name}.` : `Added ${form.name}.`);
      reset(); reload();
    } catch (err) { setError(err); }
  };

  const edit = (t) => {
    setEditing(t.team_id); setError(null); setNotice(null);
    setForm({ sport_id: String(t.sport_id), name: t.name, city: t.city,
              manager_name: t.manager_name, manager_email: t.manager_email });
  };

  const remove = async (t) => {
    if (!window.confirm(`Delete ${t.name} and its players?`)) return;
    setError(null); setNotice(null);
    try { await api.del(`/entries/${t.team_id}`); setNotice(`Deleted ${t.name}.`); reload(); }
    catch (err) { setError(err); }
  };

  const rows = data?.filter((t) => !sportFilter || String(t.sport_id) === sportFilter);
  const showForm = isAdmin || editing;

  return (
    <>
      <h2>Entries</h2>
      <p>Teams, doubles pairs and singles players. Each entry plays in one discipline.</p>
      <ErrorBox error={loadError || error} />
      {notice && <div className="success-box">{notice}</div>}

      {showForm && (
        <form onSubmit={save}>
          <fieldset className="grid">
            <label>Discipline
              <select value={form.sport_id} onChange={set('sport_id')} required disabled={!!editing}>
                <option value="">choose...</option>
                {lookups?.sports.map((s) => <option key={s.sport_id} value={s.sport_id}>{s.name}</option>)}
              </select>
            </label>
            <label>Name<input value={form.name} onChange={set('name')} required /></label>
            <label>City<input value={form.city} onChange={set('city')} required /></label>
          </fieldset>
          <fieldset className="grid">
            <label>Contact name<input value={form.manager_name} onChange={set('manager_name')} required /></label>
            <label>Contact email<input type="email" value={form.manager_email} onChange={set('manager_email')} required /></label>
          </fieldset>
          <div className="actions">
            <button type="submit">{editing ? 'Save changes' : 'Add entry'}</button>
            {editing && <button type="button" className="secondary" onClick={reset}>Cancel</button>}
          </div>
          {editing && <small>The discipline can't be changed once the entry exists.</small>}
        </form>
      )}

      <label>Show
        <select value={sportFilter} onChange={(e) => setSportFilter(e.target.value)}>
          <option value="">all disciplines</option>
          {lookups?.sports.map((s) => <option key={s.sport_id} value={s.sport_id}>{s.name}</option>)}
        </select>
      </label>

      <figure>
        <table className="striped">
          <thead>
            <tr><th>Entry</th><th>Discipline</th><th>City</th><th>Contact</th><th>Players</th><th></th></tr>
          </thead>
          <tbody>
            {rows?.map((t) => (
              <tr key={t.team_id}>
                <td>{t.name}</td><td>{t.discipline}</td><td>{t.city}</td>
                <td>{t.manager_name}<br /><small>{t.manager_email}</small></td>
                <td>{t.players} / {t.max_roster}</td>
                <td className="row-actions">
                  <Link to={`/roster?team=${t.team_id}`}>Players</Link>
                  {canEdit(t) && <button className="outline small" onClick={() => edit(t)}>Edit</button>}
                  {isAdmin && <button className="outline secondary small" onClick={() => remove(t)}>Delete</button>}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </figure>
    </>
  );
}
