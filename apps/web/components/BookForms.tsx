"use client";

import { useActionState } from "react";
import type { Schemas } from "@mfw/contracts";
import { changeState, createBook, publishBook, saveCover, updateBook } from "@/app/(site)/estudio/actions";
import type { FormState } from "@/lib/form";

const initial: FormState = {};
const ages: Schemas["AgeRating"][] = ["Livre", "12+", "14+", "16+", "18+"];

export function BookForm({ categories, book }: { categories: string[]; book?: Schemas["OwnBook"] }) {
  const [state, action, pending] = useActionState(book ? updateBook : createBook, initial);
  const error = (name: string) => state.fields?.[name] && <span role="alert">{state.fields[name]}</span>;
  return (
    <form action={action} key={book?.version}>
      {book && <input type="hidden" name="slug" value={book.slug} />}
      {book && <input type="hidden" name="version" value={book.version} />}
      <label className="field">
        Título
        <input className="input" name="title" defaultValue={book?.title} maxLength={120} required />
        {error("title")}
      </label>
      <label className="field">
        Sinopse
        <textarea className="input" name="synopsis" defaultValue={book?.synopsis} maxLength={2000} rows={4} />
        {error("synopsis")}
      </label>
      <label className="field">
        Categoria
        <select className="input" name="category" defaultValue={book?.category}>
          {categories.map((name) => <option key={name}>{name}</option>)}
        </select>
        {error("category")}
      </label>
      <label className="field">
        Tags (separadas por vírgula)
        <input className="input" name="tags" defaultValue={book?.tags.join(", ")} />
        {error("tags")}
      </label>
      <label className="field">
        Classificação indicativa
        <select className="input" name="age" defaultValue={book?.age}>
          {ages.map((name) => <option key={name}>{name}</option>)}
        </select>
      </label>
      <label className="field">
        Avisos de conteúdo (separados por vírgula)
        <input className="input" name="warnings" defaultValue={book?.warnings.join(", ")} />
        {error("warnings")}
      </label>
      <p role="alert">{state.message}</p>
      <p role="status">{state.done}</p>
      <button className="btn btn-primary" disabled={pending}>{book ? "Salvar dados" : "Criar obra"}</button>
    </form>
  );
}

export function CoverForm({ slug }: { slug: string }) {
  const [state, action, pending] = useActionState(saveCover, initial);
  return (
    <form action={action}>
      <input type="hidden" name="slug" value={slug} />
      <label className="field">
        Capa (JPEG, PNG ou WebP, até 5 MB)
        <input className="input" type="file" name="file" accept="image/jpeg,image/png,image/webp" required />
      </label>
      <p role="alert">{state.message}</p>
      <p role="status">{state.done}</p>
      <button className="btn" disabled={pending}>Enviar capa</button>
    </form>
  );
}

export function PublishForm({ slug, published }: { slug: string; published: boolean }) {
  const [state, action, pending] = useActionState(publishBook, initial);
  return (
    <form action={action}>
      <input type="hidden" name="slug" value={slug} />
      <p role="alert">{state.message}</p>
      <p role="status">{state.done}</p>
      {published ? <span className="chip">Publicada</span> : <button className="btn btn-primary" disabled={pending}>Publicar obra</button>}
    </form>
  );
}

export function StateForm({ slug, state: current, deleteAt }: { slug: string; state: Schemas["BookState"]; deleteAt: string | null }) {
  const [state, action, pending] = useActionState(changeState, initial);
  const button = (intent: string, label: string) => (
    <button className="btn btn-small" name="intent" value={intent} disabled={pending}>{label}</button>
  );
  return (
    <form action={action} className="row">
      <input type="hidden" name="slug" value={slug} />
      {current === "deleted" ? (
        <>
          <span>Exclusão definitiva em {new Date(deleteAt!).toLocaleDateString("pt-BR", { timeZone: "America/Sao_Paulo" })}.</span>
          {button("cancel", "Cancelar exclusão")}
        </>
      ) : (
        <>
          {current === "archived" ? button("unarchive", "Reativar obra") : button("archive", "Arquivar obra")}
          {button("delete", "Excluir em 30 dias")}
        </>
      )}
      <p role="alert">{state.message}</p>
    </form>
  );
}
