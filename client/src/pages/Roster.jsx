// S5 Roster. Owner: A (Omer). SQL and CRUD: PROJECT_GUIDE.md section 4 (S5).
import Placeholder from '../components/Placeholder.jsx';

export default function Roster() {
  return (
    <>
      <h2>Roster</h2>
      <Placeholder id="S5" title="Roster" owner="A (Omer)">
        <p>An entry's players: add, edit, remove. The roster-limit trigger rejects a player beyond the discipline's size.</p>
      </Placeholder>
    </>
  );
}
