import { NavLink, Outlet } from 'react-router-dom';
import { useRole } from '../RoleContext.jsx';
import { useApi } from '../useApi.js';

// Screens and who can see them. adminOnly screens are hidden from entry contacts.
export const SCREENS = [
  { path: '/',             label: 'Dashboard',     adminOnly: false },
  { path: '/tournaments',  label: 'Tournaments',   adminOnly: false },
  { path: '/entries',      label: 'Entries',       adminOnly: false },
  { path: '/roster',       label: 'Roster',        adminOnly: false },
  { path: '/venues',       label: 'Venues',        adminOnly: true },
  { path: '/fixtures',     label: 'Fixtures',      adminOnly: true },
  { path: '/results',      label: 'Results',       adminOnly: true },
  { path: '/leaderboards', label: 'Leaderboards',  adminOnly: false },
];

function RoleSwitcher() {
  const { role, setRole } = useRole();
  const { data } = useApi('/lookups');
  const value = role.kind === 'admin' ? 'admin' : String(role.teamId);

  const change = (e) => {
    const v = e.target.value;
    if (v === 'admin') return setRole({ kind: 'admin' });
    const team = data.teams.find((t) => String(t.team_id) === v);
    setRole({ kind: 'entry', teamId: team.team_id, teamName: team.name });
  };

  return (
    <select className="role" value={value} onChange={change} aria-label="Acting as">
      <option value="admin">Admin</option>
      {data?.teams.map((t) => (
        <option key={t.team_id} value={t.team_id}>Contact: {t.name} ({t.sport})</option>
      ))}
    </select>
  );
}

export default function Layout() {
  const { role } = useRole();
  const visible = SCREENS.filter((s) => role.kind === 'admin' || !s.adminOnly);
  return (
    <>
      <header className="container">
        <nav>
          <ul><li><strong>Tournament Manager</strong></li></ul>
          <ul>
            {visible.map((s) => (
              <li key={s.path}><NavLink to={s.path} end={s.path === '/'}>{s.label}</NavLink></li>
            ))}
            <li className="role"><RoleSwitcher /></li>
          </ul>
        </nav>
      </header>
      <main className="container">
        <Outlet />
      </main>
    </>
  );
}
