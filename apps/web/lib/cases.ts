import type { Schemas } from "@mfw/contracts";

export const caseStatus: Record<Schemas["Case"]["status"], string> = {
  awaiting_response: "Aguardando manifestação",
  under_review: "Em análise",
  decided: "Decidido",
  appealed: "Em recurso",
  closed: "Encerrado",
};

export const measureLabels = {
  remove_book: "Remover a obra",
  suspend_account: "Suspender a conta",
  close_account: "Encerrar a conta",
} as const;

export const day = (value: string) => new Date(value).toLocaleDateString("pt-BR", { timeZone: "America/Sao_Paulo" });
