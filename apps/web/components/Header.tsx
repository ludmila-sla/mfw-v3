"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import { themeLabels, themeNames, type ThemeName } from "@mfw/design-tokens";
import { THEME_KEY } from "@/lib/theme";

const links = [
  { href: "/", label: "Início" },
  { href: "/descobrir", label: "Descobrir" },
  { href: "/biblioteca", label: "Biblioteca" },
  { href: "/novidades", label: "Novidades" },
  { href: "/estudio", label: "Estúdio" },
];

function NavLinks() {
  const path = usePathname();
  return links.map((link) => {
    const active = link.href === "/" ? path === "/" : path.startsWith(link.href);
    return (
      <Link key={link.href} href={link.href} aria-current={active ? "page" : undefined}>
        {link.label}
      </Link>
    );
  });
}

export function Header() {
  const [theme, setTheme] = useState<ThemeName>("dark");

  useEffect(() => {
    setTheme((document.documentElement.dataset.theme as ThemeName) || "dark");
  }, []);

  const change = (next: ThemeName) => {
    setTheme(next);
    document.documentElement.dataset.theme = next;
    try {
      localStorage.setItem(THEME_KEY, next);
    } catch {
      return;
    }
  };

  return (
    <>
      <a className="skip" href="#conteudo">Pular para o conteúdo</a>
      <header className="header">
        <div className="container header-in">
          <Link href="/" className="brand">
            <img src="/brand/icon.png" alt="" width={40} height={40} />
            my favorite wor(l)d
          </Link>
          <nav className="nav" aria-label="Principal"><NavLinks /></nav>
          <select className="theme" aria-label="Tema" value={theme} onChange={(e) => change(e.target.value as ThemeName)}>
            {themeNames.map((name) => (
              <option key={name} value={name}>{themeLabels[name]}</option>
            ))}
          </select>
          <Link href="/entrar" className="btn btn-small">Conta</Link>
        </div>
      </header>
      <nav className="tabbar" aria-label="Principal (celular)"><NavLinks /></nav>
    </>
  );
}
