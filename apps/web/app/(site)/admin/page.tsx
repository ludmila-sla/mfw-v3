import type { Metadata } from "next";
import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { changeCategory, changeSettings, decideCase, decideReport, moderateBook, moderateUser } from "@/app/(site)/admin/actions";
import { caseStatus, day, measureLabels } from "@/lib/cases";
import { core, currentAccount } from "@/lib/session";

export const metadata: Metadata = { title: "Administração" };

type Props = { searchParams: Promise<{ erro?: string; feito?: string; q?: string }> };

const errors: Record<string, string> = {
  "400": "Dados inválidos ou decisão que não se aplica.",
  "403": "Você não tem permissão para essa ação.",
  "404": "Não encontrado.",
  "409": "Ação conflita com o estado atual.",
};
const reasons: Record<string, string> = {
  spam: "Spam", harassment: "Assédio", hate: "Ódio", sexual: "Conteúdo sexual",
  violence: "Violência", plagiarism: "Plágio", illegal: "Conteúdo ilegal", other: "Outro",
};
const targets = { comment: "Comentário", book: "Obra", profile: "Perfil" };

const indicatorLabels = [
  ["accounts", "Contas ativas"],
  ["suspendedAccounts", "Contas suspensas"],
  ["publishedBooks", "Obras publicadas"],
  ["openReports", "Denúncias abertas"],
  ["openCases", "Processos pendentes"],
  ["readers30d", "Leitores em 30 dias"],
  ["readingSeconds30d", "Segundos de leitura em 30 dias"],
] as const;

const settingFields = [
  ["reading_heartbeat_seconds", "Intervalo do sinal de leitura (s)", 10, 120],
  ["reading_idle_seconds", "Pausa por inatividade (s)", 60, 900],
  ["reading_daily_limit_seconds", "Teto diário de leitura (s)", 3600, 86400],
  ["ad_every_chapters", "Anúncio a cada N capítulos", 1, 20],
] as const;

