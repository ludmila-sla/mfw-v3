import { block, follow, unblock, unfollow } from "@/app/(site)/perfil/actions";

export function Relation({ username, following, blocked }: { username: string; following: boolean; blocked: boolean }) {
  return (
    <div className="row">
      {!blocked && (
        <form action={following ? unfollow : follow}>
          <input type="hidden" name="username" value={username} />
          <button className={following ? "btn" : "btn btn-primary"}>{following ? "Deixar de seguir" : "Seguir"}</button>
        </form>
      )}
      <form action={blocked ? unblock : block}>
        <input type="hidden" name="username" value={username} />
        <button className="btn">{blocked ? "Desbloquear" : "Bloquear"}</button>
      </form>
    </div>
  );
}
