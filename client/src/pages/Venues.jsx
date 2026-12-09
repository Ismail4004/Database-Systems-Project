// S3 Venues (admin). Owner: A (Omer). SQL and CRUD: PROJECT_GUIDE.md section 4 (S3).
// C R U D on venue. Deleting a venue that has matches is refused by FK RESTRICT.
import { useState } from 'react';
import { api } from '../api.js';
import { useApi } from '../useApi.js';
import { useRole } from '../RoleContext.jsx';
import ErrorBox from '../components/ErrorBox.jsx';

const EMPTY = { name: '', city: '', capacity: '', courts: '1', surface: '' };
const SURFACES = ['synthetic', 'clay', 'grass', 'hard'];

export default function Venues() {
  const { role } = useRole();
  const { data, error: loadError, reload } = useApi('/venues');
  const [form, setForm] = useState(EMPTY);
  const [editing, setEditing] = useState(null);       // venue_id being edited, or null when adding
  const [error, setError] = useState(null);
  const [notice, setNotice] = useState(null);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  if (role.kind !== 'admin') return <p>Venues are managed by the admin.</p>;

  const reset = () => { setForm(EMPTY); setEditing(null); };

  const save = async (e) => {
    e.preventDefault(); setError(null); setNotice(null);
    try {
      if (editing) await api.put(`/venues/${editing}`, form);
      else await api.post('/venues', form);
      setNotice(editing ? `Saved ${form.name}.` : `Added ${form.name}.`);
      reset(); reload();
    } catch (err) { setError(err); }
  };

  const edit = (v) => {
    setEditing(v.venue_id); setError(null); setNotice(null);
    setForm({ name: v.name, city: v.city, capacity: String(v.capacity), courts: String(v.courts), surface: v.surface || '' });
  };

  const remove = async (v) => {
    if (!window.confirm(`Delete ${v.name}?`)) return;
    setError(null); setNotice(null);
    try { await api.del(`/venues/${v.venue_id}`); setNotice(`Deleted ${v.name}.`); reload(); }
    catch (err) { setError(err); }
  };

  return (
    <>
      <h2>Venues</h2>
      <ErrorBox error={loadError || error} />
      {notice && <div className="success-box">{notice}</div>}

      <form onSubmit={save}>
        <fieldset className="grid">
          <label>Name<input value={form.name} onChange={set('name')} required /></label>
          <label>City<input value={form.city} onChange={set('city')} required /></label>
          <label>Capacity<input type="number" value={form.capacity} onChange={set('capacity')} required /></label>
          <label>Courts<input type="number" value={form.courts} onChange={set('courts')} required /></label>
          <label>Surface
            <select value={form.surface} onChange={set('surface')}>
              <option value="">not recorded</option>
              {SURFACES.map((s) => <option key={s}>{s}</option>)}
            </select>
          </label>
        </fieldset>
        <div className="actions">
          <button type="submit">{editing ? 'Save changes' : 'Add venue'}</button>
          {editing && <button type="button" className="secondary" onClick={reset}>Cancel</button>}
        </div>
      </form>

      <figure>
        <table className="striped">
          <thead>
            <tr><th>Name</th><th>City</th><th>Capacity</th><th>Courts</th><th>Surface</th><th>Matches</th><th></th></tr>
          </thead>
          <tbody>
            {data?.map((v) => (
              <tr key={v.venue_id}>
                <td>{v.name}</td><td>{v.city}</td><td>{v.capacity}</td><td>{v.courts}</td>
                <td>{v.surface || '-'}</td><td>{v.matches}</td>
                <td className="row-actions">
                  <button className="outline small" onClick={() => edit(v)}>Edit</button>
                  <button className="outline secondary small" onClick={() => remove(v)}>Delete</button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </figure>
    </>
  );
}