export default async function AdminPage({ searchParams }: Props) {
  const { account } = await currentAccount();
  if (account?.status !== "active") redirect("/entrar");
  const admin = account.roles.includes("admin");
  if (!admin && !account.roles.includes("moderator")) notFound();
  const { erro, feito, q } = await searchParams;
  const client = await core();
  const [indicators, settings] = await Promise.all([
    admin ? client.GET("/admin/indicators") : undefined,
    admin ? client.GET("/admin/settings") : undefined,
  ]);
  const [{ data: reports }, cases, users, audit, categories] = await Promise.all([
    client.GET("/admin/reports"),
    client.GET("/admin/cases"),
    admin ? client.GET("/admin/users", { params: { query: { q: q || undefined } } }) : undefined,
    admin ? client.GET("/admin/audit") : undefined,
    admin ? client.GET("/categories") : undefined,
  ]);
  if (!reports) throw new Error("core");

  return (
    <section className="section stack">
      <h1>Administração</h1>
      {admin && <Link className="link" href="/admin/financeiro">Fechamento mensal</Link>}
      {erro !== undefined && <p role="alert">{errors[erro] ?? "Não foi possível concluir. Tente novamente."}</p>}
      {feito && <p role="status">Ação registrada.</p>}

      <h2>Denúncias abertas</h2>
      {reports.items.length === 0 && <p className="muted">Nenhuma denúncia aberta.</p>}
      {reports.items.map((report) => (
        <article key={report.id} className="card stack">
          <h3>{targets[report.targetType]} de {report.owner}: {reasons[report.reason]}</h3>
          <p className="muted">Por {report.reporter}. Analisar até {day(report.dueAt)}.</p>
          <blockquote>{report.evidence.text ?? report.evidence.title ?? report.evidence.name} {report.evidence.synopsis ?? report.evidence.bio}</blockquote>
          {report.details && <p>{report.details}</p>}
          {report.bookSlug && <Link className="link" href={`/livro/${report.bookSlug}`}>Ver obra</Link>}
          {report.attachments.map((url, index) => (
            <a key={url} className="link" href={url} target="_blank" rel="noreferrer">Anexo {index + 1}</a>
          ))}
          <form action={decideReport} className="stack">
            <input type="hidden" name="report" value={report.id} />
            <label className="field">Decisão
              <select name="decision" defaultValue="dismiss">
                <option value="dismiss">Arquivar denúncia</option>
                {report.targetType === "book" && report.reason === "plagiarism" ? (
                  <option value="open_case">Abrir processo de plágio</option>
                ) : (
                  <>
                    {report.targetType !== "profile" && <option value="remove_content">Remover conteúdo</option>}
                    <option value="suspend_user">Suspender conta</option>
                  </>
                )}
              </select>
            </label>
            <label className="field">Justificativa
              <input name="note" required maxLength={500} />
            </label>
            <button className="btn">Decidir</button>
          </form>
        </article>
      ))}

      <h2>Processos</h2>
      {cases.data?.items.length === 0 && <p className="muted">Nenhum processo pendente.</p>}
      {cases.data?.items.map((item) => (
        <article key={item.id} className="card stack">
          <h3>{item.title} ({item.accused})</h3>
          <p className="muted">{caseStatus[item.status]}. Condenações anteriores: {item.priorUpheld}. Manifestação até {day(item.responseDueAt)}.</p>
          <p>Denúncia: {item.allegation}</p>
          {item.response && <p>Manifestação: {item.response}</p>}
          {item.appeal && <p>Recurso: {item.appeal}</p>}
          {(item.status === "under_review" || (item.status === "awaiting_response" && item.responseDueAt <= new Date().toISOString())) && (
            <form action={decideCase} className="stack">
              <input type="hidden" name="case" value={item.id} />
              <label className="field">Resultado
                <select name="outcome" defaultValue="rejected">
                  <option value="rejected">Improcedente</option>
                  <option value="upheld">Procedente</option>
                </select>
              </label>
              {Object.entries(measureLabels).filter(([name]) => admin || name !== "close_account").map(([name, label]) => (
                <label key={name} className="row"><input type="checkbox" name="measures" value={name} /> {label}</label>
              ))}
              <label className="field">Fundamentação
                <textarea name="rationale" required maxLength={4000} rows={4} />
              </label>
              <button className="btn">Decidir processo</button>
            </form>
          )}
          {item.status === "appealed" && (
            <form action={decideCase} className="stack">
              <input type="hidden" name="case" value={item.id} />
              <input type="hidden" name="kind" value="appeal" />
              <label className="field">Recurso
                <select name="outcome" defaultValue="denied">
                  <option value="denied">Negar</option>
                  <option value="granted">Acolher</option>
                </select>
              </label>
              <label className="field">Fundamentação
                <textarea name="rationale" required maxLength={4000} rows={4} />
              </label>
              <button className="btn">Julgar recurso</button>
            </form>
          )}
        </article>
      ))}

      <h2>Obras</h2>
      <form action={moderateBook} className="card stack">
        <label className="field">Identificador da obra
          <input name="slug" required maxLength={100} pattern="[a-z0-9\-]+" />
        </label>
        <label className="field">Classificação
          <select name="age" defaultValue="Livre">
            {["Livre", "12+", "14+", "16+", "18+"].map((age) => <option key={age}>{age}</option>)}
          </select>
        </label>
        <label className="field">Motivo da moderação
          <input name="reason" maxLength={500} />
        </label>
        <div className="row">
          <button className="btn btn-small" name="intent" value="age">Revisar classificação</button>
          <button className="btn btn-small" name="intent" value="block">Bloquear obra</button>
          <button className="btn btn-small" name="intent" value="unblock">Desbloquear obra</button>
        </div>
      </form>

      <h2>Contas</h2>
      <form action={moderateUser} className="card stack">
        <label className="field">Nome de usuário
          <input name="username" required maxLength={30} />
        </label>
        <label className="field">Motivo da suspensão
          <input name="reason" maxLength={500} />
        </label>
        <div className="row">
          <button className="btn btn-small" name="intent" value="suspend">Suspender</button>
          <button className="btn btn-small" name="intent" value="reinstate">Reativar</button>
          {admin && (
            <>
              <button className="btn btn-small" name="intent" value="grant:moderator">Tornar moderador</button>
              <button className="btn btn-small" name="intent" value="revoke:moderator">Remover moderador</button>
              <button className="btn btn-small" name="intent" value="grant:admin">Tornar administrador</button>
              <button className="btn btn-small" name="intent" value="revoke:admin">Remover administrador</button>
            </>
          )}
        </div>
      </form>

      {admin && (
        <>
          <form className="row">
            <label className="field">Buscar conta
              <input name="q" defaultValue={q} maxLength={30} />
            </label>
            <button className="btn btn-small">Buscar</button>
          </form>
          <ul>
            {users?.data?.items.map((user) => (
              <li key={user.username}>
                {user.username} ({user.roles.join(", ")}){user.suspended && " - suspensa"}
              </li>
            ))}
          </ul>

          <h2>Indicadores</h2>
          {indicators?.data && (
            <dl className="card">
              {indicatorLabels.map(([name, label]) => (
                <div key={name} className="row" style={{ justifyContent: "space-between" }}>
                  <dt>{label}</dt>
                  <dd>{indicators.data[name]}</dd>
                </div>
              ))}
            </dl>
          )}

          <h2>Configurações</h2>
          {settings?.data && (
            <form action={changeSettings} className="card stack">
              {settingFields.map(([name, label, min, max]) => (
                <label key={name} className="field">{label}
                  <input className="input" type="number" name={name} min={min} max={max} defaultValue={settings.data[name]} required />
                </label>
              ))}
              <button className="btn">Salvar configurações</button>
            </form>
          )}

          <h2>Categorias</h2>
          <form action={changeCategory} className="row">
            <input type="hidden" name="intent" value="add" />
            <label className="field">Nova categoria
              <input name="name" required minLength={2} maxLength={40} />
            </label>
            <button className="btn btn-small">Adicionar</button>
          </form>
          {categories?.data?.items.map((name) => (
            <form key={name} action={changeCategory} className="row">
              <input type="hidden" name="name" value={name} />
              <span>{name}</span>
              <button className="btn btn-small" name="intent" value="remove" aria-label={`Remover ${name}`}>Remover</button>
            </form>
          ))}

          <h2>Auditoria</h2>
          <ul>
            {audit?.data?.items.map((entry) => (
              <li key={entry.id}>{day(entry.at)} - {entry.actor}: {entry.action}</li>
            ))}
          </ul>
        </>
      )}
    </section>
  );
}
