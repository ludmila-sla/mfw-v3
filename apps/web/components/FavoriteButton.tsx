"use client";

import { useEffect, useState } from "react";
import { setFavorite } from "@/app/(site)/biblioteca/actions";
import { FAVORITES_KEY, parseFavorites, toggleFavorite } from "@/lib/shelf";
import { readStored, writeStored } from "@/lib/storage";

export function FavoriteButton({ slug, saved }: { slug: string; saved?: boolean }) {
  const [active, setActive] = useState(saved ?? false);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    if (saved === undefined) setActive(parseFavorites(readStored(FAVORITES_KEY)).includes(slug));
  }, [slug, saved]);

  const toggle = async () => {
    if (saved === undefined) {
      const next = toggleFavorite(parseFavorites(readStored(FAVORITES_KEY)), slug);
      if (writeStored(FAVORITES_KEY, next)) setActive(next.includes(slug));
      return;
    }
    const done = await setFavorite(slug, !active);
    setFailed(!done);
    if (done) setActive(!active);
  };

  return (
    <>
      <button type="button" className="btn" aria-pressed={active} onClick={toggle}>
        {active ? "★ Favorito" : "☆ Favoritar"}
      </button>
      {failed && <span role="alert">Não foi possível salvar.</span>}
    </>
  );
}
