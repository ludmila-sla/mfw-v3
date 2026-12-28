"use client";

import Link from "next/link";
import { useCallback, useEffect, useState, type FormEvent } from "react";
import type { Schemas } from "@mfw/contracts";
import { deleteComment, loadComments, postComment, setLike } from "@/app/ler/actions";

type Comment = Schemas["Comment"];
type Props = {
  slug: string;
  chapterId: string;
  blockIds: string[];
  block?: string;
  member: boolean;
  version: number;
  onChange: (page: Schemas["CommentPage"] | undefined) => void;
};

function Composer({ label, onSend }: { label: string; onSend: (text: string, spoiler: boolean) => Promise<boolean> }) {
  const [busy, setBusy] = useState(false);
  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const text = String(data.get("text")).trim();
    if (!text) return;
    setBusy(true);
    if (await onSend(text, data.get("spoiler") === "on")) form.reset();
    setBusy(false);
  };
  return (
    <form className="stack" onSubmit={submit}>
      <label className="field">
        {label}
        <textarea className="input" name="text" rows={2} maxLength={2000} required />
      </label>
      <div className="row">
        <label className="row"><input type="checkbox" name="spoiler" /> Contém spoiler</label>
        <button className="btn btn-small" disabled={busy}>Publicar</button>
      </div>
    </form>
  );
}

export function Comments({ slug, chapterId, blockIds, block, member, version, onChange }: Props) {
  const [page, setPage] = useState<Schemas["CommentPage"]>();
  const [failure, setFailure] = useState("");
  const [replying, setReplying] = useState("");

  const load = useCallback(async () => {
    const data = await loadComments(slug, chapterId, block);
    setPage(data);
    setFailure(data ? "" : "Comentários indisponíveis.");
    onChange(data);
  }, [slug, chapterId, block, onChange]);

  useEffect(() => {
    load();
  }, [load, version]);

  const more = async () => {
    const data = page?.nextCursor ? await loadComments(slug, chapterId, block, page.nextCursor) : undefined;
    if (data) setPage({ ...data, items: [...(page?.items ?? []), ...data.items] });
  };

  const send = async (text: string, spoiler: boolean, parentId?: string) => {
    const status = await postComment(slug, chapterId, { text, spoiler, ...(parentId ? { parentId } : block && { blockId: block }) });
    if (status !== 201) {
      setFailure(status === 429 ? "Muitos comentários seguidos. Aguarde um minuto." : "Não foi possível publicar.");
      return false;
    }
    setReplying("");
    await load();
    return true;
  };

  const act = async (action: Promise<boolean>) => {
    if (await action) await load();
    else setFailure("Não foi possível concluir.");
  };

  const item = (comment: Comment, root: boolean) => {
    const paragraph = comment.blockId ? blockIds.indexOf(comment.blockId) + 1 : 0;
    return (
      <li key={comment.id}>
        <p className="muted">
          <Link className="link" href={`/perfil/${comment.author.username}`}>{comment.author.name}</Link>
          {comment.byBookAuthor && " · autor da obra"}
          {root && !block && paragraph > 0 && ` · parágrafo ${paragraph}`}
          {comment.changed && " · o trecho mudou"}
        </p>
        {comment.spoiler ? (
          <details><summary>Spoiler: mostrar</summary><p>{comment.text}</p></details>
        ) : (
          <p>{comment.text}</p>
        )}
        <div className="row">
          {member ? (
            <button type="button" className="btn btn-small" aria-pressed={comment.liked} onClick={() => act(setLike(comment.id, !comment.liked))}>
              Curtir ({comment.likes})
            </button>
          ) : (
            <span className="muted">Curtidas: {comment.likes}</span>
          )}
          {member && root && (
            <button type="button" className="btn btn-small" aria-expanded={replying === comment.id} onClick={() => setReplying(replying === comment.id ? "" : comment.id)}>
              Responder
            </button>
          )}
          {member && <Link className="link" href={`/denunciar?tipo=comment&alvo=${comment.id}`}>Denunciar</Link>}
          {comment.canDelete && (
            <button type="button" className="btn btn-small" onClick={() => act(deleteComment(comment.id))}>Apagar</button>
          )}
        </div>
        {replying === comment.id && <Composer label="Sua resposta" onSend={(text, spoiler) => send(text, spoiler, comment.id)} />}
        {!!comment.replies?.length && <ul className="comments">{comment.replies.map((reply) => item(reply, false))}</ul>}
      </li>
    );
  };

  return (
    <div className="stack">
      {member ? (
        <Composer label="Seu comentário" onSend={send} />
      ) : (
        <p className="muted"><Link className="link" href="/entrar">Entre</Link> para comentar.</p>
      )}
      {failure && <p role="alert">{failure}</p>}
      {page && page.items.length === 0 && <p className="muted">Nenhum comentário ainda.</p>}
      {!!page?.items.length && <ul className="comments">{page.items.map((comment) => item(comment, true))}</ul>}
      {page?.nextCursor && <button type="button" className="btn btn-small" onClick={more}>Mais comentários</button>}
    </div>
  );
}
