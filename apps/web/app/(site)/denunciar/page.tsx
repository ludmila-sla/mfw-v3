import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { ReportForm } from "@/components/ReportForm";
import { isMember } from "@/lib/library";

export const metadata: Metadata = { title: "Denunciar" };

type Props = { searchParams: Promise<{ tipo?: string; alvo?: string }> };

const titles: Record<string, string> = { comment: "Denunciar comentário", book: "Denunciar obra", profile: "Denunciar perfil" };

export default async function ReportPage({ searchParams }: Props) {
  if (!(await isMember())) redirect("/entrar");
  const { tipo = "", alvo } = await searchParams;
  if (!Object.hasOwn(titles, tipo) || !alvo) notFound();

  return (
    <section className="section stack">
      <h1>{titles[tipo]}</h1>
      <ReportForm targetType={tipo} targetId={alvo} />
    </section>
  );
}
