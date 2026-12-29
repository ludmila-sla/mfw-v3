import { useCallback, useEffect, useState } from "react";

export function useLoad<T>(load: () => Promise<{ data?: T; error?: { message: string } }>, deps: unknown[]) {
  const [state, setState] = useState<{ data?: T; error?: string }>({});
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let current = true;
    setState({});
    load().then(
      ({ data, error }) => current && setState({ data, error: error?.message }),
      () => current && setState({ error: "Sem conexão com o serviço." }),
    );
    return () => void (current = false);
  }, [...deps, attempt]);

  return { ...state, retry: useCallback(() => setAttempt((value) => value + 1), []) };
}
