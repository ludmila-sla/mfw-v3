"use client";

import { useEffect, useState, useTransition } from "react";
import type { Schemas } from "@mfw/contracts";
import { addChapter, deleteChapter, openChapter, orderChapters, saveChapter } from "@/app/(site)/estudio/actions";
import { isEmptyChapter, move, newId, parseStored, removeBlock, updateBlock } from "@/lib/blocks";
import { readStored, writeStored } from "@/lib/storage";

type Summary = Schemas["OwnChapter"];
type Draft = Schemas["DraftChapter"];

const labels = { draft: "rascunho", changed: "alterações não publicadas", published: "publicado" };

export function Editor({ slug, chapters, initial }: { slug: string; chapters: Summary[]; initial?: Draft }) {
  const [list, setList] = useState(chapters);
  const [chapter, setChapter] = useState<Draft>();
  const [server, setServer] = useState<Draft>();
  const [status, setStatus] = useState("");
  const [pending, start] = useTransition();
  const key = (id: string) => `mfw:draft:${slug}:${id}`;

  const show = (next?: Draft) => {
    setServer(next);
    if (!next) return setChapter(undefined);
    const local = parseStored(readStored(key(next.id)));
    if (local && (local.title !== next.title || JSON.stringify(local.blocks) !== JSON.stringify(next.blocks))) {
      setChapter({ ...next, ...local });
      setStatus("Rascunho recuperado deste navegador.");
    } else setChapter(next);
  };

  useEffect(() => show(initial), []);

  const edit = (change: Partial<Draft>) => {
    if (!chapter) return;
    const next = { ...chapter, ...change };
    setChapter(next);
    const stored = writeStored(key(next.id), { title: next.title, blocks: next.blocks, version: next.version });
    setStatus(stored ? "Rascunho salvo neste navegador." : "Não foi possível salvar o rascunho. Copie o texto antes de sair desta página.");
  };

  const forget = (id: string) => writeStored(key(id), null);

  const select = (id: string) =>
    start(async () => {
      setStatus("");
      const reply = await openChapter(slug, id);
      if (reply.chapter) show(reply.chapter);
      else setStatus(reply.message ?? "");
    });

  const add = () =>
    start(async () => {
      const reply = await addChapter(slug);
      if (!reply.chapter) return setStatus(reply.message ?? "");
      const { id, title, status: state } = reply.chapter;
      setList((current) => [...current, { id, title, status: state }]);
      setStatus("");
      show({ ...reply.chapter, blocks: [{ id: newId(), text: "" }] });
    });

  const save = (publish: boolean) =>
    start(async () => {
      if (!chapter) return;
      const { id, title, blocks, version } = chapter;
      const reply = await saveChapter(slug, id, { title, blocks, version }, publish);
      if (!reply.chapter) return setStatus(reply.message ?? "");
      forget(id);
      setServer(reply.chapter);
      setChapter(reply.chapter);
      setList((current) => current.map((c) => (c.id === id ? { id, title: reply.chapter!.title, status: reply.chapter!.status } : c)));
      setStatus(reply.message ?? (publish ? "Capítulo publicado." : "Capítulo salvo."));
    });

  const remove = (id: string) =>
    start(async () => {
      if (!window.confirm("Excluir este capítulo? Esta ação não pode ser desfeita.")) return;
      const reply = await deleteChapter(slug, id);
      if (reply.message) return setStatus(reply.message);
      forget(id);
      setList((current) => current.filter((c) => c.id !== id));
      show(undefined);
    });

  const reorder = (id: string, delta: -1 | 1) =>
    start(async () => {
      const next = move(list, id, delta);
      const reply = await orderChapters(slug, next.map((c) => c.id));
      if (reply.message) return setStatus(reply.message);
      setList(next);
    });

  return (
    <div className="editor">
      <aside className="card stack">
        <h2>Capítulos</h2>
        <ol className="toc">
          {list.map((c, i) => (
            <li key={c.id} className="row" style={{ flexWrap: "nowrap", gap: ".25rem" }}>
              <button type="button" className="chip" aria-pressed={c.id === chapter?.id} style={{ flex: 1, textAlign: "left", minWidth: 0 }} title={labels[c.status]} onClick={() => select(c.id)}>
                {c.title || "Sem título"}
              </button>
              <button type="button" className="btn btn-small" disabled={pending || i === 0} aria-label={`Subir capítulo ${c.title}`} onClick={() => reorder(c.id, -1)}>↑</button>
              <button type="button" className="btn btn-small" disabled={pending || i === list.length - 1} aria-label={`Descer capítulo ${c.title}`} onClick={() => reorder(c.id, 1)}>↓</button>
            </li>
          ))}
        </ol>
        <button type="button" className="btn" disabled={pending} onClick={add}>Novo capítulo</button>
      </aside>

      {chapter ? (
        <div className="stack">
          <p className="muted">Situação: {labels[chapter.status]}</p>
          <input className="input" aria-label="Título do capítulo" value={chapter.title} maxLength={120} onChange={(e) => edit({ title: e.target.value })} />
          {chapter.blocks.map((block, i) => (
            <div key={block.id} className="block">
              <textarea className="input" rows={3} aria-label={`Parágrafo ${i + 1}`} value={block.text} onChange={(e) => edit({ blocks: updateBlock(chapter.blocks, block.id, e.target.value) })} />
              <div className="block-actions">
                <button type="button" className="btn btn-small" disabled={i === 0} aria-label={`Subir parágrafo ${i + 1}`} onClick={() => edit({ blocks: move(chapter.blocks, block.id, -1) })}>↑</button>
                <button type="button" className="btn btn-small" disabled={i === chapter.blocks.length - 1} aria-label={`Descer parágrafo ${i + 1}`} onClick={() => edit({ blocks: move(chapter.blocks, block.id, 1) })}>↓</button>
                <button type="button" className="btn btn-small" aria-label={`Remover parágrafo ${i + 1}`} onClick={() => edit({ blocks: removeBlock(chapter.blocks, block.id) })}>×</button>
              </div>
            </div>
          ))}
          <div className="row">
            <button type="button" className="btn" onClick={() => edit({ blocks: [...chapter.blocks, { id: newId(), text: "" }] })}>Novo parágrafo</button>
            <button type="button" className="btn" disabled={pending} onClick={() => save(false)}>Salvar</button>
            <button type="button" className="btn btn-primary" disabled={pending || isEmptyChapter(chapter)} onClick={() => save(true)}>Publicar capítulo</button>
            <button type="button" className="btn" disabled={pending} onClick={() => remove(chapter.id)}>Excluir capítulo</button>
            {server && chapter !== server && (
              <button type="button" className="btn btn-small" onClick={() => { forget(server.id); setChapter(server); setStatus("Rascunho local descartado."); }}>Descartar rascunho local</button>
            )}
          </div>
          {isEmptyChapter(chapter) && <p className="muted">Escreva algo antes de publicar este capítulo.</p>}
          <p className="muted" role="status">{status}</p>
        </div>
      ) : (
        <div className="empty">{list.length ? "Escolha um capítulo." : "Crie o primeiro capítulo."}<p role="status">{status}</p></div>
      )}
    </div>
  );
}
