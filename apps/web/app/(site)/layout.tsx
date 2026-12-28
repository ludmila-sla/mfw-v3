import { Header } from "@/components/Header";

export default function SiteLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      <Header />
      <main id="conteudo" className="container">{children}</main>
      <footer className="footer">
        <div className="container muted">MFW — para quem escreve, lê e compartilha histórias. Dados de demonstração.</div>
      </footer>
    </>
  );
}
