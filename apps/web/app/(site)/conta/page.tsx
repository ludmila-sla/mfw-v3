import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { saveAdultContent } from "@/app/(site)/conta/actions";
import { unblock } from "@/app/(site)/perfil/actions";
import { Avatar } from "@/components/Avatar";
import { DeletionForm } from "@/components/DeletionForm";
import { AvatarForm, ProfileForm } from "@/components/ProfileForms";
import { core, currentAccount } from "@/lib/session";
import { blockedAccounts } from "@/lib/social";

export const metadata: Metadata = { title: "Editar perfil" };

export default async function EditProfilePage() {
  const { account } = await currentAccount();
  if (account?.status !== "active" || !account.username) redirect("/entrar");
  const { data: profile } = await (await core()).GET("/authors/{username}", {
    params: { path: { username: account.username } },
  });
  if (!profile) return <p role="alert">Serviço indisponível. Tente novamente em instantes.</p>;
  const blocked = await blockedAccounts();

  return (
    <section className="section card account stack">
      <h1>Editar perfil</h1>
      <Avatar name={profile.name} src={profile.avatarUrl} large />
      <AvatarForm hasAvatar={Boolean(profile.avatarUrl)} />
      <ProfileForm username={profile.username} name={profile.name} bio={profile.bio} />
      <Link className="link" href={`/perfil/${profile.username}`}>Ver perfil público</Link>
      {account.roles.some((role) => role !== "reader") && <Link className="link" href="/admin">Administração</Link>}
      {account.suspended && <p role="alert">Sua conta está suspensa.</p>}
      <Link className="link" href="/processos">Processos de moderação</Link>
      <Link className="link" href="/assinatura">Assinatura</Link>
      <Link className="link" href="/ganhos">Ganhos</Link>
      <h2>Conteúdo 18+</h2>
      {account.adultEligible ? (
        <form action={saveAdultContent} className="stack">
          <label className="row">
            <input type="checkbox" name="enabled" defaultChecked={account.adultContent} /> Mostrar obras para maiores de 18 anos
          </label>
          <button className="btn">Salvar</button>
        </form>
      ) : (
        <p className="muted">Disponível apenas para maiores de 18 anos.</p>
      )}
      <h2>Contas bloqueadas</h2>
      {blocked.length ? (
        blocked.map((author) => (
          <form key={author.username} action={unblock} className="row">
            <input type="hidden" name="username" value={author.username} />
            <span>{author.name}</span>
            <button className="btn" aria-label={`Desbloquear ${author.name}`}>Desbloquear</button>
          </form>
        ))
      ) : (
        <p className="muted">Nenhuma conta bloqueada.</p>
      )}
      <h2>Seus dados</h2>
      <a className="link" href="/conta/dados">Baixar meus dados</a>
      <DeletionForm deleteAt={account.deleteAt} />
    </section>
  );
}
