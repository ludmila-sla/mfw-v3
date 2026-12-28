import Link from "next/link";

export default function NotFound() {
  return (
    <main className="container section empty">
      <h1>Página não encontrada</h1>
      <p className="muted">Este capítulo não existe.</p>
      <Link className="btn btn-primary" href="/">Voltar ao início</Link>
    </main>
  );
}
