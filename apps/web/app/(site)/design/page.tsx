import type { Metadata } from "next";
import { themeLabels, themeNames, themes } from "@mfw/design-tokens";

export const metadata: Metadata = { title: "Design system" };

export default function DesignPage() {
  return (
    <div className="section stack">
      <h1>Design system</h1>
      {themeNames.map((name) => (
        <section key={name}>
          <h2>Tema {themeLabels[name]}</h2>
          <div className="grid">
            {Object.entries(themes[name]).map(([token, value]) => (
              <div key={token} className="swatch" style={{ background: value, color: token === "text" || token === "muted" || token === "primary" || token === "accent" ? themes[name].bg : themes[name].text }}>
                <strong>{token}</strong>
                <div>{value}</div>
              </div>
            ))}
          </div>
        </section>
      ))}
      <h2>Componentes</h2>
      <div className="row">
        <button className="btn btn-primary">Primário</button>
        <button className="btn">Secundário</button>
        <button className="btn btn-small">Pequeno</button>
        <button className="btn" disabled>Desativado</button>
        <span className="chip">Fantasia</span>
        <span className="chip chip-warn">18+</span>
      </div>
      <input className="input" placeholder="Campo de texto" aria-label="Exemplo de campo" />
      <div className="progress"><i style={{ width: "60%" }} /></div>
    </div>
  );
}
