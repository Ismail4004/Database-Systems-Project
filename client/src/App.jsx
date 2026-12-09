import { Route, Routes } from 'react-router-dom';
import Layout from './components/Layout.jsx';
import RoleSelect from './pages/RoleSelect.jsx';
import Dashboard from './pages/Dashboard.jsx';
import Venues from './pages/Venues.jsx';
import Entries from './pages/Entries.jsx';
import Roster from './pages/Roster.jsx';
import Tournaments from './pages/Tournaments.jsx';
import Fixtures from './pages/Fixtures.jsx';
import Results from './pages/Results.jsx';
import Leaderboards from './pages/Leaderboards.jsx';

// One route per screen (S1-S9). Add sub-routes (e.g. /tournaments/:id) next to their screen.
export default function App() {
  return (
    <Routes>
      <Route element={<Layout />}>
        <Route path="/start" element={<RoleSelect />} />          {/* S1  C */}
        <Route path="/" element={<Dashboard />} />                {/* S2  C */}
        <Route path="/venues" element={<Venues />} />             {/* S3  A */}
        <Route path="/entries" element={<Entries />} />           {/* S4  A */}
        <Route path="/roster" element={<Roster />} />             {/* S5  A */}
        <Route path="/tournaments/*" element={<Tournaments />} /> {/* S6  C */}
        <Route path="/fixtures" element={<Fixtures />} />         {/* S7  B */}
        <Route path="/results" element={<Results />} />           {/* S8  B */}
        <Route path="/leaderboards" element={<Leaderboards />} /> {/* S9  C */}
        <Route path="*" element={<p>Page not found.</p>} />
      </Route>
    </Routes>
  );
}
