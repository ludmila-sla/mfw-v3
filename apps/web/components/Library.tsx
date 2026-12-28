import Link from "next/link";
import { createList, deleteList, removeFromList, updateList } from "@/app/(site)/biblioteca/actions";
import { BookCard } from "@/components/BookCover";
import { ReadingNow } from "@/components/ReadingNow";
import { library } from "@/lib/library";

export async function Library() {
  const { reading, favorites, history, lists } = await library();

  return (
    <>
      <ReadingNow items={reading} />
      <section className="section">
        <h2>Favoritos</h2>
        {favorites.length ? (
          <div className="grid">{favorites.map((book) => <BookCard key={book.slug} book={book} />)}</div>
        ) : (
          <div className="empty">Nenhum favorito ainda.</div>
        )}
      </section>
      <section className="section">
        <h2>Listas</h2>
        {lists.map((list) => (
          <article key={list.id} className="card stack">
            <h3><Link className="link" href={`/lista/${list.id}`}>{list.name}</Link></h3>
            <p className="muted">{list.bookCount} {list.bookCount === 1 ? "obra" : "obras"} · {list.public ? "pública" : "privada"}</p>
            {list.preview.map((book) => (
              <form key={book.slug} action={removeFromList} className="row">
                <input type="hidden" name="listId" value={list.id} />
                <input type="hidden" name="slug" value={book.slug} />
                <Link href={`/livro/${book.slug}`}>{book.title}</Link>
                <button className="btn btn-small" aria-label={`Retirar ${book.title} de ${list.name}`}>Retirar</button>
              </form>
            ))}
            <form action={updateList} className="row">
              <input type="hidden" name="listId" value={list.id} />
              <input className="input" name="name" defaultValue={list.name} required maxLength={80} aria-label="Nome da lista" />
              <label className="row"><input type="checkbox" name="public" defaultChecked={list.public} /> Pública</label>
              <button className="btn btn-small">Salvar</button>
            </form>
            <form action={deleteList}>
              <input type="hidden" name="listId" value={list.id} />
              <button className="btn btn-small" aria-label={`Excluir a lista ${list.name}`}>Excluir lista</button>
            </form>
          </article>
        ))}
        <form action={createList} className="row">
          <input className="input" name="name" required maxLength={80} placeholder="Nova lista" aria-label="Nome da nova lista" />
          <label className="row"><input type="checkbox" name="public" /> Pública</label>
          <button className="btn btn-primary">Criar lista</button>
        </form>
      </section>
      <section className="section">
        <h2>Histórico</h2>
        {history.length ? (
          <ol className="toc card">
            {history.map((entry) => (
              <li key={`${entry.book.slug}/${entry.chapterId}`}>
                <Link href={`/ler/${entry.book.slug}/${entry.chapterId}`}>
                  <span>{entry.book.title}{entry.chapterNumber && `, capítulo ${entry.chapterNumber}`}</span>
                  <span className="muted">{new Date(entry.readAt).toLocaleDateString("pt-BR")}</span>
                </Link>
              </li>
            ))}
          </ol>
        ) : (
          <div className="empty">Nenhuma leitura registrada.</div>
        )}
      </section>
    </>
  );
}
