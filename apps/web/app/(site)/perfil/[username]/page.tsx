import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { cache } from "react";
import { Avatar } from "@/components/Avatar";
import { BookCard } from "@/components/BookCover";
import { Relation } from "@/components/Relation";
import { listBooks } from "@/lib/books";
import { core, currentAccount } from "@/lib/session";
import { relationWith } from "@/lib/social";

type Props = { params: Promise<{ username: string }>; searchParams: Promise<{ erro?: string }> };

const author = cache(async (username: string) => {
  const { data, response } = await (await core()).GET("/authors/{username}", { params: { path: { username } } });
  if (!data && response.status !== 404) throw new Error("core");
  return data;
});

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  return { title: (await author((await params).username))?.name };
}

export default async function ProfilePage({ params, searchParams }: Props) {
  const profile = await author((await params).username);
  if (!profile) notFound();
  const { books: published } = await listBooks(profile.username);
  const { account } = await currentAccount();
  const relation =
    account?.status === "active" && account.username !== profile.username ? await relationWith(profile.username) : undefined;
  const { erro } = await searchParams;

  return (
    <>
      <section className="section card row" style={{ gap: "1.5rem" }}>
        <Avatar name={profile.name} src={profile.avatarUrl} large />
        <div>
          <h1>{profile.name}</h1>
          <p className="muted">@{profile.username}</p>
          <p>{profile.bio}</p>
          <div className="row stat" style={{ gap: "2rem" }}>
            <span><strong>{published.length}</strong>obras</span>
            <span><strong>{profile.followers.toLocaleString("pt-BR")}</strong>seguidores</span>
            <span><strong>{profile.following}</strong>seguindo</span>
          </div>
          {relation && <Relation username={profile.username} {...relation} />}
          {account?.status === "active" && account.username !== profile.username && (
            <Link className="link" href={`/denunciar?tipo=profile&alvo=${profile.username}`}>Denunciar perfil</Link>
          )}
          {erro && <p role="alert">Não foi possível concluir. Tente novamente.</p>}
        </div>
      </section>
      <section className="section">
        <h2>Obras publicadas</h2>
        {published.length ? (
          <div className="grid">{published.map((book) => <BookCard key={book.slug} book={book} />)}</div>
        ) : (
          <div className="empty">Nenhuma obra publicada.</div>
        )}
      </section>
    </>
  );
}
