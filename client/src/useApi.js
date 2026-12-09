// Loads data for a screen: const { data, error, loading, reload } = useApi('/lookups');
import { useCallback, useEffect, useState } from 'react';
import { api } from './api.js';

export function useApi(url) {
  const [data, setData] = useState(null);
  const [error, setError] = useState(null);
  const [loading, setLoading] = useState(true);

  const reload = useCallback(async () => {
    if (!url) return;
    setLoading(true);
    try { setData(await api.get(url)); setError(null); }
    catch (e) { setError(e); }
    finally { setLoading(false); }
  }, [url]);

  useEffect(() => { reload(); }, [reload]);
  return { data, error, loading, reload };
}
