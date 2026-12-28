"use client";

import { useState } from "react";
import { addToList } from "@/app/(site)/biblioteca/actions";

export function ListPicker({ slug, lists }: { slug: string; lists: { id: string; name: string }[] }) {
  const [notice, setNotice] = useState("");

  const add = async (listId: string) => {
    if (!listId) return;
    setNotice((await addToList(listId, slug)) ? "Adicionado à lista" : "Não foi possível adicionar.");
  };

  if (!lists.length) return null;
  return (
    <>
      <select className="input" aria-label="Adicionar a uma lista" value="" onChange={(e) => add(e.target.value)}>
        <option value="">Adicionar a uma lista</option>
        {lists.map((list) => <option key={list.id} value={list.id}>{list.name}</option>)}
      </select>
      <span className="muted" role="status">{notice}</span>
    </>
  );
}
