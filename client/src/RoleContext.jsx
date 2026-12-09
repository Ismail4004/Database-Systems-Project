// Who is using the app: the admin, or the contact of one entry.
// There are no passwords or user table on purpose (stays at 8 tables); this is
// stated as a limitation in the report. The choice is kept in localStorage.
import { createContext, useContext, useState } from 'react';

const RoleContext = createContext(null);

export function RoleProvider({ children }) {
  const [role, setRoleState] = useState(() => {
    try { return JSON.parse(localStorage.getItem('role')) || { kind: 'admin' }; }
    catch { return { kind: 'admin' }; }
  });
  const setRole = (r) => { localStorage.setItem('role', JSON.stringify(r)); setRoleState(r); };
  return <RoleContext.Provider value={{ role, setRole }}>{children}</RoleContext.Provider>;
}

// role = { kind: 'admin' }  or  { kind: 'entry', teamId, teamName }
export const useRole = () => useContext(RoleContext);
